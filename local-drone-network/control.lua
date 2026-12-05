local shared = require("shared")
local forces = require("scripts.forces")
local chests = require("scripts.chests")
local roboports = require("scripts.roboports")
local gui = require("scripts.gui")
local deconstruction = require("scripts.deconstruction")
local preview = require("scripts.preview")
local network_view = require("scripts.network_view")
local chargers = require("scripts.chargers")
local transfer = require("scripts.transfer")

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local function init_storage()
  forces.init_storage()
  deconstruction.init_storage()
  preview.init_storage()
  network_view.init_storage()
  chargers.init_storage()
  transfer.init_storage()
end

script.on_init(function()
  init_storage()
  network_view.mark_all_dirty()
end)

script.on_configuration_changed(function()
  init_storage()
  network_view.mark_all_dirty()
  -- The "both" mode is gone: its twin chests empty into their chest.
  local dropped = chests.drain_legacy_twins()
  if dropped > 0 then game.print({ "ldn-message.legacy-dropped", dropped }) end
  transfer.validate()
  for owner in pairs(storage.local_of) do
    local force = game.forces[owner]
    if force then
      local tech = force.technologies[shared.technology]
      if tech and tech.researched then force.recipes[shared.roboport_item].enabled = true end
      forces.sync_research(force)
    end
  end
end)

---------------------------------------------------------------------------
-- Build / remove
---------------------------------------------------------------------------

local function on_built(event)
  local entity = event.entity or event.destination
  if not (entity and entity.valid) then return end
  if entity.name == shared.placer_name then
    roboports.from_placer(entity) -- raises script_raised_built for the roboport
  elseif roboports.is_local_roboport(entity) then
    roboports.on_built(entity)
    network_view.mark_dirty(entity.surface_index)
    preview.refresh_all()
  elseif transfer.is_transfer(entity) then
    transfer.on_built(entity, event.tags)
  elseif chargers.is_candidate(entity) then
    chargers.mark_dirty(entity.surface_index)
  elseif chests.is_eligible(entity) then
    local mode = event.tags and event.tags[shared.tag]
    if mode then chests.set_mode(entity, mode) end
  end
end

local function on_removed(event)
  local entity = event.entity
  local unit = entity and entity.valid and entity.unit_number
  if unit and roboports.is_local_roboport(entity) then
    -- Still there during the event: rebuild once it is actually gone.
    network_view.on_roboport_removing(entity)
  elseif unit then
    if transfer.is_transfer(entity) then
      if event.name == defines.events.on_entity_died or event.name == defines.events.script_raised_destroy then
        transfer.forget(unit) -- like a destroyed chest's content
      else
        transfer.on_removing(unit, event.player_index and game.get_player(event.player_index))
      end
    end
    chargers.remove(unit)
    deconstruction.forget(unit)
  end
end

