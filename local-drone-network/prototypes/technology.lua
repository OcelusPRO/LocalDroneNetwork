local shared = require("shared")
local graphics = require("prototypes.graphics")

data:extend({
  {
    type = "recipe",
    name = shared.roboport_item,
    enabled = false,
    energy_required = 10,
    ingredients = {
      { type = "item", name = "roboport", amount = 1 },
      { type = "item", name = "advanced-circuit", amount = 10 },
    },
    results = { { type = "item", name = shared.roboport_item, amount = 1 } },
  },
  {
    type = "technology",
    name = shared.technology,
    icons = {
      {
        icon = "__base__/graphics/technology/logistic-robotics.png",
        icon_size = 256,
        tint = graphics.tint,
      },
    },
    prerequisites = { "logistic-robotics" },
    effects = {
      { type = "unlock-recipe", recipe = shared.roboport_item },
      { type = "unlock-recipe", recipe = shared.transfer_chest_name("passive") },
      { type = "unlock-recipe", recipe = shared.transfer_chest_name("active") },
    },
    -- Placeholder: data-final-fixes copies the cost of logistic-robotics so the
    -- price follows whatever vanilla, Space Age or Krastorio 2 set for it.
    unit = {
      count = 300,
      time = 30,
      ingredients = {
        { "automation-science-pack", 1 },
        { "logistic-science-pack", 1 },
        { "chemical-science-pack", 1 },
      },
    },
  },
  {
    type = "custom-input",
    name = shared.cycle_input,
    key_sequence = "ALT + N",
    action = "lua",
  },
  {
    type = "custom-input",
    name = shared.logistic_view_input,
    key_sequence = "",
    linked_game_control = "logistic-networks",
    action = "lua",
  },
})
