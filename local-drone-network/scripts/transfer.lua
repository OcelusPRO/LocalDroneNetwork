-- Transfer chests move items from one network to the other.
--
-- The chest itself is a requester on the source network's force. A hidden
-- provider chest (passive or active) sits on the same tile, on the other
-- force, and offers the items in the destination network. A round-robin
-- sweep visits every transfer chest about once a second and moves its content
-- into the output, as far as the output has room.
--
--   to-local  : chest on the owner force, output on the local force;
--   to-global : chest on the local force, output on the owner force.
--
-- Changing the direction swaps both forces; nothing is moved or dropped.
--
-- While the chest is marked for deconstruction the sweep stops and the
-- output is emptied back into the chest every tick, so construction robots
-- take everything out before mining it.
local shared = require("shared")
local forces = require("scripts.forces")

local transfer = {}

local CHEST = defines.inventory.chest
local DIRECTION = shared.direction
local SWEEP_PERIOD = 60 -- ticks for a full round

local variant_of = {}
for _, variant in pairs(shared.transfer_variants) do
  variant_of[shared.transfer_chest_name(variant)] = variant
end

--- @class LdnTransferRecord
--- @field main LuaEntity
--- @field output LuaEntity

function transfer.init_storage()
  storage.transfers = storage.transfers or {}         -- unit_number -> LdnTransferRecord
  storage.transfer_list = storage.transfer_list or {} -- dense list of unit_numbers for the sweep
  storage.transfer_slot = storage.transfer_slot or {} -- unit_number -> index in transfer_list
  storage.transfer_cursor = storage.transfer_cursor or 1
  storage.transfer_draining = storage.transfer_draining or {} -- unit_number -> true (marked for deconstruction)
end

--- @param entity LuaEntity?
--- @return boolean
function transfer.is_transfer(entity)
  return entity ~= nil and entity.valid and variant_of[entity.name] ~= nil
end

--- @param name string item or entity name
function transfer.is_transfer_name(name)
  return variant_of[name] ~= nil
end

---------------------------------------------------------------------------
-- Bookkeeping
---------------------------------------------------------------------------