local build_filter = {
  { filter = "type", type = "logistic-container" },
  { filter = "type", type = "roboport" },
  { filter = "name", name = shared.placer_name },
}
local transfer_filter = {}
for _, variant in pairs(shared.transfer_variants) do
  transfer_filter[#transfer_filter + 1] = { filter = "name", name = shared.transfer_chest_name(variant) }
end
local removal_filter = {
  { filter = "type", type = "logistic-container" },
  { filter = "name", name = shared.dismantle_name },
}
local removal_and_roboport_filter = {
  { filter = "type", type = "logistic-container" },
  { filter = "name", name = shared.dismantle_name },
  { filter = "type", type = "roboport" },
}

for _, name in pairs({ "on_built_entity", "on_robot_built_entity", "on_space_platform_built_entity",
  "script_raised_built", "script_raised_revive" }) do
  script.on_event(defines.events[name], on_built, build_filter)
end

for _, name in pairs({ "on_pre_player_mined_item", "on_robot_pre_mined", "on_space_platform_pre_mined",
  "on_entity_died", "script_raised_destroy" }) do
  script.on_event(defines.events[name], on_removed, removal_and_roboport_filter)
end

script.on_event(defines.events.on_object_destroyed, function(event)
  network_view.on_object_destroyed(event.registration_number)
  if event.type == defines.target_type.entity and event.useful_id then
    chargers.remove(event.useful_id)
    transfer.forget(event.useful_id)
    deconstruction.forget(event.useful_id)
  end
end)

script.on_event(defines.events.on_player_deconstructed_area, deconstruction.on_area)
script.on_event(defines.events.on_cancelled_deconstruction, function(event)
  deconstruction.on_cancelled(event)
  if event.entity and event.entity.valid then
    transfer.on_unmarked(event.entity)
    transfer.ensure_output(event.entity)
  end
end, removal_filter)
script.on_event(defines.events.on_marked_for_deconstruction, function(event)
  transfer.on_marked(event.entity)
end, transfer_filter)

---------------------------------------------------------------------------
-- Settings transfer: copy-paste and blueprints
---------------------------------------------------------------------------

script.on_event(defines.events.on_entity_settings_pasted, function(event)
  local source, destination = event.source, event.destination
  if chests.is_eligible(source) and chests.is_eligible(destination) then
    chests.set_mode(destination, chests.get_mode(source))
  elseif transfer.is_transfer(source) and transfer.is_transfer(destination) then
    transfer.set_direction(destination, transfer.get_direction(source))
    preview.refresh_all()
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
    elseif transfer.is_transfer(entity) then
      local direction = transfer.get_direction(entity)
      if direction ~= shared.direction.to_local then
        blueprint.set_blueprint_entity_tag(index, shared.direction_tag, direction)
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
  elseif transfer.is_transfer(entity) then
    local direction = transfer.cycle_direction(entity)
    if direction then text = { "ldn-message.direction-set", { "ldn-gui.direction-" .. direction } } end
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
  function(event) preview.refresh(event.player_index) end)
script.on_event(defines.events.on_pre_player_left_game, function(event)
  preview.forget(event.player_index)
end)
script.on_event(defines.events.on_pre_player_removed, function(event)
  preview.forget(event.player_index)
  network_view.forget(game.get_player(event.player_index))
end)

script.on_event(shared.logistic_view_input, function(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  network_view.toggle(player)
  preview.refresh(event.player_index) -- held/hover overlays step aside while the view is on
end)
script.on_event(defines.events.on_tick, transfer.on_tick)
script.on_nth_tick(30, function()
  network_view.flush()
  chargers.flush()
end)
script.on_event(defines.events.on_selected_entity_changed, function(event)
  preview.hover(event.player_index)
end)

script.on_event(defines.events.on_gui_opened, gui.on_opened)
script.on_event(defines.events.on_gui_checked_state_changed, gui.on_checked)
script.on_event(defines.events.on_gui_selection_state_changed, gui.on_selection)

script.on_event(defines.events.on_gui_closed, function(event)
  gui.on_closed(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  if roboports.is_local_roboport(entity) then
    roboports.eject_construction_robots(entity, game.get_player(event.player_index))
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

-- Local robots get the same research (speed, battery, cargo...) as their owner.
script.on_event({ defines.events.on_research_finished, defines.events.on_research_reversed }, function(event)
  forces.sync_research(event.research.force)
end)
script.on_event({ defines.events.on_technology_effects_reset, defines.events.on_force_reset }, function(event)
  forces.sync_research(event.force)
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
-- Remote interface (other mods, tests, console)
---------------------------------------------------------------------------

remote.add_interface("local-drone-network", {
  --- @return string? "global" | "local"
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
  --- @return string? "to-local" | "to-global" (transfer chests)
  get_direction = function(entity)
    return transfer.is_transfer(entity) and transfer.get_direction(entity) or nil
  end,
  set_direction = function(entity, direction)
    return transfer.set_direction(entity, direction)
  end,
  --- Runs on configuration change; exposed for tests.
  drain_legacy_twins = function()
    return chests.drain_legacy_twins()
  end,
})
