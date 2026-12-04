local shared = require("shared")
local graphics = require("prototypes.graphics")

local vanilla = data.raw["roboport"]["roboport"]

--- Purple area shown while the entity is in the cursor (stronger than the script overlay).
local function area_visualisation(range)
  return {
    sprite = {
      filename = "__core__/graphics/white-square.png",
      priority = "extra-high-no-scale",
      width = 10, height = 10,
      tint = shared.placement_color,
    },
    distance = range / 2,
    draw_in_cursor = true,
    draw_on_selection = false,
  }
end

-- One prototype per selectable range: a roboport's radius is fixed in its
-- prototype, so changing the range swaps the entity for its sibling.
local function make_roboport(range)
  local roboport = {
    type = "roboport",
    name = shared.roboport_name(range),
    localised_name = { "entity-name.ldn-roboport" },
    localised_description = { "entity-description.ldn-roboport" },
    icons = graphics.icons(),
    flags = { "placeable-player", "player-creation" },
    fast_replaceable_group = shared.roboport_group,
    minable = { mining_time = 0.1, result = shared.roboport_item },
    placeable_by = { item = shared.roboport_item, count = 1 },
    hidden_in_factoriopedia = range ~= shared.default_range,
    max_health = 300,
    corpse = "ldn-roboport-remnants",
    dying_explosion = vanilla.dying_explosion,
    collision_box = { { -0.85, -0.85 }, { 0.85, 0.85 } },
    selection_box = { { -1, -1 }, { 1, 1 } },
    damaged_trigger_effect = vanilla.damaged_trigger_effect,
    resistances = table.deepcopy(vanilla.resistances),
    energy_source = {
      type = "electric",
      usage_priority = "secondary-input",
      input_flow_limit = "2.5MW",
      buffer_capacity = "50MJ",
    },
    recharge_minimum = "20MJ",
    energy_usage = "25kW",
    charging_energy = "500kW", -- per charging pad
    logistics_radius = range / 2,
    -- Logistic only: no construction area, so construction robots stay idle.
    construction_radius = 0,
    draw_construction_radius_visualization = false,
    -- The engine's area overlay is orange for every force; local areas are
    -- drawn purple by script instead (scripts/preview.lua), except the
    -- roboport being placed, shown by the visualisation below.
    draw_logistic_radius_visualization = false,
    radius_visualisation_specification = area_visualisation(range),
    charge_approach_distance = 3,
    robot_slots_count = 1, -- one stack: 50 robots
    material_slots_count = 0,
    stationing_offset = { 0, 0 },
    charging_offsets = { { -0.75, -0.5 }, { 0.75, 0.5 } },
    request_to_open_door_timeout = vanilla.request_to_open_door_timeout,
    spawn_and_station_height = 0.3,
    stationing_render_layer_swap_height = 0.87,
    radar_visualisation_color = { 0.2, 0.1, 0.3, 0.275 },
    impact_category = vanilla.impact_category,
    open_sound = vanilla.open_sound,
    close_sound = vanilla.close_sound,
    working_sound = vanilla.working_sound,
    open_door_trigger_effect = vanilla.open_door_trigger_effect,
    close_door_trigger_effect = vanilla.close_door_trigger_effect,
    circuit_wire_max_distance = vanilla.circuit_wire_max_distance,
    default_available_logistic_output_signal = vanilla.default_available_logistic_output_signal,
    default_total_logistic_output_signal = vanilla.default_total_logistic_output_signal,
    default_available_construction_output_signal = vanilla.default_available_construction_output_signal,
    default_total_construction_output_signal = vanilla.default_total_construction_output_signal,
    default_roboport_count_output_signal = vanilla.default_roboport_count_output_signal,
  }
  for key, value in pairs(graphics.roboport(vanilla)) do
    roboport[key] = value
  end
  return roboport
end

local prototypes = {}
for _, range in pairs(shared.ranges) do
  prototypes[#prototypes + 1] = make_roboport(range)
end

-- Stand-in used while a local roboport is marked for deconstruction: global
-- construction robots cannot deconstruct entities of another force, and
-- handing the roboport itself to the global force would merge the networks.
-- It holds the roboport's robots so they are picked up with it.
local base_graphics = graphics.roboport(vanilla)
prototypes[#prototypes + 1] = {
  type = "container",
  name = shared.dismantle_name,
  localised_name = { "entity-name.ldn-roboport-dismantle" },
  icons = graphics.icons(),
  flags = { "placeable-player", "player-creation", "not-blueprintable", "not-upgradable", "no-copy-paste" },
  hidden = true,
  hidden_in_factoriopedia = true,
  minable = { mining_time = 0.1, result = shared.roboport_item },
  placeable_by = { item = shared.roboport_item, count = 1 },
  max_health = 300,
  corpse = "ldn-roboport-remnants",
  collision_box = { { -0.85, -0.85 }, { 0.85, 0.85 } },
  selection_box = { { -1, -1 }, { 1, 1 } },
  inventory_size = 2,
  picture = base_graphics.base,
}

prototypes[#prototypes + 1] = {
  type = "simple-entity-with-owner",
  name = shared.placer_name,
  localised_name = { "entity-name.ldn-roboport" },
  localised_description = { "entity-description.ldn-roboport" },
  icons = graphics.icons(),
  -- Blueprintable so it can be placed as a ghost (ghost placement goes
  -- through the blueprint machinery); it never stays built, see from_placer.
  flags = { "placeable-player", "player-creation", "not-upgradable", "no-copy-paste" },
  hidden = true,
  hidden_in_factoriopedia = true,
  minable = { mining_time = 0.1, result = shared.roboport_item },
  placeable_by = { item = shared.roboport_item, count = 1 },
  max_health = 300,
  collision_box = { { -0.85, -0.85 }, { 0.85, 0.85 } },
  selection_box = { { -1, -1 }, { 1, 1 } },
  picture = base_graphics.base,
  radius_visualisation_specification = area_visualisation(shared.default_range),
}

local remnants = graphics.remnants()
if remnants then prototypes[#prototypes + 1] = remnants end

prototypes[#prototypes + 1] = {
  type = "item",
  name = shared.roboport_item,
  icons = graphics.icons(),
  subgroup = "logistic-network",
  order = "c[signal]-a[roboport]-b[ldn]",
  place_result = shared.placer_name,
  stack_size = 10,
  weight = 100 * kg,
  inventory_move_sound = data.raw["item"]["roboport"].inventory_move_sound,
  pick_sound = data.raw["item"]["roboport"].pick_sound,
  drop_sound = data.raw["item"]["roboport"].drop_sound,
}

data:extend(prototypes)
