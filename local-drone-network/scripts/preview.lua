-- While a player holds a local roboport or a logistic chest, show the logistic
-- areas of the local network (the engine only highlights the player's own
-- force). Drawn once per cursor change, visible to that player only.
local shared = require("shared")
local geometry = require("scripts.geometry")

local preview = {}

local SEARCH_RADIUS = 150
local AREA_COLOR = { r = 0.18, g = 0.08, b = 0.3, a = 0.18 }
local LINK_COLOR = { r = 0.9, g = 0.75, b = 0.1, a = 0.9 } -- vanilla-like yellow dashes

function preview.init_storage()
  storage.previews = storage.previews or {} -- player_index -> array of LuaRenderObject
end

local shows_preview = {}
--- @param name string item name
local function item_shows_preview(name)
  local cached = shows_preview[name]
  if cached == nil then
    local result = prototypes.item[name].place_result
    cached = result ~= nil and (result.name == shared.placer_name
      or (result.type == "logistic-container" and prototypes.entity[shared.twin_name(result.name)] ~= nil))
    shows_preview[name] = cached
  end
  return cached
end

--- @param player LuaPlayer
local function held_item(player)
  local stack = player.cursor_stack
  if stack and stack.valid_for_read then return stack.name end
  local ghost = player.cursor_ghost
  if ghost then
    local name = ghost.name
    return type(name) == "string" and name or name.name
  end
end

local function clear(player_index)
  local objects = storage.previews[player_index]
  if not objects then return end
  for _, object in pairs(objects) do
    if object.valid then object.destroy() end
  end
  storage.previews[player_index] = nil
end

--- Redraws (or clears) the overlay for one player.
--- @param player_index integer
function preview.refresh(player_index)
  clear(player_index)
  local player = game.get_player(player_index)
  if not (player and player.valid and player.connected) then return end
  local item = held_item(player)
  if not (item and item_shows_preview(item)) then return end
  local local_name = storage.local_of[player.force.name]
  if not local_name then return end

  local position, surface = player.position, player.surface
  local roboports = surface.find_entities_filtered({
    type = "roboport",
    force = local_name,
    area = {
      { position.x - SEARCH_RADIUS, position.y - SEARCH_RADIUS },
      { position.x + SEARCH_RADIUS, position.y + SEARCH_RADIUS },
    },
  })
  if #roboports == 0 then return end

  local rects, nodes = {}, {}
  for _, roboport in pairs(roboports) do
    local cell = roboport.logistic_cell
    local radius = cell and cell.logistic_radius or 0
    if radius > 0 then
      local p = roboport.position
      rects[#rects + 1] = { p.x - radius, p.y - radius, p.x + radius, p.y + radius }
      nodes[#nodes + 1] = { x = p.x, y = p.y, r = radius }
    end
  end

  -- Draw the union, not each area: overlapping translucent fills would darken.
  local objects, players = {}, { player }
  for _, r in pairs(geometry.union(rects)) do
    objects[#objects + 1] = rendering.draw_rectangle({
      color = AREA_COLOR, filled = true, left_top = { r[1], r[2] }, right_bottom = { r[3], r[4] },
      surface = surface, players = players, draw_on_ground = true,
    })
  end
  for _, link in pairs(geometry.spanning_links(nodes)) do
    local a, b = nodes[link[1]], nodes[link[2]]
    objects[#objects + 1] = rendering.draw_line({
      color = LINK_COLOR, width = 3, dash_length = 0.5, gap_length = 0.35,
      from = { a.x, a.y }, to = { b.x, b.y }, surface = surface, players = players,
    })
  end
  storage.previews[player_index] = objects
end

--- Refreshes every player currently showing an overlay (after a local
--- roboport is built, removed or resized).
function preview.refresh_all()
  for player_index in pairs(storage.previews) do
    preview.refresh(player_index)
  end
end

--- @param player_index integer
function preview.forget(player_index)
  clear(player_index)
end

return preview