local function list_add(unit)
  local list = storage.transfer_list
  list[#list + 1] = unit
  storage.transfer_slot[unit] = #list
end

local function list_remove(unit)
  local list, slots = storage.transfer_list, storage.transfer_slot
  local index = slots[unit]
  if not index then return end
  local last = list[#list]
  list[index] = last
  slots[last] = index
  list[#list] = nil
  slots[unit] = nil
end

--- Moves every stack of `from` into `to` (stack by stack, so spoilage,
--- durability and item data survive). What does not fit stays in `from`.
local function move_all(from, to)
  for i = 1, #from do
    local stack = from[i]
    if stack.valid_for_read then
      local count = stack.count
      local inserted = to.insert(stack)
      if inserted >= count then stack.clear() else stack.count = count - inserted end
      if inserted < count and to.is_full() then return end
    end
  end
end

---------------------------------------------------------------------------
-- Direction
---------------------------------------------------------------------------

--- @param entity LuaEntity transfer chest
--- @return string
function transfer.get_direction(entity)
  return forces.is_local(entity.force) and DIRECTION.to_global or DIRECTION.to_local
end

--- Forces of the chest and of its output for `direction`.
--- @return LuaForce chest_force, LuaForce output_force
local function forces_for(entity, direction)
  local owner = forces.owner_of(entity.force)
  local local_force = forces.local_of(owner)
  if direction == DIRECTION.to_global then return local_force, owner end
  return owner, local_force
end

--- @param main LuaEntity
--- @param force LuaForce
--- @return LdnTransferRecord?
local function create_output(main, force)
  local output = main.surface.create_entity({
    name = shared.transfer_output_name(variant_of[main.name]),
    position = main.position,
    force = force,
    quality = main.quality,
    create_build_effect_smoke = false,
  })
  if not output then return nil end
  output.destructible = false
  local record = { main = main, output = output }
  storage.transfers[main.unit_number] = record
  list_add(main.unit_number)
  script.register_on_object_destroyed(main) -- useful_id = unit_number
  return record
end

--- @param entity LuaEntity transfer chest
--- @param direction string one of shared.direction
--- @return boolean changed
function transfer.set_direction(entity, direction)
  if not (transfer.is_transfer(entity) and (direction == DIRECTION.to_local or direction == DIRECTION.to_global)) then
    return false
  end
  local record = storage.transfers[entity.unit_number]
  if transfer.get_direction(entity) == direction and record then return false end
  local chest_force, output_force = forces_for(entity, direction)
  entity.force = chest_force
  if record and record.output.valid then
    record.output.force = output_force
  else
    create_output(entity, output_force)
  end
  return true
end

--- @param entity LuaEntity
--- @return string? new direction
function transfer.cycle_direction(entity)
  if not transfer.is_transfer(entity) then return nil end
  local next_direction = transfer.get_direction(entity) == DIRECTION.to_local and DIRECTION.to_global
    or DIRECTION.to_local
  transfer.set_direction(entity, next_direction)
  return next_direction
end

--- The entity of `main`'s transfer that sits in the local network.
--- @param main LuaEntity transfer chest
--- @return LuaEntity?
function transfer.local_side(main)
  if forces.is_local(main.force) then return main end
  local record = storage.transfers[main.unit_number]
  return record and record.output.valid and record.output or nil
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

--- A transfer chest was built (direction from blueprint tags, else to-local).
--- @param entity LuaEntity
--- @param tags Tags?
function transfer.on_built(entity, tags)
  local direction = tags and tags[shared.direction_tag] or DIRECTION.to_local
  local chest_force, output_force = forces_for(entity, direction)
  entity.force = chest_force
  create_output(entity, output_force)
end

--- The chest is being mined (still valid): its output's items go into the
--- chest, so they end up wherever the chest's content goes; the rest goes to
--- the player, or is dropped next to it.
--- @param unit integer
--- @param player LuaPlayer?
function transfer.on_removing(unit, player)
  local record = storage.transfers[unit]
  if not record then return end
  storage.transfers[unit] = nil
  storage.transfer_draining[unit] = nil
  list_remove(unit)
  local output = record.output
  if not output.valid then return end
  local inventory = output.get_inventory(CHEST)
  if record.main.valid then move_all(inventory, record.main.get_inventory(CHEST)) end
  if player and player.valid and not inventory.is_empty() then move_all(inventory, player.get_main_inventory()) end
  for i = 1, #inventory do
    local stack = inventory[i]
    if stack.valid_for_read then
      output.surface.spill_item_stack({ position = output.position, stack = stack, enable_looted = true,
        force = forces.owner_of(output.force), allow_belts = false })
      stack.clear()
    end
  end
  output.destroy()
end

--- The chest is gone (destroyed, died): its output goes too, like the
--- content of a destroyed chest.
--- @param unit integer
function transfer.forget(unit)
  local record = storage.transfers[unit]
  if not record then return end
  storage.transfers[unit] = nil
  storage.transfer_draining[unit] = nil
  list_remove(unit)
  if record.output.valid then record.output.destroy() end
end

--- Recreates the output of a chest that lost it (robots fire their pre-mined
--- event before emptying the chest, so a cancelled deconstruction can leave
--- the chest without output).
--- @param entity LuaEntity
function transfer.ensure_output(entity)
  if not transfer.is_transfer(entity) or storage.transfers[entity.unit_number] then return end
  local _, output_force = forces_for(entity, transfer.get_direction(entity))
  create_output(entity, output_force)
end

--- Moves the output's items back into the chest, as far as it has room.
local function drain(record)
  local output = record.output.get_inventory(CHEST)
  if not output.is_empty() then move_all(output, record.main.get_inventory(CHEST)) end
end

--- The chest was marked for deconstruction: its output empties into it.
--- @param entity LuaEntity
function transfer.on_marked(entity)
  if not transfer.is_transfer(entity) then return end
  local record = storage.transfers[entity.unit_number]
  if not record then return end
  storage.transfer_draining[entity.unit_number] = true
  if record.output.valid then drain(record) end
end

--- Deconstruction cancelled: the sweep resumes.
--- @param entity LuaEntity
function transfer.on_unmarked(entity)
  if transfer.is_transfer(entity) then storage.transfer_draining[entity.unit_number] = nil end
end

--- Drops records of vanished chests and recreates missing outputs.
function transfer.validate()
  for unit, record in pairs(storage.transfers) do
    if not record.main.valid then
      transfer.forget(unit)
    elseif not record.output.valid then
      storage.transfers[unit] = nil
      list_remove(unit)
      local _, output_force = forces_for(record.main, transfer.get_direction(record.main))
      create_output(record.main, output_force)
    end
  end
  storage.transfer_draining = {}
  for unit, record in pairs(storage.transfers) do
    if record.main.to_be_deconstructed() then storage.transfer_draining[unit] = true end
  end
end

---------------------------------------------------------------------------
-- Sweep
---------------------------------------------------------------------------

--- Visits every transfer chest about once per SWEEP_PERIOD ticks.
function transfer.on_tick()
  for unit in pairs(storage.transfer_draining) do
    local record = storage.transfers[unit]
    if record and record.main.valid and record.output.valid then
      drain(record)
    else
      storage.transfer_draining[unit] = nil
    end
  end
  local list = storage.transfer_list
  local size = #list
  if size == 0 then return end
  local cursor = storage.transfer_cursor
  for _ = 1, math.ceil(size / SWEEP_PERIOD) do
    if cursor > #list then cursor = 1 end
    local unit = list[cursor]
    if not unit then break end
    local record = storage.transfers[unit]
    if record.main.valid and record.output.valid then
      local from = record.main.get_inventory(CHEST)
      if not (from.is_empty() or storage.transfer_draining[unit]) then move_all(from, record.output.get_inventory(CHEST)) end
      cursor = cursor + 1
    else
      transfer.forget(unit) -- swap-removes the current entry: stay on this index
    end
  end
  storage.transfer_cursor = cursor
end

return transfer
