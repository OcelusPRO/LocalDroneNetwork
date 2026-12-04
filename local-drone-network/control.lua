local shared = require("shared")
local forces = require("scripts.forces")
local chests = require("scripts.chests")
local roboports = require("scripts.roboports")
local gui = require("scripts.gui")
local deconstruction = require("scripts.deconstruction")
local preview = require("scripts.preview")
local swap = require("scripts.swap")

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local function init_storage()
  forces.init_storage()
  chests.init_storage()
  deconstruction.init_storage()
  preview.init_storage()
  swap.init_storage()
end

script.on_init(init_storage)

script.on_configuration_changed(function()
  init_storage()
  -- Drop records whose entities vanished (e.g. a chest mod was removed).
  for unit, record in pairs(storage.twins) do
    if not (record.main.valid and record.twin.valid) then chests.dissolve(unit) end
  end
  for owner in pairs(storage.local_of) do
    local force = game.forces[owner]
    if force then
      local tech = force.technologies[shared.technology]
      if tech and tech.researched then force.recipes[shared.roboport_item].enabled = true end
      forces.sync_unlocks(force)
    end
  end
end)

---------------------------------------------------------------------------
-- Build / remove
---------------------------------------------------------------------------

local function on_built(event)
  local entity = event.entity or event.destination
  if not (entity and entity.valid) then return end
  if entity.type == "entity-ghost" then
    -- Placed by a player swapped to the local force: give it to the owner,
    -- whose construction robots will build it.
    if roboports.is_local_roboport_name(entity.ghost_name) and forces.is_local(entity.force) then
      entity.force = forces.owner_of(entity.force)
    end
  elseif roboports.is_local_roboport(entity) then
    roboports.on_built(entity)
    preview.refresh_all()
  elseif chests.is_eligible(entity) then
    local mode = event.tags and event.tags[shared.tag]
    if mode then chests.set_mode(entity, mode) end
  end
end

local function on_removed(event)
  local entity = event.entity
  local unit = entity and entity.valid and entity.unit_number
  if unit then
    chests.dissolve(unit)
    deconstruction.forget(unit)
  end
end

local build_filter = {
  { filter = "type", type = "logistic-container" },
  { filter = "type", type = "roboport" },
}
-- Players (and scripts) may place ghosts of local roboports on the local force.
local player_build_filter = {
  { filter = "type", type = "logistic-container" },
  { filter = "type", type = "roboport" },
  { filter = "ghost" },
}
local removal_filter = {
  { filter = "type", type = "logistic-container" },
  { filter = "name", name = shared.dismantle_name },
}

script.on_event(defines.events.on_built_entity, on_built, player_build_filter)
script.on_event(defines.events.script_raised_built, on_built, player_build_filter)
for _, name in pairs({ "on_robot_built_entity", "on_space_platform_built_entity", "script_raised_revive" }) do
  script.on_event(defines.events[name], on_built, build_filter)
end

for _, name in pairs({ "on_pre_player_mined_item", "on_robot_pre_mined", "on_space_platform_pre_mined",
  "on_entity_died", "script_raised_destroy" }) do
  script.on_event(defines.events[name], on_removed, removal_filter)
end

script.on_event(defines.events.on_object_destroyed, function(event)
  if event.type == defines.target_type.entity and event.useful_id then
    chests.dissolve(event.useful_id)
    deconstruction.forget(event.useful_id)
  end
end)

script.on_event(defines.events.on_player_deconstructed_area, deconstruction.on_area)
script.on_event(defines.events.on_cancelled_deconstruction, deconstruction.on_cancelled, removal_filter)

---------------------------------------------------------------------------
-- Settings transfer: copy-paste and blueprints
---------------------------------------------------------------------------

script.on_event(defines.events.on_entity_settings_pasted, function(event)
  local source, destination = event.source, event.destination
  if chests.is_eligible(source) and chests.is_eligible(destination) then
    chests.set_mode(destination, chests.get_mode(source))
    chests.on_settings_changed(destination)
  elseif roboports.is_local_roboport(source) and roboports.is_local_roboport(destination) then
    roboports.set_range(destination, roboports.get_range(source))
    preview.refresh_all()
  end
end)

script.on_event(defines.events.on_player_setup_blueprint, function(event)
  local player = game.get_player(event.player_index)
  local blueprint = event.record or event.stack
  if not (blueprint and blueprint.valid) and player then
    blueprint = player.blueprint_to_setup
    if not blueprint.valid_for_read then blueprint = player.cursor_stack end
  end
  if not blueprint or (blueprint.object_name == "LuaItemStack" and not blueprint.valid_for_read) then return end
  local mapping = event.mapping.get()
  for index, entity in pairs(mapping) do
    if entity.valid and chests.is_eligible(entity) then
      local mode = chests.get_mode(entity)
      if mode ~= shared.mode.global then
        blueprint.set_blueprint_entity_tag(index, shared.tag, mode)
      end
    end
  end
end)

