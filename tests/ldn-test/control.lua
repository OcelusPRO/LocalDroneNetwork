-- Headless scenario: build both networks, run, then assert.
-- Run via tests/run.ps1 (creates a map, then benchmarks it).
local LDN = "local-drone-network"
local geometry = require("__local-drone-network__/scripts/geometry")

local function out(...)
  log("LDN-TEST " .. table.concat({ ... }, " "))
end

local results = { pass = 0, fail = 0 }
local function check(name, ok, detail)
  if ok then results.pass = results.pass + 1 else results.fail = results.fail + 1 end
  out(ok and "PASS" or "FAIL", name, detail and ("(" .. tostring(detail) .. ")") or "")
end

-- Away from the main layout: an unpowered local roboport, so its robots can
-- only charge at the charger of a powered tower of the owner force.
local function setup_chargers(surface, force)
  surface.request_to_generate_chunks({ 210, 0 }, 2)
  surface.force_generate_chunk_requests()
  for _, e in pairs(surface.find_entities_filtered({ area = { { 180, -30 }, { 240, 30 } } })) do
    if e.type ~= "character" then e.destroy() end
  end
  local tiles = {}
  for x = 180, 239 do for y = -30, 29 do tiles[#tiles + 1] = { name = "lab-dark-1", position = { x, y } } end end
  surface.set_tiles(tiles)
  local function make(name, pos, f)
    return surface.create_entity({ name = name, position = pos, force = f or force, raise_built = true })
  end
  local c = {}
  c.port = make("ldn-roboport-25", { 200, 0 })
  c.tower = make("test-charger", { 210, 0 })
  c.outside = make("test-charger", { 230, 0 })
  c.roboport = make("roboport", { 205, -9 })
  make("substation", { 213, 0 })
  local eei = make("electric-energy-interface", { 216, 0 })
  eei.power_production = 1e9
  eei.electric_buffer_size = 1e10
  c.robot = make("logistic-robot", { 200, 5 }, remote.call(LDN, "get_local_force", "player"))
  c.robot.energy = 1000
  return c
end

local function setup()
  local surface = game.surfaces.nauvis
  surface.always_day = true
  surface.request_to_generate_chunks({ 0, 0 }, 3)
  surface.force_generate_chunk_requests()
  local area = { { -40, -40 }, { 40, 40 } }
  for _, e in pairs(surface.find_entities_filtered({ area = area })) do
    if e.type ~= "character" then e.destroy() end
  end
  local tiles = {}
  for x = -40, 39 do for y = -40, 39 do tiles[#tiles + 1] = { name = "lab-dark-1", position = { x, y } } end end
  surface.set_tiles(tiles)

  local force = game.forces.player
  local function make(name, pos, extra)
    local spec = { name = name, position = pos, force = force, raise_built = true }
    for k, v in pairs(extra or {}) do spec[k] = v end
    local e = surface.create_entity(spec)
    assert(e, "could not create " .. name)
    return e
  end

  local eei = make("electric-energy-interface", { 0, 30 })
  eei.power_production = 1e9
  eei.electric_buffer_size = 1e10
  for x = -28, 28, 14 do for y = -28, 28, 14 do make("substation", { x, y }) end end

  local s = {}
  s.global_port = make("roboport", { -8, 0 })
  s.global_port.insert({ name = "logistic-robot", count = 20 })
  s.local_port = make("ldn-roboport-25", { 8, 0 })
  s.local_port.insert({ name = "logistic-robot", count = 20 })

  local function set(e, mode) remote.call(LDN, "set_mode", e, mode) end
  local function request(e, list)
    local section = e.get_logistic_sections().get_section(1) or e.get_logistic_sections().add_section()
    for i, r in pairs(list) do section.set_slot(i, { value = { name = r[1], quality = "normal" }, min = r[2] }) end
  end

  s.iron_global = make("passive-provider-chest", { -3, -6 })
  s.iron_global.insert({ name = "iron-plate", count = 100 })
  s.copper_local = make("passive-provider-chest", { 3, -6 })
  s.copper_local.insert({ name = "copper-plate", count = 100 })
  set(s.copper_local, "local")

  s.req_global = make("requester-chest", { -3, 6 })
  request(s.req_global, { { "iron-plate", 10 }, { "copper-plate", 10 } })
  s.req_local = make("requester-chest", { 3, 6 })
  request(s.req_local, { { "iron-plate", 10 }, { "copper-plate", 10 } })
  set(s.req_local, "local")
  -- Transfer chests. White: wood requested in the global network, offered in
  -- the local one. Black: bricks requested in the local network, pushed to
  -- global storage.
  s.wood_global = make("passive-provider-chest", { -3, -9 })
  s.wood_global.insert({ name = "wood", count = 50 })
  s.wood_req_local = make("requester-chest", { 6, -9 })
  request(s.wood_req_local, { { "wood", 10 } })
  set(s.wood_req_local, "local")
  s.xfer_white = make("ldn-transfer-chest-passive", { 14, -3 })
  request(s.xfer_white, { { "wood", 20 } })
  s.bricks_local = make("passive-provider-chest", { 12, -8 })
  s.bricks_local.insert({ name = "stone-brick", count = 50 })
  set(s.bricks_local, "local")
  s.xfer_black = make("ldn-transfer-chest-active", { 14, 3 })
  remote.call(LDN, "set_direction", s.xfer_black, "to-global")
  request(s.xfer_black, { { "stone-brick", 20 } })
  s.global_storage = make("storage-chest", { -12, -6 })

  -- Cross-force inserter: player inserter pulls from a local-force chest.
  s.ins_source = make("wooden-chest", { 10, -12 })
  s.ins_source.insert({ name = "stone", count = 5 })
  s.ins_source.force = remote.call(LDN, "get_local_force", "player")
  make("inserter", { 10, -13 }, { direction = defines.direction.south })
  s.ins_target = make("wooden-chest", { 10, -14 })

  s.global_port.insert({ name = "construction-robot", count = 10 })
  -- Replaced by the real roboport during creation, so create_entity returns nil.
  surface.create_entity({ name = "ldn-roboport-placer", position = { 30, -30 }, force = force, raise_built = true })
  s.decon_target = make("passive-provider-chest", { -1, -12 })
  set(s.decon_target, "local")
  s.decon_port = make("ldn-roboport-25", { 20, 20 })
  s.decon_port.insert({ name = "logistic-robot", count = 5 })
  s.cancel_port = make("ldn-roboport-15", { -20, -20 })
  s.cancel_port.insert({ name = "logistic-robot", count = 3 })
  s.c = setup_chargers(surface, force)
  storage.s = s
  out("setup done")
end

local function geometry_checks()
  local parts = geometry.union({ { 0, 0, 10, 10 }, { 5, 5, 15, 15 }, { 0, 0, 10, 10 } })
  local area, overlap = 0, false
  for i, a in pairs(parts) do
    area = area + (a[3] - a[1]) * (a[4] - a[2])
    for j, b in pairs(parts) do
      if i < j and a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] then overlap = true end
    end
  end
  check("union area", area == 175, area)
  -- Many staggered squares: area must match a brute-force tile count.
  local many = {}
  for i = 0, 40 do many[#many + 1] = { (i * 7) % 50, (i * 11) % 60, (i * 7) % 50 + 12, (i * 11) % 60 + 12 } end
  local covered = {}
  for _, r in pairs(many) do
    for x = r[1], r[3] - 1 do for y = r[2], r[4] - 1 do covered[x .. "," .. y] = true end end
  end
  local expected = 0
  for _ in pairs(covered) do expected = expected + 1 end
  local got = 0
  for _, r in pairs(geometry.union(many)) do got = got + (r[3] - r[1]) * (r[4] - r[2]) end
  check("union matches brute force", got == expected, got .. " vs " .. expected)
  check("union has no overlap", not overlap)
  local links = geometry.spanning_links({
    { x = 0, y = 0, r = 5 }, { x = 8, y = 0, r = 5 }, { x = 30, y = 0, r = 5 }, { x = 8, y = 8, r = 5 },
  })
  local touches_isolated = false
  for _, l in pairs(links) do if l[1] == 3 or l[2] == 3 then touches_isolated = true end end
  check("links form a tree", #links == 2, #links)
  check("isolated roboport unlinked", not touches_isolated)
end

local function research_checks()
  local owner = game.forces.player
  local local_force = remote.call(LDN, "get_local_force", "player")
  local profiler = helpers.create_profiler()
  owner.technologies["worker-robots-speed-1"].researched = true -- raises on_research_finished
  profiler.stop()
  log({ "", "LDN-TEST INFO research sync took ", profiler })
  check("robot speed synced", local_force.worker_robots_speed_modifier == owner.worker_robots_speed_modifier
    and owner.worker_robots_speed_modifier > 0, local_force.worker_robots_speed_modifier)
  check("technology synced", local_force.technologies["worker-robots-speed-1"].researched)
  check("still allied after sync", local_force.get_friend(owner) and owner.get_friend(local_force))
  check("still hostile to enemies", not local_force.get_cease_fire("enemy") and not game.forces.enemy.get_cease_fire(local_force))
  owner.technologies["worker-robots-speed-1"].researched = false -- on_research_reversed
  check("reversal synced", not local_force.technologies["worker-robots-speed-1"].researched)
end

-- Mode changes (even one per tick, like rapid clicks) never move, drop or
-- duplicate the chest's content.
local PROBE_MODES = { "local", "global", "local", "local", "global" }
local function probe_setup()
  local surface = game.surfaces.nauvis
  storage.probe = {}
  for i, name in pairs({ "passive-provider-chest", "active-provider-chest", "storage-chest", "requester-chest", "buffer-chest" }) do
    local chest = surface.create_entity({ name = name, position = { -6 + i * 3, 11 }, force = "player", raise_built = true,
      quality = prototypes.quality.legendary and "legendary" or nil })
    chest.insert({ name = "steel-plate", count = 150 })
    storage.probe[i] = chest
  end
  check("both mode is gone", not remote.call(LDN, "set_mode", storage.probe[1], "both")
    and remote.call(LDN, "get_mode", storage.probe[1]) == "global")
end
local function probe_check()
  local surface = game.surfaces.nauvis
  local bad = {}
  for _, chest in pairs(storage.probe) do
    local ground = #surface.find_entities_filtered({ type = "item-entity", position = chest.position, radius = 1.5 })
    if chest.get_item_count("steel-plate") ~= 150 or ground > 0 then
      bad[#bad + 1] = chest.name .. " " .. chest.get_item_count("steel-plate") .. " ground " .. ground
    end
  end
  check("mode changes keep the chest content", #bad == 0, table.concat(bad, ", "))
end

-- Saves from 0.1.1 may hold "both" chests with a twin: the twin empties into
-- its chest, which stays Global; what does not fit is dropped next to it.
local function legacy_checks()
  local surface = game.surfaces.nauvis
  local stack_size = prototypes.item["iron-plate"].stack_size
  local main = surface.create_entity({ name = "passive-provider-chest", position = { 30, 37 }, force = "player" })
  local inventory = main.get_inventory(defines.inventory.chest)
  for slot = 1, #inventory - 1 do inventory[slot].set_stack({ name = "iron-plate", count = stack_size }) end
  local local_force = remote.call(LDN, "get_local_force", "player")
  local twin = surface.create_entity({ name = "ldn-twin-passive-provider-chest", position = { 30, 37 }, force = local_force })
  twin.insert({ name = "iron-plate", count = 3 * stack_size })
  local empty_main = surface.create_entity({ name = "requester-chest", position = { 34, 37 }, force = "player" })
  surface.create_entity({ name = "ldn-twin-requester-chest", position = { 34, 37 }, force = local_force })
  local dropped = remote.call(LDN, "drain_legacy_twins")
  local ground = 0
  for _, e in pairs(surface.find_entities_filtered({ type = "item-entity", position = { 30, 37 }, radius = 15 })) do
    ground = ground + e.stack.count
  end
  check("legacy twin drained into its chest", main.get_item_count("iron-plate") == #inventory * stack_size,
    main.get_item_count("iron-plate"))
  check("legacy overflow dropped, nothing lost", dropped == 2 * stack_size and ground == 2 * stack_size,
    dropped .. " / " .. ground)
  check("legacy twins removed", #surface.find_entities_filtered({ name = { "ldn-twin-passive-provider-chest", "ldn-twin-requester-chest" } }) == 0)
  check("legacy chests become global", main.force.name == "player" and empty_main.force.name == "player")
end

local function count(e, item) return e.get_inventory(defines.inventory.chest).get_item_count(item) end

local function output_of(chest)
  local name = chest.name:gsub("ldn%-transfer%-chest%-", "ldn-transfer-output-")
  return chest.surface.find_entities_filtered({ name = name, position = chest.position })[1]
end

local function transfer_static_checks(s)
  local local_force = remote.call(LDN, "get_local_force", "player")
  local white, black = output_of(s.xfer_white), output_of(s.xfer_black)
  check("white transfer: global -> local", remote.call(LDN, "get_direction", s.xfer_white) == "to-local"
    and s.xfer_white.force.name == "player" and white and white.force == local_force
    and white.prototype.logistic_mode == "passive-provider")
  check("black transfer: local -> global", remote.call(LDN, "get_direction", s.xfer_black) == "to-global"
    and s.xfer_black.force == local_force and black and black.force.name == "player"
    and black.prototype.logistic_mode == "active-provider")
  check("transfer chest is not a Global/Local chest", remote.call(LDN, "get_mode", s.xfer_white) == nil)
  -- Direction round trip swaps both forces.
  remote.call(LDN, "set_direction", s.xfer_white, "to-global")
  local swapped = s.xfer_white.force == local_force and white.force.name == "player"
  remote.call(LDN, "set_direction", s.xfer_white, "to-local")
  check("direction swaps both forces", swapped and s.xfer_white.force.name == "player" and white.force == local_force)
  -- Blueprint tag restores the direction.
  local ghost = s.xfer_white.surface.create_entity({ name = "entity-ghost", inner_name = "ldn-transfer-chest-passive",
    position = { -12, 20 }, force = "player", tags = { ldn_direction = "to-global" } })
  local _, revived = ghost.revive({ raise_revive = true })
  check("transfer ghost tag -> direction", revived and remote.call(LDN, "get_direction", revived) == "to-global"
    and output_of(revived) ~= nil)
end

local function in_global_storage(surface, item)
  local total = 0
  for _, chest in pairs(surface.find_entities_filtered({ name = "storage-chest", force = "player" })) do
    total = total + count(chest, item)
  end
  return total
end

-- Wood held by the chest, global storage and robots in flight.
local function wood_in_transit(surface, chest)
  local total = in_global_storage(surface, "wood") + (chest.valid and count(chest, "wood") or 0)
  for _, robot in pairs(surface.find_entities_filtered({ type = { "construction-robot", "logistic-robot" } })) do
    total = total + robot.get_inventory(defines.inventory.robot_cargo).get_item_count("wood")
  end
  return total
end

local function transfer_final_checks(s)
  local surface = s.xfer_white.surface
  check("white transfer fed the local network", count(s.wood_req_local, "wood") >= 10, count(s.wood_req_local, "wood"))
  check("black transfer filled global storage", in_global_storage(surface, "stone-brick") > 0,
    in_global_storage(surface, "stone-brick"))
  -- Robots deconstructing it take the output's items with the chest's.
  local output = output_of(s.xfer_white)
  storage.xfer_wood = wood_in_transit(surface, s.xfer_white) + (output and count(output, "wood") or 0)
  storage.xfer_output = output
  s.xfer_white.order_deconstruction("player")
  local black = output_of(s.xfer_black)
  s.xfer_black.die()
  check("output removed when the chest dies", not (black and black.valid))
end

local function transfer_late_checks(s)
  local held = wood_in_transit(game.surfaces.nauvis, s.xfer_white)
  check("deconstructing a transfer chest keeps its output's items", held == storage.xfer_wood
    and not storage.xfer_output.valid, held .. " / " .. storage.xfer_wood)
end

-- Deconstructing filled chests: robots empty them first, nothing on the ground.
-- A Local chest, and a transfer chest whose hidden output holds items.
local function decon_setup()
  local surface = game.surfaces.nauvis
  local d = {}
  d.chest = surface.create_entity({ name = "passive-provider-chest", position = { -20, 12 }, force = "player", raise_built = true })
  d.chest.insert({ name = "iron-gear-wheel", count = 10 })
  remote.call(LDN, "set_mode", d.chest, "local")
  d.xfer = surface.create_entity({ name = "ldn-transfer-chest-passive", position = { -24, 12 }, force = "player", raise_built = true })
  d.xfer.insert({ name = "iron-stick", count = 5 })
  output_of(d.xfer).insert({ name = "iron-stick", count = 15 })
  d.output = output_of(d.xfer)
  check("mark filled local chest", remote.call(LDN, "mark_for_deconstruction", d.chest))
  d.xfer.order_deconstruction("player")
  storage.decon = d
end

local function decon_late_checks()
  local d = storage.decon
  local surface = game.surfaces.nauvis
  local ground = 0
  for _, e in pairs(surface.find_entities_filtered({ type = "item-entity", area = { { -27, 9 }, { -17, 15 } } })) do
    ground = ground + e.stack.count
  end
  check("filled chests deconstructed", not d.chest.valid and not d.xfer.valid and not d.output.valid)
  check("deconstruction empties chests first: nothing on the ground", ground == 0, ground)
  local held = in_global_storage(surface, "iron-gear-wheel")
  local sticks = in_global_storage(surface, "iron-stick")
  check("deconstructed chests' items reach storage", held == 10 and sticks == 20, held .. " gears, " .. sticks .. " sticks")
end

local function static_checks(s)
  transfer_static_checks(s)
  decon_setup()
  probe_setup()
  legacy_checks()
  research_checks()
  geometry_checks()
  local local_force = remote.call(LDN, "get_local_force", "player")
  check("roboport moved to local force", s.local_port.force == local_force, s.local_port.force.name)
  check("modes", remote.call(LDN, "get_mode", s.copper_local) == "local"
    and remote.call(LDN, "get_mode", s.iron_global) == "global")
  local placed = s.local_port.surface.find_entities_filtered({ name = "ldn-roboport-25", position = { 30, -30 } })[1]
  check("placer becomes local roboport", placed and placed.force == local_force
    and #s.local_port.surface.find_entities_filtered({ name = "ldn-roboport-placer" }) == 0)
  local gnet, lnet = s.global_port.logistic_network, s.local_port.logistic_network
  check("networks distinct", gnet and lnet and gnet ~= lnet)

  -- Blueprint capture of friend-force entities.
  local inv = game.create_inventory(1)
  inv[1].set_stack("blueprint")
  local mapping = inv[1].create_blueprint({ surface = s.local_port.surface, force = "player", area = { { 1, -8 }, { 5, -4 } } })
  local names = {}
  for _, e in pairs(mapping) do names[#names + 1] = e.name .. "@" .. e.force.name end
  out("INFO blueprint captured:", table.concat(names, ","))
  inv.destroy()

  -- Deconstruction planner on friend entity.
  s.copper_local.surface.deconstruct_area({ area = { { 2.5, -6.5 }, { 3.5, -5.5 } }, force = "player" })
  out("INFO deconstruct marks local chest:", tostring(s.copper_local.to_be_deconstructed()))
  check("mark local chest", remote.call(LDN, "mark_for_deconstruction", s.decon_target))
  check("mark local roboport", remote.call(LDN, "mark_for_deconstruction", s.decon_port))
  s.decon_port = nil
  local stand_ins = s.local_port.surface.find_entities_filtered({ name = "ldn-roboport-dismantle" })
  check("stand-in holds robots", #stand_ins == 1 and stand_ins[1].get_inventory(defines.inventory.chest).get_item_count("logistic-robot") == 5)
  -- Mark then cancel: the roboport comes back on the local force with its robots.
  remote.call(LDN, "mark_for_deconstruction", s.cancel_port)
  local stand_in = s.local_port.surface.find_entity("ldn-roboport-dismantle", { -20, -20 })
  check("cancel finds stand-in", stand_in ~= nil)
  if stand_in then stand_in.cancel_deconstruction("player") end
  local restored = s.local_port.surface.find_entity("ldn-roboport-15", { -20, -20 })
  check("cancel restores roboport", restored and restored.force.name == "ldn-local-player"
    and restored.get_inventory(defines.inventory.roboport_robot).get_item_count("logistic-robot") == 3)
end


local charger_checks
local function final_checks(s)
  check("local roboport powered", s.local_port.energy > 0, s.local_port.energy)
  check("global requester got iron", count(s.req_global, "iron-plate") >= 10, count(s.req_global, "iron-plate"))
  check("global requester got no copper", count(s.req_global, "copper-plate") == 0, count(s.req_global, "copper-plate"))
  check("local requester got copper", count(s.req_local, "copper-plate") >= 10, count(s.req_local, "copper-plate"))
  check("local requester got no iron", count(s.req_local, "iron-plate") == 0, count(s.req_local, "iron-plate"))
  check("cross-force inserter", count(s.ins_target, "stone") > 0, count(s.ins_target, "stone"))

  check("global bots deconstructed local chest", not s.decon_target.valid)
  check("global bots deconstructed local roboport",
    #s.local_port.surface.find_entities_filtered({ name = { "ldn-roboport-dismantle", "ldn-roboport-25" }, area = { { 18, 18 }, { 22, 22 } } }) == 0)
  local character = s.local_port.surface.create_entity({ name = "character", position = { 0, 12 }, force = "player" })
  local mined = character.mine_entity(s.req_local)
  out("INFO character mined local chest:", tostring(mined), "inv copper:", character.get_main_inventory().get_item_count("copper-plate"))

  -- Range swap keeps robots and energy.
  local before = s.local_port.logistic_network.all_logistic_robots
  local energy = s.local_port.energy
  local swapped = remote.call(LDN, "set_range", s.local_port, 10)
  check("range swap", swapped and swapped.valid and swapped.name == "ldn-roboport-10")
  if swapped then
    check("range swap keeps robots", swapped.logistic_network.all_logistic_robots == before,
      before .. "->" .. swapped.logistic_network.all_logistic_robots)
    check("range swap keeps energy", math.abs(swapped.energy - energy) < 1, energy .. "->" .. swapped.energy)
    check("range swap keeps force", swapped.force.name == "ldn-local-player", swapped.force.name)
    s.local_port = swapped
  end

  -- Ghost carrying blueprint tags is revived into the right mode.
  local surface = s.global_port.surface
  local ghost = surface.create_entity({ name = "entity-ghost", inner_name = "requester-chest", position = { -12, 14 },
    force = "player", tags = { ldn_mode = "local" } })
  local _, revived = ghost.revive({ raise_revive = true })
  check("ghost tag -> local", revived and remote.call(LDN, "get_mode", revived) == "local")
  ghost = surface.create_entity({ name = "entity-ghost", inner_name = "storage-chest", position = { -12, 17 },
    force = "player", tags = { ldn_mode = "both" } })
  _, revived = ghost.revive({ raise_revive = true })
  check("old both tag -> global", revived and remote.call(LDN, "get_mode", revived) == "global")

  -- A ghost of the local roboport item, once built by robots, becomes a local roboport.
  ghost = surface.create_entity({ name = "entity-ghost", inner_name = "ldn-roboport-placer", position = { -30, 30 }, force = "player" })
  check("local roboport ghost can be placed", ghost ~= nil)
  if ghost then ghost.revive({ raise_revive = true }) end
  local built = surface.find_entities_filtered({ name = "ldn-roboport-25", position = { -30, 30 } })[1]
  check("ghost builds a local roboport", built and built.force.name == "ldn-local-player")

  -- Defaults: anything built without settings is global, even inside a local area.
  local plain = surface.create_entity({ name = "requester-chest", position = { 6, 3 }, force = "player", raise_built = true })
  check("new chest in local area defaults to global", remote.call(LDN, "get_mode", plain) == "global"
    and plain.force.name == "player")
  ghost = surface.create_entity({ name = "entity-ghost", inner_name = "storage-chest", position = { 6, 4 }, force = "player" })
  _, revived = ghost.revive({ raise_revive = true })
  check("untagged ghost defaults to global", revived and remote.call(LDN, "get_mode", revived) == "global")
  local cycled = { remote.call(LDN, "get_mode", plain) }
  for _ = 1, 2 do
    remote.call(LDN, "set_mode", plain, ({ global = "local", ["local"] = "global" })[cycled[#cycled]])
    cycled[#cycled + 1] = remote.call(LDN, "get_mode", plain)
  end
  check("mode cycle global -> local -> global", table.concat(cycled, ",") == "global,local,global",
    table.concat(cycled, ","))

  -- Map overlay of local coverage (rebuilt on a 30-tick debounce).
  local chart, world = 0, 0
  for _, object in pairs(rendering.get_all_objects(LDN)) do
    if object.render_mode == "chart" then chart = chart + 1 else world = world + 1 end
  end
  check("local coverage drawn on the map", chart > 0, chart .. " chart / " .. world .. " world")
  local shown = 0
  for _, object in pairs(rendering.get_all_objects(LDN)) do
    if object.render_mode == "chart" and object.visible then shown = shown + 1 end
  end
  check("map coverage hidden while the logistic display is off", shown == 0, shown)

  transfer_final_checks(s)
  charger_checks(s.c)
end

local function find_charger(c, main)
  return c.port.surface.find_entities_filtered({ name = "ldn-charger-" .. main.name, position = main.position })[1]
end

function charger_checks(c)
  local local_force = remote.call(LDN, "get_local_force", "player")
  local twin = find_charger(c, c.tower)
  check("charger under a charging tower in local coverage", twin and twin.force == local_force)
  check("charger joins the local network", twin and twin.logistic_network ~= nil
    and twin.logistic_network == c.port.logistic_network)
  check("no charger outside local coverage", find_charger(c, c.outside) == nil)
  check("charger under a global roboport in local coverage", find_charger(c, c.roboport) ~= nil)
  check("local robot charged at the charger", storage.charged, c.robot.valid and c.robot.energy)
  check("global network untouched", c.tower.logistic_network ~= c.port.logistic_network)
  c.roboport.destroy({ raise_destroy = true })
  check("charger removed with its roboport", #c.port.surface.find_entities_filtered({ name = "ldn-charger-roboport" }) == 0)
  c.port = remote.call(LDN, "set_range", c.port, 5)
end

local function late_checks(s)
  transfer_late_checks(s)
  decon_late_checks()
  check("charger removed when coverage shrinks", find_charger(s.c, s.c.tower) == nil)
  out("RESULT", results.pass, "passed,", results.fail, "failed")
end

script.on_init(setup)

script.on_event(defines.events.on_tick, function(event)
  local s = storage.s
  -- Assertions only run headless; with a player connected the map is a sandbox.
  if not s or #game.connected_players > 0 then return end
  if event.tick == 5 then static_checks(s) end
  if event.tick % 10 == 0 and s.c.robot.valid and s.c.robot.energy > 1000 then storage.charged = true end
  if event.tick >= 100 and event.tick < 100 + #PROBE_MODES then
    for _, chest in pairs(storage.probe) do remote.call(LDN, "set_mode", chest, PROBE_MODES[event.tick - 99]) end
  end
  if event.tick == 200 then probe_check() end
  if event.tick == 3000 then final_checks(s) end
  if event.tick == 60 then
    local d = storage.decon
    check("marked transfer chest drains its output", d.output.valid and d.output.get_item_count() == 0
      and d.xfer.get_item_count("iron-stick") == 20, d.output.get_item_count() .. " / " .. d.xfer.get_item_count())
  end
  if event.tick == 3900 then late_checks(s) end
end)

-- Sandbox kit for manual testing (tests/play.ps1).
script.on_event(defines.events.on_player_created, function(event)
  local player = game.get_player(event.player_index)
  player.cheat_mode = true
  player.force.research_all_technologies()
  local kit = {
    { "ldn-roboport", 10 }, { "roboport", 5 },
    { "ldn-transfer-chest-passive", 10 }, { "ldn-transfer-chest-active", 10 }, { "logistic-robot", 200 }, { "construction-robot", 50 },
    { "passive-provider-chest", 20 }, { "active-provider-chest", 20 }, { "storage-chest", 20 },
    { "requester-chest", 20 }, { "buffer-chest", 20 }, { "substation", 20 }, { "inserter", 20 },
    { "iron-plate", 400 }, { "copper-plate", 400 },
    { "deconstruction-planner", 1 }, { "blueprint", 1 }, { "upgrade-planner", 1 },
  }
  for _, item in pairs(kit) do
    if prototypes.item[item[1]] then player.insert({ name = item[1], count = item[2] }) end
  end
end)
