-- Constants shared by the data and control stages.
local shared = {}

shared.prefix = "ldn-"

shared.roboport_item = "ldn-roboport"
shared.roboport_group = "ldn-roboport"
shared.technology = "ldn-local-drone-network"

-- Side length (in tiles) of the square logistic area, selectable in steps of 5.
shared.ranges = { 5, 10, 15, 20, 25 }
shared.default_range = 25

-- What the item actually places. A real roboport in the cursor belongs to the
-- player's force, so the engine would preview its link to the global network;
-- this plain entity is swapped for the local roboport once built.
shared.placer_name = "ldn-roboport-placer"

-- Placeholder container replacing a local roboport marked for deconstruction.
shared.dismantle_name = "ldn-roboport-dismantle"

--- @param range integer side length of the logistic area
--- @return string
function shared.roboport_name(range)
  return "ldn-roboport-" .. range
end

-- Hidden logistic chest of the former "both" mode (up to 0.1.1), kept as a
-- prototype only so old saves load with their content; see chests.lua.
shared.twin_prefix = "ldn-twin-"

--- @param chest_name string
--- @return string
function shared.twin_name(chest_name)
  return shared.twin_prefix .. chest_name
end

-- Hidden charge-only roboport on the local force, under a roboport (or a
-- charging tower from another mod) of the owner force that stands inside
-- local coverage, so local robots charge there too.
shared.charger_prefix = "ldn-charger-"

--- @param roboport_name string
--- @return string
function shared.charger_name(roboport_name)
  return shared.charger_prefix .. roboport_name
end

-- Transfer chests: a requester in one network whose items are provided in
-- the other, through a hidden provider chest on the other force.
--   passive (white): provided on demand, like a passive provider chest;
--   active (black): pushed out to storage, like an active provider chest.
shared.transfer_variants = { "passive", "active" }

--- @param variant string "passive" | "active"
--- @return string
function shared.transfer_chest_name(variant)
  return "ldn-transfer-chest-" .. variant
end

--- @param variant string "passive" | "active"
--- @return string
function shared.transfer_output_name(variant)
  return "ldn-transfer-output-" .. variant
end

-- Direction of a transfer chest: requests in the first network, provides in
-- the second.
shared.direction = {
  to_local = "to-local",
  to_global = "to-global",
}
shared.direction_order = { "to-local", "to-global" }
shared.direction_tag = "ldn_direction"

shared.cycle_input = "ldn-cycle-network"
-- Mirrors the game's logistic network view key (L) to show local networks too.
shared.logistic_view_input = "ldn-logistic-networks"

-- Fill colour of local logistic areas (script overlay and placement preview).
shared.area_color = { r = 0.18, g = 0.08, b = 0.3, a = 0.18 }
-- Area of the roboport being placed: stronger, so it stands out over the rest.
shared.placement_color = { r = 0.45, g = 0.2, b = 0.75, a = 0.5 }

-- Network membership of a logistic chest.
shared.mode = {
  global = "global",
  ["local"] = "local",
}
shared.mode_order = { "global", "local" }

-- Blueprint / copy-paste tag key.
shared.tag = "ldn_mode"

return shared
