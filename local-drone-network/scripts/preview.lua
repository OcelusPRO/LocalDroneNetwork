-- Purple overlay of local logistic areas, drawn per player.
--
-- Local roboports do not use the engine's (orange) area visualisation, which
-- cannot be coloured per force. Instead:
--   * holding a local roboport or a logistic chest shows every local area
--     around the player, with dashed links between connected roboports
--     (the links are left to the engine while the player is swapped, see
--     scripts/swap.lua);
--   * hovering a local roboport, a Local chest or a Both chest shows the
--     areas of that entity's local network. For a Both chest the engine
--     still draws the global network, so both appear on top of each other.
-- Areas are drawn as a union of non-overlapping rectangles, so overlaps do
-- not darken.
local shared = require("shared")
local geometry = require("scripts.geometry")
local chests = require("scripts.chests")

local preview = {}

local SEARCH_RADIUS = 150
local AREA_COLOR = shared.area_color
local LINK_COLOR = { r = 0.9, g = 0.75, b = 0.1, a = 0.9 } -- vanilla-like yellow dashes

function preview.init_storage()
  storage.previews = storage.previews or {} -- player_index -> LuaRenderObject[] (held item)
  storage.hovers = storage.hovers or {}     -- player_index -> LuaRenderObject[] (hovered entity)
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function destroy_all(objects)
  if not objects then return end
  for _, object in pairs(objects) do
    if object.valid then object.destroy() end
  end
end

--- @param nodes {x: number, y: number, r: number}[]
--- @param with_links boolean
--- @return LuaRenderObject[]
local function draw(player, surface, nodes, with_links)
  local objects, players = {}, { player }
  local rects = {}
  for i, n in pairs(nodes) do rects[i] = { n.x - n.r, n.y - n.r, n.x + n.r, n.y + n.r } end
  for _, r in pairs(geometry.union(rects)) do
    objects[#objects + 1] = rendering.draw_rectangle({
      color = AREA_COLOR, filled = true, left_top = { r[1], r[2] }, right_bottom = { r[3], r[4] },
      surface = surface, players = players, draw_on_ground = true,
    })
  end
  if with_links then
    for _, link in pairs(geometry.spanning_links(nodes)) do
      local a, b = nodes[link[1]], nodes[link[2]]
      objects[#objects + 1] = rendering.draw_line({
        color = LINK_COLOR, width = 3, dash_length = 0.5, gap_length = 0.35,
        from = { a.x, a.y }, to = { b.x, b.y }, surface = surface, players = players,
      })
    end
  end
  return objects
end

--- @param roboport LuaEntity
local function node_of(roboport)
  local cell = roboport.logistic_cell
  local radius = cell and cell.logistic_radius or 0
  if radius <= 0 then return nil end
  local p = roboport.position
  return { x = p.x, y = p.y, r = radius }
end

---------------------------------------------------------------------------
-- Held item
---------------------------------------------------------------------------

local shows_preview = {}
--- @param name string item name
local function item_shows_preview(name)
  local cached = shows_preview[name]
  if cached == nil then
    local result = prototypes.item[name].place_result
    cached = result ~= nil and (result.type == "roboport" and result.name:sub(1, 13) == "ldn-roboport-"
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

--- Redraws (or clears) the held-item overlay of one player.
--- @param player_index integer
function preview.refresh(player_index)
  destroy_all(storage.previews[player_index])
  storage.previews[player_index] = nil
  local player = game.get_player(player_index)
  if not (player and player.valid and player.connected) then return end
  local item = held_item(player)
  if item and item_shows_preview(item) then
    local owner_name = storage.swapped[player_index] or player.force.name
    local local_name = storage.local_of[owner_name]
    if local_name then
      local position, surface = player.position, player.surface
      local nodes = {}
      for _, roboport in pairs(surface.find_entities_filtered({
        type = "roboport",
        force = local_name,
        area = {
          { position.x - SEARCH_RADIUS, position.y - SEARCH_RADIUS },
          { position.x + SEARCH_RADIUS, position.y + SEARCH_RADIUS },
        },
      })) do
        nodes[#nodes + 1] = node_of(roboport)
      end
      if #nodes > 0 then
        -- A swapped player gets the engine's own connection lines.
        storage.previews[player_index] = draw(player, surface, nodes, not storage.swapped[player_index])
      end
    end
  end
  -- The held overlay already covers anything a hover would show.
  preview.hover(player_index)
end

---------------------------------------------------------------------------
-- Hovered entity
---------------------------------------------------------------------------

--- Local logistic network the entity takes part in, if any.
--- @param entity LuaEntity
--- @return LuaLogisticNetwork?
local function local_network_of(entity)
  if entity.type == "roboport" then
    return storage.owner_of[entity.force.name] and entity.logistic_network or nil
  end
  if not chests.is_eligible(entity) then return nil end
  local mode = chests.get_mode(entity)
  if mode == shared.mode["local"] then return entity.logistic_network end
  if mode == shared.mode.both then
    local twin = chests.get_twin(entity)
    return twin and twin.logistic_network
  end
end

--- Redraws (or clears) the hover overlay of one player.
--- @param player_index integer
function preview.hover(player_index)
  destroy_all(storage.hovers[player_index])
  storage.hovers[player_index] = nil
  if storage.previews[player_index] then return end
  local player = game.get_player(player_index)
  local entity = player and player.connected and player.selected
  if not (entity and entity.valid) then return end
  local network = local_network_of(entity)
  if not (network and network.valid) then return end

  local nodes = {}
  for _, cell in pairs(network.cells) do
    local owner = cell.owner
    if owner.valid and owner.type == "roboport" then nodes[#nodes + 1] = node_of(owner) end
  end
  if #nodes == 0 then return end
  storage.hovers[player_index] = draw(player, entity.surface, nodes, false)
end

--- Refreshes every player currently showing an overlay (after a local
--- roboport is built, removed or resized, or a chest changed network).
function preview.refresh_all()
  for player_index in pairs(storage.previews) do preview.refresh(player_index) end
  for player_index in pairs(storage.hovers) do preview.hover(player_index) end
end

--- @param player_index integer
function preview.forget(player_index)
  destroy_all(storage.previews[player_index])
  destroy_all(storage.hovers[player_index])
  storage.previews[player_index] = nil
  storage.hovers[player_index] = nil
end

return preview
