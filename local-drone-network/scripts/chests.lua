-- Network membership of logistic chests.
--
--   global : chest on its owner force (vanilla behaviour, no script cost).
--   local  : chest moved to the local force (no script cost).
--   both   : chest stays global; an invisible twin chest on the local force
--            sits on the same tile. A round-robin sweep moves items between
--            the two so each network sees the chest:
--              * requester / buffer : the twin requests what the chest still
--                misses; whatever the local robots deliver is merged into the
--                chest.
--              * provider / storage : the stock is split evenly between the
--                chest and its twin.
--
-- Mode is derived from the entity itself (force + twin record), so only
-- "both" chests are kept in storage.

local shared = require("shared")
local forces = require("scripts.forces")

local chests = {}

local MODE = shared.mode
local CHEST = defines.inventory.chest

-- Logistic modes whose twin pulls items in, versus ones that share their stock.
local MERGING = { requester = true, buffer = true }

--- @class LdnTwinRecord
--- @field main LuaEntity
--- @field twin LuaEntity
--- @field merging boolean
--- @field requests table<string, integer>? last request set written to the twin

function chests.init_storage()
  storage.twins = storage.twins or {}  -- main unit_number -> LdnTwinRecord
  storage.twin_list = storage.twin_list or {} -- dense list of unit_numbers for the sweep
  storage.twin_slot = storage.twin_slot or {} -- unit_number -> index in twin_list
  storage.twin_cursor = storage.twin_cursor or 1
end

---------------------------------------------------------------------------
-- Eligibility / mode
---------------------------------------------------------------------------

--- @param entity LuaEntity?
--- @return boolean
function chests.is_eligible(entity)
  return entity ~= nil and entity.valid
    and entity.type == "logistic-container"
    and prototypes.entity[shared.twin_name(entity.name)] ~= nil
end

--- @param entity LuaEntity
--- @return string
function chests.get_mode(entity)
  if storage.twins[entity.unit_number] then return MODE.both end
  if forces.is_local(entity.force) then return MODE["local"] end
  return MODE.global
end

---------------------------------------------------------------------------
-- Item transfer (stack by stack, so spoilage, durability and item data survive)
---------------------------------------------------------------------------

--- Moves up to `count` items matching `name`/`quality` (all items if nil).
--- @param from LuaInventory
--- @param to LuaInventory
--- @param name string?
--- @param quality string?
--- @param count integer?
--- @return integer moved
local function transfer(from, to, name, quality, count)
  local moved = 0
  for i = 1, #from do
    local stack = from[i]
    if stack.valid_for_read
      and (not name or (stack.name == name and stack.quality.name == quality)) then
      local available = stack.count
      local wanted = count and math.min(available, count - moved) or available
      if wanted < available then stack.count = wanted end
      local inserted = to.insert(stack)
      local left = available - inserted
      if left > 0 then stack.count = left else stack.clear() end
      moved = moved + inserted
      if inserted < wanted or (count and moved >= count) then break end
    end
  end
  return moved
end

--- Empties `inventory` into `target`, spilling what does not fit.
local function evacuate(inventory, target, surface, position, force)
  if inventory.is_empty() then return end
  if target then transfer(inventory, target) end
  for i = 1, #inventory do
    local stack = inventory[i]
    if stack.valid_for_read then
      surface.spill_item_stack({ position = position, stack = stack, enable_looted = true, force = force, allow_belts = false })
      stack.clear()
    end
  end
end

---------------------------------------------------------------------------
-- Twin lifecycle
---------------------------------------------------------------------------

