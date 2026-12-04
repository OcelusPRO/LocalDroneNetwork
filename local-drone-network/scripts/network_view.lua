-- Coverage of the local networks, the way the game shows the global ones,
-- on the map (chart render mode) and in the world, for players whose
-- logistic network display is on (L, or the roboport toggle of the map).
--
-- The game does not expose that state, so it is tracked from the key presses
-- (linked to the same game control). Pressing L again resynchronises it if
-- it ever drifts.
--
-- Coverage is rebuilt per surface and owner force only when a local roboport
-- changes (built, removed, resized), debounced to at most twice a second.
local shared = require("shared")
local geometry = require("scripts.geometry")
local chargers = require("scripts.chargers")

local network_view = {}

local MAP_COLOR = { r = 0.22, g = 0.1, b = 0.38, a = 0.3 }
local WORLD_COLOR = shared.area_color

function network_view.init_storage()
  storage.network_view = storage.network_view or {}    -- surface_index -> owner name -> {map=objects, world=objects}
  storage.network_view_dirty = storage.network_view_dirty or {} -- surface_index -> true
  storage.logistic_view = storage.logistic_view or {}  -- player_index -> true while L view is on
  storage.removing_roboports = storage.removing_roboports or {} -- registration number -> surface_index
end

local function destroy_all(objects)
  for _, object in pairs(objects or {}) do
    if object.valid then object.destroy() end
  end
end

--- Players of `owner` currently in logistic view.
--- @param owner LuaForce
--- @return LuaPlayer[]
local function viewers(owner)
  local result = {}
  for _, player in pairs(owner.players) do
    if storage.logistic_view[player.index] then result[#result + 1] = player end
  end
  return result
end

--- @param entry {map: LuaRenderObject[], world: LuaRenderObject[]}
--- @param players LuaPlayer[]
local function show(entry, players)
  local visible = #players > 0
  for _, objects in pairs({ entry.map, entry.world }) do
    for _, object in pairs(objects) do
      if object.valid then
        object.visible = visible
        if visible then object.players = players end
      end
    end
  end
end

--- Rebuilds the overlay of one surface for every owner force.
--- @param surface LuaSurface
local function rebuild(surface)
  local by_owner = storage.network_view[surface.index] or {}
  for _, entry in pairs(by_owner) do
    destroy_all(entry.map)
    destroy_all(entry.world)
  end
  by_owner = {}

  for owner_name, local_name in pairs(storage.local_of) do
    local owner = game.forces[owner_name]
    if owner then
      local rects = {}
      for _, roboport in pairs(surface.find_entities_filtered({ type = "roboport", force = local_name })) do
        local cell = roboport.logistic_cell
        local radius = cell and cell.logistic_radius or 0
        if radius > 0 then
          local p = roboport.position
          rects[#rects + 1] = { p.x - radius, p.y - radius, p.x + radius, p.y + radius }
        end
      end
      if #rects > 0 then
        local entry = { map = {}, world = {} }
        local players = viewers(owner)
        for _, r in pairs(geometry.union(rects)) do
          local left_top, right_bottom = { r[1], r[2] }, { r[3], r[4] }
          entry.map[#entry.map + 1] = rendering.draw_rectangle({
            color = MAP_COLOR, filled = true, left_top = left_top, right_bottom = right_bottom,
            surface = surface, render_mode = "chart", visible = false,
          })
          entry.world[#entry.world + 1] = rendering.draw_rectangle({
            color = WORLD_COLOR, filled = true, left_top = left_top, right_bottom = right_bottom,
            surface = surface, draw_on_ground = true, visible = false,
          })
        end
        show(entry, players)
        by_owner[owner_name] = entry
      end
    end
  end
  storage.network_view[surface.index] = next(by_owner) and by_owner or nil
end

--- @param surface_index integer
function network_view.mark_dirty(surface_index)
  storage.network_view_dirty[surface_index] = true
  chargers.mark_dirty(surface_index) -- coverage changed: so may the chargers
end

--- Removal events fire while the roboport still exists; rebuild after it is gone.
--- @param roboport LuaEntity
function network_view.on_roboport_removing(roboport)
  storage.removing_roboports[script.register_on_object_destroyed(roboport)] = roboport.surface_index
end

--- @param registration_number integer
function network_view.on_object_destroyed(registration_number)
  local surface_index = storage.removing_roboports[registration_number]
  if surface_index then
    storage.removing_roboports[registration_number] = nil
    network_view.mark_dirty(surface_index)
  end
end

function network_view.mark_all_dirty()
  for _, surface in pairs(game.surfaces) do network_view.mark_dirty(surface.index) end
end

--- Debounced rebuild (on_nth_tick).
function network_view.flush()
  if not next(storage.network_view_dirty) then return end
  for surface_index in pairs(storage.network_view_dirty) do
    local surface = game.get_surface(surface_index)
    if surface then rebuild(surface) else storage.network_view[surface_index] = nil end
  end
  storage.network_view_dirty = {}
end

--- Shows/hides the overlay for the players of `owner`.
--- @param owner LuaForce
local function refresh_viewers(owner)
  local players = viewers(owner)
  for _, by_owner in pairs(storage.network_view) do
    local entry = by_owner[owner.name]
    if entry then show(entry, players) end
  end
end

--- The player pressed the logistic network view key.
--- @param player LuaPlayer
function network_view.toggle(player)
  storage.logistic_view[player.index] = not storage.logistic_view[player.index] or nil
  refresh_viewers(player.force --[[@as LuaForce]])
end

--- @param player_index integer
--- @return boolean
function network_view.is_viewing(player_index)
  return storage.logistic_view[player_index] == true
end

--- @param player LuaPlayer
function network_view.forget(player)
  if storage.logistic_view[player.index] then
    storage.logistic_view[player.index] = nil
    refresh_viewers(player.force --[[@as LuaForce]])
  end
end

return network_view
