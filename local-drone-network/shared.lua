-- Constants shared by the data and control stages.
local shared = {}

shared.prefix = "ldn-"

shared.roboport_item = "ldn-roboport"
shared.roboport_group = "ldn-roboport"
shared.technology = "ldn-local-drone-network"

-- Side length (in tiles) of the square logistic area, selectable in steps of 5.
shared.ranges = { 5, 10, 15, 20, 25 }
shared.default_range = 25

-- What the item actually places. The cursor preview of a real roboport is on
-- the player's force, so the engine would draw its connection to the global
-- network; this plain entity is swapped for the local roboport once built.
shared.placer_name = "ldn-roboport-placer"

-- Placeholder container replacing a local roboport marked for deconstruction.
shared.dismantle_name = "ldn-roboport-dismantle"

--- @param range integer side length of the logistic area
--- @return string
function shared.roboport_name(range)
  return "ldn-roboport-" .. range
end

-- Hidden logistic chest standing on the same tile as a "Both"-mode chest.
shared.twin_prefix = "ldn-twin-"

--- @param chest_name string
--- @return string
function shared.twin_name(chest_name)
  return shared.twin_prefix .. chest_name
end

shared.cycle_input = "ldn-cycle-network"

-- Network membership of a logistic chest.
shared.mode = {
  global = "global",
  ["local"] = "local",
  both = "both",
}
shared.mode_order = { "global", "local", "both" }

-- Blueprint / copy-paste tag key.
shared.tag = "ldn_mode"

return shared
