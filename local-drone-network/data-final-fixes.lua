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
local recipe = data.raw["recipe"][shared.roboport_item]
local ingredients = {}
for _, ingredient in pairs(recipe.ingredients) do
  if data.raw["item"][ingredient.name] then
    ingredients[#ingredients + 1] = ingredient
  end
end
recipe.ingredients = ingredients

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
-- Twin chests: an invisible, non-colliding copy of every buildable logistic
-- chest. In "Both" mode the twin sits on the local force at the chest's
-- position and gives it a presence in the local network.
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
    and chest.name:sub(1, #shared.twin_prefix) ~= shared.twin_prefix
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
