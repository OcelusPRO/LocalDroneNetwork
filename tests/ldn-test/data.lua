-- A charge-only tower like Robocharger's: a roboport without area or robots.
local charger = table.deepcopy(data.raw["roboport"]["roboport"])
charger.name = "test-charger"
charger.logistics_radius = 0
charger.construction_radius = 0
charger.logistics_connection_distance = nil
charger.robot_slots_count = 0
charger.material_slots_count = 0
charger.next_upgrade = nil
data:extend({ charger })
