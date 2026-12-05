-- Runs last so it sees the final state of every other mod (Space Age,
-- Krastorio 2, warehouse mods...).
local shared = require("shared")

local vanilla_roboport = data.raw["roboport"]["roboport"]

---------------------------------------------------------------------------
-- Technology cost follows logistic-robotics (vanilla / Space Age / K2).
---------------------------------------------------------------------------
local tech = data.raw["technology"][shared.technology]
local reference = data.raw["technology"]["logistic-robotics"]
if reference and reference.unit then
  tech.unit = table.deepcopy(reference.unit)
elseif reference and reference.research_trigger then
  tech.unit = nil
  tech.research_trigger = table.deepcopy(reference.research_trigger)
end
if not reference then
  tech.prerequisites = {}
end

---------------------------------------------------------------------------
-- Recipe: drop any ingredient a mod removed.
---------------------------------------------------------------------------
local recipe_names = { shared.roboport_item }
for _, variant in pairs(shared.transfer_variants) do recipe_names[#recipe_names + 1] = shared.transfer_chest_name(variant) end
for _, name in pairs(recipe_names) do
  local recipe = data.raw["recipe"][name]
  local ingredients = {}
  for _, ingredient in pairs(recipe.ingredients) do
    if data.raw["item"][ingredient.name] then
      ingredients[#ingredients + 1] = ingredient
    end
  end
  recipe.ingredients = ingredients
end

---------------------------------------------------------------------------
-- Surface conditions / heating mirror the vanilla roboport (Space Age sets
-- them in its data-updates), unless space platforms are allowed.
---------------------------------------------------------------------------
local allow_platforms = settings.startup["ldn-allow-on-space-platforms"].value
local placed = { data.raw["simple-entity-with-owner"][shared.placer_name] }
for _, range in pairs(shared.ranges) do
  local roboport = data.raw["roboport"][shared.roboport_name(range)]
  roboport.heating_energy = vanilla_roboport.heating_energy
  placed[#placed + 1] = roboport
end
for _, entity in pairs(placed) do
  entity.surface_conditions = not allow_platforms
    and table.deepcopy(vanilla_roboport.surface_conditions) or nil
end

---------------------------------------------------------------------------
-- Legacy twin chests of the "both" mode (up to 0.1.1). No longer created;
-- kept so that saves from those versions load with their twins (and items)
-- intact, until chests.drain_legacy_twins() empties them.
---------------------------------------------------------------------------
local function has_flag(prototype, flag)
  for _, f in pairs(prototype.flags or {}) do
    if f == flag then return true end
  end
  return false
end

local function is_eligible(chest)
  return not chest.hidden
    and chest.minable ~= nil
    and has_flag(chest, "player-creation")
    and chest.name:sub(1, #shared.prefix) ~= shared.prefix
end

local twins = {}
for _, chest in pairs(data.raw["logistic-container"]) do
  if is_eligible(chest) then
    twins[#twins + 1] = {
      type = "logistic-container",
      name = shared.twin_name(chest.name),
      localised_name = { "entity-name.ldn-twin", { "entity-name." .. chest.name } },
      icons = chest.icons,
      icon = chest.icon,
      icon_size = chest.icon_size,
      hidden = true,
      hidden_in_factoriopedia = true,
      flags = {
        "not-on-map", "not-blueprintable", "not-deconstructable", "not-upgradable",
        "hide-alt-info", "not-flammable", "no-copy-paste", "not-in-kill-statistics",
        "not-repairable",
      },
      selectable_in_game = false,
      max_health = chest.max_health or 100,
      collision_box = chest.collision_box,
      selection_box = chest.selection_box,
      collision_mask = { layers = {} },
      logistic_mode = chest.logistic_mode,
      inventory_size = chest.inventory_size,
      inventory_type = chest.inventory_type,
      quality_affects_inventory_size = chest.quality_affects_inventory_size,
      max_logistic_slots = chest.max_logistic_slots,
      trash_inventory_size = chest.trash_inventory_size,
      render_not_in_network_icon = false,
      use_exact_mode = chest.use_exact_mode,
    }
  end
end
if #twins > 0 then data:extend(twins) end

---------------------------------------------------------------------------
-- Chargers: a hidden, charge-only copy of every buildable roboport with
-- charging pads (vanilla, K2, charging towers such as Robocharger). No area,
-- no robots, no graphics: it only lends its pads to local robots.
---------------------------------------------------------------------------
local function empty_sprite()
  return { filename = "__core__/graphics/empty.png", size = 1 }
end

local function has_pads(roboport)
  return (roboport.charging_offsets and next(roboport.charging_offsets) ~= nil)
    or (roboport.charging_station_count or 0) > 0
end

local chargers = {}
for name, roboport in pairs(data.raw["roboport"]) do
  if name:sub(1, #shared.prefix) ~= shared.prefix and has_flag(roboport, "player-creation") and has_pads(roboport) then
    local energy_source = table.deepcopy(roboport.energy_source)
    energy_source.emissions_per_minute = nil
    energy_source.render_no_power_icon = false
    energy_source.render_no_network_icon = false
    chargers[#chargers + 1] = {
      type = "roboport",
      name = shared.charger_name(name),
      localised_name = { "entity-name.ldn-charger", { "entity-name." .. name } },
      icons = roboport.icons,
      icon = roboport.icon,
      icon_size = roboport.icon_size,
      hidden = true,
      hidden_in_factoriopedia = true,
      flags = {
        "not-on-map", "not-blueprintable", "not-deconstructable", "not-upgradable",
        "hide-alt-info", "not-flammable", "no-copy-paste", "not-in-kill-statistics",
        "not-repairable", "placeable-off-grid",
      },
      selectable_in_game = false,
      max_health = roboport.max_health or 100,
      collision_box = roboport.collision_box,
      selection_box = roboport.selection_box,
      collision_mask = { layers = {} },
      energy_source = energy_source,
      energy_usage = "1W",
      recharge_minimum = roboport.recharge_minimum,
      charging_energy = roboport.charging_energy,
      charging_offsets = table.deepcopy(roboport.charging_offsets),
      charging_station_count = roboport.charging_station_count,
      charging_distance = roboport.charging_distance,
      charging_station_shift = roboport.charging_station_shift,
      charging_threshold_distance = roboport.charging_threshold_distance,
      charge_approach_distance = roboport.charge_approach_distance,
      stationing_offset = roboport.stationing_offset,
      spawn_and_station_height = roboport.spawn_and_station_height,
      spawn_and_station_shadow_height_offset = roboport.spawn_and_station_shadow_height_offset,
      request_to_open_door_timeout = roboport.request_to_open_door_timeout,
      logistics_radius = 0,
      construction_radius = 0,
      robot_slots_count = 0,
      material_slots_count = 0,
      draw_logistic_radius_visualization = false,
      draw_construction_radius_visualization = false,
      base = empty_sprite(),
      base_patch = empty_sprite(),
      base_animation = empty_sprite(),
      door_animation_up = empty_sprite(),
      door_animation_down = empty_sprite(),
      recharging_animation = empty_sprite(),
    }
  end
end
if #chargers > 0 then data:extend(chargers) end
