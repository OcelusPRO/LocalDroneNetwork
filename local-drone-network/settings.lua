data:extend({
  {
    type = "bool-setting",
    name = "ldn-allow-on-space-platforms",
    setting_type = "startup",
    default_value = false,
    order = "a",
  },
  {
    type = "int-setting",
    name = "ldn-sync-per-tick",
    setting_type = "runtime-global",
    default_value = 10,
    minimum_value = 1,
    maximum_value = 500,
    order = "b",
  },
  {
    type = "bool-setting",
    name = "ldn-swap-force-preview",
    setting_type = "runtime-per-user",
    default_value = true,
    order = "c",
  },
})
