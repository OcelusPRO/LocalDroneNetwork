-- Network membership of logistic chests, one network at a time:
--
--   global : chest on its owner force (vanilla behaviour).
--   local  : chest moved to the local force.
--
-- The mode is the chest's force, so nothing is kept in storage and there is
-- no per-tick cost.
--
-- Versions up to 0.1.1 had a "both" mode served by a hidden twin chest on the
-- local force. Twin prototypes are kept so saves from those versions load
-- with their twins intact; drain_legacy_twins() empties them into their chest.
local shared = require("shared")
local forces = require("scripts.forces")

local chests = {}

local MODE = shared.mode
local CHEST = defines.inventory.chest

---------------------------------------------------------------------------
-- Eligibility / mode
---------------------------------------------------------------------------

local eligible = {}
--- Buildable logistic chest (from any mod), not one of ours.
--- @param prototype LuaEntityPrototype
--- @return boolean
function chests.is_eligible_prototype(prototype)
  local cached = eligible[prototype.name]
  if cached == nil then
    cached = prototype.type == "logistic-container"
      and not prototype.hidden
      and prototype.flags ~= nil and prototype.flags["player-creation"] == true
      and prototype.mineable_properties.minable
      and prototype.name:sub(1, #shared.prefix) ~= shared.prefix -- twins, transfer chests
      or false
    eligible[prototype.name] = cached
  end
  return cached
end

--- @param entity LuaEntity?
--- @return boolean
function chests.is_eligible(entity)
  return entity ~= nil and entity.valid and entity.type == "logistic-container"
    and chests.is_eligible_prototype(entity.prototype)
end

--- @param entity LuaEntity
--- @return string
function chests.get_mode(entity)
  return forces.is_local(entity.force) and MODE["local"] or MODE.global
end

--- @param entity LuaEntity eligible chest
--- @param mode string one of shared.mode
--- @return boolean changed
function chests.set_mode(entity, mode)
  if not (chests.is_eligible(entity) and MODE[mode]) then return false end
  if chests.get_mode(entity) == mode then return false end
  local owner = forces.owner_of(entity.force)
  entity.force = mode == MODE["local"] and forces.local_of(owner) or owner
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

---------------------------------------------------------------------------
-- Legacy "both" twins
---------------------------------------------------------------------------

--- Moves every stack of `from` into `to` (stack by stack, so spoilage,
--- durability and item data survive). What does not fit stays in `from`.
--- @param from LuaInventory
--- @param to LuaInventory
local function transfer(from, to)
  for i = 1, #from do
    local stack = from[i]
    if stack.valid_for_read then
      local count = stack.count
      local inserted = to.insert(stack)
      if inserted >= count then stack.clear() else stack.count = count - inserted end
    end
  end
end

local function twin_names()
  local names, set = {}, {}
  for name in pairs(prototypes.get_entity_filtered({ { filter = "type", type = "logistic-container" } })) do
    if name:sub(1, #shared.twin_prefix) == shared.twin_prefix then
      names[#names + 1] = name
      set[name] = true
    end
  end
  return names, set
end

--- Empties every twin chest left by the "both" mode into its chest (which
--- stays on its owner force, i.e. Global) and removes it. What does not fit
--- is dropped next to the chest, not marked for pickup, so it stays in view.
--- @return integer dropped item count
function chests.drain_legacy_twins()
  storage.twins, storage.twin_list, storage.twin_slot, storage.twin_cursor = nil, nil, nil, nil
  local names, is_twin = twin_names()
  if #names == 0 then return 0 end
  local dropped = 0
  for _, surface in pairs(game.surfaces) do
    for _, twin in pairs(surface.find_entities_filtered({ name = names })) do
      local target
      for _, e in pairs(surface.find_entities_filtered({ type = "logistic-container", position = twin.position })) do
        if not is_twin[e.name] then target = e.get_inventory(CHEST) break end
      end
      for _, index in pairs({ CHEST, defines.inventory.logistic_container_trash }) do
        local inventory = twin.get_inventory(index)
        if inventory then
          if target then transfer(inventory, target) end
          for i = 1, #inventory do
            local stack = inventory[i]
            if stack.valid_for_read then
              dropped = dropped + stack.count
              surface.spill_item_stack({ position = twin.position, stack = stack, enable_looted = true, allow_belts = false })
              stack.clear()
            end
          end
        end
      end
      twin.destroy()
    end
  end
  return dropped
end

return chests
