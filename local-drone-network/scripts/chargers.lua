-- Local robots charge at the roboports of their owner force (and at charging
-- towers from other mods, which are roboports without area) standing inside
-- local coverage.
--
-- Robots only charge at roboports of their own network, so such a roboport
-- gets a charger: a hidden roboport of the local force at the same position,
-- with the same charging pads but no area, no robots and no graphics. With no
-- area of its own, it joins the local network covering it and nothing else.
-- It draws power from the same poles, only while charging.
--
-- Chargers are reconciled per surface when local coverage changes (same
-- debounce as the coverage overlay) or a roboport of an owner force is built.
local shared = require("shared")
local forces = require("scripts.forces")

local chargers = {}

function chargers.init_storage()
  storage.chargers = storage.chargers or {}             -- roboport unit_number -> {main, twin}
  storage.chargers_dirty = storage.chargers_dirty or {} -- surface_index -> true
end

local has_charger = {}
--- @param name string roboport name
local function charger_exists(name)
  local cached = has_charger[name]
  if cached == nil then
    cached = prototypes.entity[shared.charger_name(name)] ~= nil
    has_charger[name] = cached
  end
  return cached
end

--- A roboport of a player force that could lend its pads to local robots.
--- @param entity LuaEntity
function chargers.is_candidate(entity)
  return entity.type == "roboport" and charger_exists(entity.name) and not forces.is_local(entity.force)
end

--- @param unit integer roboport unit_number
function chargers.remove(unit)
  local record = storage.chargers[unit]
  if not record then return end
  storage.chargers[unit] = nil
  if record.twin.valid then record.twin.destroy() end
end

--- @param surface_index integer
function chargers.mark_dirty(surface_index)
  storage.chargers_dirty[surface_index] = true
end

--- @param main LuaEntity
--- @param local_force LuaForce
local function create(main, local_force)
  local twin = main.surface.create_entity({
    name = shared.charger_name(main.name),
    position = main.position,
    force = local_force,
    quality = main.quality,
    create_build_effect_smoke = false,
  })
  if not twin then return end
  twin.destructible = false
  storage.chargers[main.unit_number] = { main = main, twin = twin }
  script.register_on_object_destroyed(main) -- useful_id = unit_number
end

--- Roboports of each owner force whose center lies inside a local area:
--- exactly where a roboport without area joins the local network.
--- @param surface LuaSurface
--- @return table<integer, {[1]: LuaEntity, [2]: LuaForce}>
local function wanted_on(surface)
  local wanted = {}
  for owner_name, local_name in pairs(storage.local_of) do
    local owner, local_force = game.forces[owner_name], game.forces[local_name]
    if owner and local_force then
      for _, port in pairs(surface.find_entities_filtered({ type = "roboport", force = local_force })) do
        local cell = port.logistic_cell
        local r = cell and cell.logistic_radius or 0
        if r > 0 then
          local p = port.position
          for _, main in pairs(surface.find_entities_filtered({
            type = "roboport", force = owner, area = { { p.x - r, p.y - r }, { p.x + r, p.y + r } },
          })) do
            local q = main.position
            if math.abs(q.x - p.x) <= r and math.abs(q.y - p.y) <= r and charger_exists(main.name) then
              wanted[main.unit_number] = { main, local_force }
            end
          end
        end
      end
    end
  end
  return wanted
end

--- @param surface LuaSurface
local function reconcile(surface)
  local wanted = wanted_on(surface)
  for unit, record in pairs(storage.chargers) do
    if not (record.main.valid and record.twin.valid) then
      chargers.remove(unit)
    elseif record.main.surface_index == surface.index and not wanted[unit] then
      chargers.remove(unit)
    end
  end
  for unit, entry in pairs(wanted) do
    local record = storage.chargers[unit]
    if not record then
      create(entry[1], entry[2])
    elseif record.twin.force ~= entry[2] then
      chargers.remove(unit)
      create(entry[1], entry[2])
    end
  end
end

--- Debounced reconcile (on_nth_tick).
function chargers.flush()
  if not next(storage.chargers_dirty) then return end
  for surface_index in pairs(storage.chargers_dirty) do
    local surface = game.get_surface(surface_index)
    if surface then reconcile(surface) end
  end
  storage.chargers_dirty = {}
end

return chargers
