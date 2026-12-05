-- Deconstruction planners only mark entities of the player's own force, and
-- construction robots never deconstruct another force's entities. Local
-- entities inside a planner selection are therefore handed to the owner
-- force (chests, transfer chests) or swapped for a stand-in container (roboports), then marked.
-- Cancelling the mark restores them.
local shared = require("shared")
local forces = require("scripts.forces")
local chests = require("scripts.chests")
local transfer = require("scripts.transfer")
local roboports = require("scripts.roboports")
local network_view = require("scripts.network_view")

local deconstruction = {}

local ROBOTS = defines.inventory.roboport_robot
local CHEST = defines.inventory.chest
local WHITELIST = defines.deconstruction_item.entity_filter_mode.whitelist

function deconstruction.init_storage()
  storage.marked_chests = storage.marked_chests or {} -- unit_number -> true (was local)
  storage.dismantling = storage.dismantling or {}     -- stand-in unit_number -> range
end

--- Honours the planner's "trees and rocks only" and entity filter settings.
local function planner_allows(planner, entity)
  if not planner or (planner.object_name == "LuaItemStack" and not planner.valid_for_read) then
    return true
  end
  if planner.trees_and_rocks_only then return false end
  local filters = planner.entity_filters
  if #filters == 0 then return true end
  local listed = false
  for _, filter in pairs(filters) do
    if filter.name == entity.name then listed = true break end
  end
  return listed == (planner.entity_filter_mode == WHITELIST)
end

--- Moves every stack of `from` into `to`.
local function move_all(from, to)
  for i = 1, #from do
    local stack = from[i]
    if stack.valid_for_read then
      local inserted = to.insert(stack)
      if inserted >= stack.count then stack.clear() else stack.count = stack.count - inserted end
    end
  end
end

--- Replaces `entity` by `name` on `force`, carrying the items of inventory
--- `from_index` over to inventory `to_index` of the new entity.
local function swap(entity, name, force, from_index, to_index)
  local surface, position, quality = entity.surface, entity.position, entity.quality
  local buffer = game.create_inventory(2)
  move_all(entity.get_inventory(from_index), buffer)
  entity.destroy({ raise_destroy = false })
  local replacement = surface.create_entity({
    name = name, position = position, force = force, quality = quality,
    create_build_effect_smoke = false,
  })
  if replacement then
    move_all(buffer, replacement.get_inventory(to_index))
  end
  for i = 1, #buffer do
    if buffer[i].valid_for_read then
      surface.spill_item_stack({ position = position, stack = buffer[i], enable_looted = true, force = force })
    end
  end
  buffer.destroy()
  network_view.mark_dirty(surface.index)
  return replacement
end

--- @param entity LuaEntity local roboport
local function dismantle(entity, owner, player)
  local range = roboports.get_range(entity)
  local stand_in = swap(entity, shared.dismantle_name, owner, ROBOTS, CHEST)
  if not stand_in then return false end
  storage.dismantling[stand_in.unit_number] = range
  return stand_in.order_deconstruction(owner, player)
end

--- @param event EventData.on_player_deconstructed_area
function deconstruction.on_area(event)
  if event.alt then return end -- cancelling is handled by on_cancelled_deconstruction
  local player = game.get_player(event.player_index)
  if not player then return end
  local local_name = storage.local_of[player.force.name]
  if not local_name then return end
  local planner = event.record or event.stack

  for _, entity in pairs(event.surface.find_entities_filtered({ area = event.area, force = local_name })) do
    if entity.valid and planner_allows(planner, entity) then
      deconstruction.mark(entity, player)
    end
  end
end

--- Marks a local chest or roboport for deconstruction by its owner's robots.
--- @param entity LuaEntity
--- @param player LuaPlayer?
--- @return boolean marked
function deconstruction.mark(entity, player)
  if not forces.is_local(entity.force) then return false end
  local owner = forces.owner_of(entity.force)
  if chests.is_eligible(entity) or transfer.is_transfer(entity) then
    entity.force = owner
    storage.marked_chests[entity.unit_number] = true
    return entity.order_deconstruction(owner, player)
  elseif roboports.is_local_roboport(entity) then
    return dismantle(entity, owner, player)
  end
  return false
end

--- @param event EventData.on_cancelled_deconstruction
function deconstruction.on_cancelled(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  local unit = entity.unit_number
  if storage.marked_chests[unit] then
    storage.marked_chests[unit] = nil
    entity.force = forces.local_of(entity.force)
  elseif storage.dismantling[unit] then
    local range = storage.dismantling[unit]
    storage.dismantling[unit] = nil
    swap(entity, shared.roboport_name(range), forces.local_of(entity.force), CHEST, ROBOTS)
  end
end

--- Bookkeeping cleanup when an entity is removed.
--- @param unit integer
function deconstruction.forget(unit)
  storage.marked_chests[unit] = nil
  storage.dismantling[unit] = nil
end

return deconstruction