local function list_add(unit)
  local list = storage.twin_list
  list[#list + 1] = unit
  storage.twin_slot[unit] = #list
end

local function list_remove(unit)
  local list, slots = storage.twin_list, storage.twin_slot
  local index = slots[unit]
  if not index then return end
  local last = list[#list]
  list[index] = last
  slots[last] = index
  list[#list] = nil
  slots[unit] = nil
end

--- Mirrors the chest settings that do not depend on its contents.
--- @param record LdnTwinRecord
local function sync_static_settings(record)
  local main, twin = record.main, record.twin
  local mode = main.prototype.logistic_mode
  if mode == "storage" then
    twin.storage_filter = main.storage_filter
  elseif mode == "requester" then
    twin.request_from_buffers = main.request_from_buffers
  end
  record.requests = nil -- force a request rewrite on next sweep
end

--- @param main LuaEntity
local function create_twin(main)
  local twin = main.surface.create_entity({
    name = shared.twin_name(main.name),
    position = main.position,
    force = forces.local_of(main.force),
    quality = main.quality,
    create_build_effect_smoke = false,
  })
  if not twin then return nil end
  twin.destructible = false
  twin.minable_flag = false
  twin.operable = false

  local record = {
    main = main,
    twin = twin,
    merging = MERGING[main.prototype.logistic_mode] or false,
  }
  storage.twins[main.unit_number] = record
  list_add(main.unit_number)
  script.register_on_object_destroyed(main)
  sync_static_settings(record)
  return record
end

--- Removes the twin of `unit`, giving its items back to the chest (or the ground).
--- @param unit integer
function chests.dissolve(unit)
  local record = storage.twins[unit]
  if not record then return end
  storage.twins[unit] = nil
  list_remove(unit)

  local twin, main = record.twin, record.main
  if not (twin and twin.valid) then return end
  local target = main and main.valid and main.get_inventory(CHEST) or nil
  evacuate(twin.get_inventory(CHEST), target, twin.surface, twin.position, forces.owner_of(twin.force))
  local trash = twin.get_inventory(defines.inventory.logistic_container_trash)
  if trash then evacuate(trash, target, twin.surface, twin.position, forces.owner_of(twin.force)) end
  twin.destroy()
end

---------------------------------------------------------------------------
-- Mode changes
---------------------------------------------------------------------------

--- @param entity LuaEntity eligible chest
--- @param mode string one of shared.mode
--- @return boolean changed
function chests.set_mode(entity, mode)
  if not chests.is_eligible(entity) then return false end
  local current = chests.get_mode(entity)
  if current == mode then return false end

  if current == MODE.both then chests.dissolve(entity.unit_number) end

  local owner = forces.owner_of(entity.force)
  if mode == MODE["local"] then
    entity.force = forces.local_of(owner)
  else
    entity.force = owner
    if mode == MODE.both and not create_twin(entity) then return false end
  end
  return true
end

--- @param entity LuaEntity
--- @return string? new mode
function chests.cycle_mode(entity)
  if not chests.is_eligible(entity) then return nil end
  local order = shared.mode_order
  local current = chests.get_mode(entity)
  for i, mode in pairs(order) do
    if mode == current then
      local next_mode = order[i % #order + 1]
      chests.set_mode(entity, next_mode)
      return next_mode
    end
  end
end

--- Call after the player may have edited a chest's settings (GUI closed, paste).
--- @param entity LuaEntity
function chests.on_settings_changed(entity)
  local record = entity.valid and storage.twins[entity.unit_number]
  if record then sync_static_settings(record) end
end

---------------------------------------------------------------------------
-- Sweep
---------------------------------------------------------------------------

local function item_key(name, quality)
  return name .. "/" .. quality
end

--- Twin requests = what the chest's own requests still miss.
--- @param record LdnTwinRecord
local function update_requests(record)
  local main, twin = record.main, record.twin
  local inventory = main.get_inventory(CHEST)
  local wanted = {}
  local filters = {}
  for _, section in pairs(main.get_logistic_sections().sections) do
    if section.active then
      local multiplier = section.multiplier
      for _, filter in pairs(section.filters) do
        local value = filter.value
        if value and (value.type == nil or value.type == "item") and (filter.min or 0) > 0 then
          local quality = value.quality or "normal"
          local key = item_key(value.name, quality)
          if not wanted[key] then
            wanted[key] = 0
            filters[#filters + 1] = { key = key, name = value.name, quality = quality }
          end
          wanted[key] = wanted[key] + math.floor(filter.min * multiplier)
        end
      end
    end
  end

  local requests, changed = {}, false
  local previous = record.requests
  local count = 0
  for _, f in pairs(filters) do
    local missing = wanted[f.key] - inventory.get_item_count({ name = f.name, quality = f.quality })
    if missing > 0 then
      requests[f.key] = missing
      count = count + 1
      if not previous or previous[f.key] ~= missing then changed = true end
    end
  end
  if previous then
    for key in pairs(previous) do
      if not requests[key] then changed = true break end
    end
  elseif count == 0 then
    changed = true
  end
  if not changed then return end
  record.requests = requests

  local sections = twin.get_logistic_sections()
  local section = sections.get_section(1) or sections.add_section()
  local new_filters = {}
  for _, f in pairs(filters) do
    local amount = requests[f.key]
    if amount then
      new_filters[#new_filters + 1] = {
        value = { type = "item", name = f.name, quality = f.quality, comparator = "=" },
        min = amount,
      }
    end
  end
  section.filters = new_filters
end

--- Splits each item evenly between the chest and its twin.
--- @param record LdnTwinRecord
local function balance(record)
  local main_inv = record.main.get_inventory(CHEST)
  local twin_inv = record.twin.get_inventory(CHEST)
  local totals = {}
  for _, item in pairs(main_inv.get_contents()) do
    totals[item_key(item.name, item.quality)] = { name = item.name, quality = item.quality, main = item.count, twin = 0 }
  end
  for _, item in pairs(twin_inv.get_contents()) do
    local key = item_key(item.name, item.quality)
    local entry = totals[key]
    if not entry then
      entry = { name = item.name, quality = item.quality, main = 0, twin = 0 }
      totals[key] = entry
    end
    entry.twin = item.count
  end
  for _, entry in pairs(totals) do
    local target = math.floor((entry.main + entry.twin) / 2)
    if entry.twin < target then
      transfer(main_inv, twin_inv, entry.name, entry.quality, target - entry.twin)
    elseif entry.twin > target + 1 then
      transfer(twin_inv, main_inv, entry.name, entry.quality, entry.twin - target)
    end
  end
end

--- @param unit integer
local function sync(unit)
  local record = storage.twins[unit]
  if not (record.main.valid and record.twin.valid) then
    chests.dissolve(unit)
    return
  end
  if record.merging then
    local twin_inv = record.twin.get_inventory(CHEST)
    if not twin_inv.is_empty() then transfer(twin_inv, record.main.get_inventory(CHEST)) end
    update_requests(record)
  else
    balance(record)
  end
end

--- Processes a bounded number of "both" chests per tick.
function chests.on_tick()
  local list = storage.twin_list
  local size = #list
  if size == 0 then return end
  local budget = math.min(settings.global["ldn-sync-per-tick"].value, size)
  local cursor = storage.twin_cursor
  for _ = 1, budget do
    if cursor > #list then cursor = 1 end
    local unit = list[cursor]
    if not unit then break end
    sync(unit)
    -- sync may swap-remove the current entry; only advance if it is still there.
    if list[cursor] == unit then cursor = cursor + 1 end
  end
  storage.twin_cursor = cursor
end

return chests
