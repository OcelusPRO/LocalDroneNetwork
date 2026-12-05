-- Transfer chests (white = passive output, black = active output): the
-- vanilla requester chest repainted, plus the hidden provider chest that
-- offers its items in the other network.
local shared = require("shared")

local base = data.raw["logistic-container"]["requester-chest"]
local base_item = data.raw["item"]["requester-chest"]
local graphics_path = "__local-drone-network__/graphics/"

--- Points every requester chest sprite of `t` to `file`.
local function retexture(t, file)
  for key, value in pairs(t) do
    if type(value) == "table" then
      retexture(value, file)
    elseif key == "filename" and type(value) == "string" and value:find("requester%-chest%.png") then
      t[key] = file
    end
  end
end

local prototypes = {}
for i, variant in pairs(shared.transfer_variants) do
  local name = shared.transfer_chest_name(variant)
  local icon = graphics_path .. "icon/transfer-chest-" .. variant .. ".png"

  local chest = table.deepcopy(base)
  chest.name = name
  chest.icon, chest.icons, chest.icon_size = icon, nil, 64
  chest.minable = { mining_time = base.minable.mining_time, result = name }
  chest.fast_replaceable_group = nil -- a replaced chest would lose its output
  chest.next_upgrade = nil
  chest.placeable_by = nil
  retexture(chest, graphics_path .. "entity/transfer-chest-" .. variant .. ".png")

  local output = {
    type = "logistic-container",
    name = shared.transfer_output_name(variant),
    localised_name = { "entity-name." .. name },
    icon = icon,
    icon_size = 64,
    hidden = true,
    hidden_in_factoriopedia = true,
    flags = {
      "not-on-map", "not-blueprintable", "not-deconstructable", "not-upgradable",
      "hide-alt-info", "not-flammable", "no-copy-paste", "not-in-kill-statistics",
      "not-repairable", "placeable-off-grid",
    },
    selectable_in_game = false,
    max_health = base.max_health,
    collision_box = base.collision_box,
    selection_box = base.selection_box,
    collision_mask = { layers = {} },
    logistic_mode = variant .. "-provider",
    inventory_size = base.inventory_size,
    quality_affects_inventory_size = base.quality_affects_inventory_size,
    render_not_in_network_icon = false,
  }

  local item = table.deepcopy(base_item)
  item.name = name
  item.icon, item.icons, item.icon_size = icon, nil, 64
  item.place_result = name
  item.order = (base_item.order or "b") .. "-z[ldn-transfer]-" .. i

  local recipe = {
    type = "recipe",
    name = name,
    enabled = false,
    energy_required = 1,
    ingredients = {
      { type = "item", name = "requester-chest", amount = 1 },
      { type = "item", name = variant .. "-provider-chest", amount = 1 },
    },
    results = { { type = "item", name = name, amount = 1 } },
  }

  prototypes[#prototypes + 1] = chest
  prototypes[#prototypes + 1] = output
  prototypes[#prototypes + 1] = item
  prototypes[#prototypes + 1] = recipe
end
data:extend(prototypes)