---------------------------------------------------------------------------
-- Player interaction
---------------------------------------------------------------------------

script.on_event(shared.cycle_input, function(event)
  local player = game.get_player(event.player_index)
  local entity = player and player.selected
  if not entity then return end
  local text
  if chests.is_eligible(entity) then
    local mode = chests.cycle_mode(entity)
    if mode then text = { "ldn-message.mode-set", { "ldn-gui.mode-" .. mode } } end
  elseif roboports.is_local_roboport(entity) then
    local ranges, current = shared.ranges, roboports.get_range(entity)
    local next_range = ranges[1]
    for i, range in pairs(ranges) do
      if range == current then next_range = ranges[i % #ranges + 1] end
    end
    local replacement = roboports.set_range(entity, next_range)
    if replacement then
      preview.refresh_all()
      player.selected = replacement
      text = { "ldn-message.range-set", next_range }
    end
  end
  if text then
    player.create_local_flying_text({ text = text, create_at_cursor = true })
    preview.refresh_all()
  end
end)

script.on_event({ defines.events.on_player_cursor_stack_changed, defines.events.on_player_changed_surface },
  function(event)
    swap.update(game.get_player(event.player_index))
    preview.refresh(event.player_index)
  end)

-- Never leave a player on the local force across these.
script.on_event({ defines.events.on_pre_player_left_game, defines.events.on_player_died,
  defines.events.on_pre_player_removed, defines.events.on_pre_player_died }, function(event)
  local player = game.get_player(event.player_index)
  if player then swap.restore(player) end
  preview.forget(event.player_index)
end)
script.on_event(defines.events.on_selected_entity_changed, function(event)
  preview.hover(event.player_index)
end)
script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  if event.player_index and event.setting == "ldn-swap-force-preview" then
    swap.update(game.get_player(event.player_index))
    preview.refresh(event.player_index)
  end
end)
-- Safety net, every 5 s; only looks at players currently on a local force.
script.on_nth_tick(300, swap.watchdog)

script.on_event(defines.events.on_gui_opened, gui.on_opened)
script.on_event(defines.events.on_gui_checked_state_changed, gui.on_checked)
script.on_event(defines.events.on_gui_selection_state_changed, gui.on_selection)

script.on_event(defines.events.on_gui_closed, function(event)
  gui.on_closed(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  if roboports.is_local_roboport(entity) then
    roboports.eject_construction_robots(entity, game.get_player(event.player_index))
  elseif chests.is_eligible(entity) then
    chests.on_settings_changed(entity)
  end
end)

script.on_event(defines.events.on_player_fast_transferred, function(event)
  local entity = event.entity
  if event.from_player and roboports.is_local_roboport(entity) then
    roboports.eject_construction_robots(entity, game.get_player(event.player_index))
  end
end)

---------------------------------------------------------------------------
-- Forces: research bonuses and diplomacy
---------------------------------------------------------------------------

script.on_event({ defines.events.on_research_finished, defines.events.on_research_reversed }, function(event)
  forces.sync_technology(event.research)
end)
script.on_event({ defines.events.on_technology_effects_reset, defines.events.on_force_reset }, function(event)
  forces.sync_unlocks(event.force)
end)
script.on_event({ defines.events.on_force_friends_changed, defines.events.on_force_cease_fire_changed },
  forces.on_relations_changed)

script.on_event(defines.events.on_forces_merging, function(event)
  local local_name = storage.local_of[event.source.name]
  local source_local = local_name and game.forces[local_name]
  if source_local then
    game.merge_forces(source_local, forces.local_of(event.destination))
  end
end)

script.on_event(defines.events.on_forces_merged, function(event)
  local name = event.source_name
  local local_name = storage.local_of[name]
  if local_name then storage.owner_of[local_name] = nil end
  local owner_name = storage.owner_of[name]
  if owner_name then storage.local_of[owner_name] = nil end
  storage.local_of[name] = nil
  storage.owner_of[name] = nil
end)

---------------------------------------------------------------------------
-- Sweep of "Both" chests
---------------------------------------------------------------------------

script.on_event(defines.events.on_tick, chests.on_tick)

---------------------------------------------------------------------------
-- Remote interface (other mods, tests, console)
---------------------------------------------------------------------------

remote.add_interface("local-drone-network", {
  --- @return string? "global" | "local" | "both"
  get_mode = function(entity)
    return chests.is_eligible(entity) and chests.get_mode(entity) or nil
  end,
  set_mode = function(entity, mode)
    return shared.mode[mode] ~= nil and chests.set_mode(entity, mode)
  end,
  --- @return LuaEntity? replacement roboport
  set_range = function(entity, range)
    return roboports.is_local_roboport(entity) and roboports.set_range(entity, range) or nil
  end,
  --- Marks a local chest/roboport for deconstruction by its owner's robots.
  mark_for_deconstruction = function(entity, player)
    return deconstruction.mark(entity, player)
  end,
  get_local_force = function(force)
    return forces.local_of(game.forces[force] or force)
  end,
})
