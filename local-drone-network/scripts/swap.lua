-- While a player holds a local roboport, the player is moved to the local
-- force. The cursor preview then belongs to the local force, so the engine
-- itself draws the connection lines and highlights the local network.
-- The player goes back to the owner force as soon as the item leaves the
-- cursor; a watchdog catches any missed case.
local shared = require("shared")
local forces = require("scripts.forces")

local swap = {}

local SETTING = "ldn-swap-force-preview"

function swap.init_storage()
  storage.swapped = storage.swapped or {} -- player_index -> owner force name
end

--- @param player LuaPlayer
--- @return boolean
local function holds_roboport(player)
  local stack = player.cursor_stack
  if stack and stack.valid_for_read then return stack.name == shared.roboport_item end
  local ghost = player.cursor_ghost
  if ghost then
    local name = ghost.name
    return (type(name) == "string" and name or name.name) == shared.roboport_item
  end
  return false
end

--- @param player LuaPlayer
local function wants_swap(player)
  return player.connected
    and settings.get_player_settings(player)[SETTING].value
    and holds_roboport(player)
end

--- @param player LuaPlayer
function swap.restore(player)
  local owner_name = storage.swapped[player.index]
  if not owner_name then return end
  storage.swapped[player.index] = nil
  local owner = game.forces[owner_name]
  if owner and forces.is_local(player.force) then player.force = owner end
end

--- Swaps or restores the player according to what they hold.
--- @param player LuaPlayer
function swap.update(player)
  if not (player and player.valid) then return end
  local swapped = storage.swapped[player.index] ~= nil
  if wants_swap(player) then
    if not swapped and not forces.is_local(player.force) then
      local owner = player.force --[[@as LuaForce]]
      storage.swapped[player.index] = owner.name
      player.force = forces.local_of(owner)
    end
  elseif swapped then
    swap.restore(player)
  end
end

--- @param player LuaPlayer
--- @return boolean
function swap.is_swapped(player)
  return storage.swapped[player.index] ~= nil
end

--- Periodic safety net: nobody stays on a local force unless they are
--- holding a local roboport right now.
function swap.watchdog()
  for player_index in pairs(storage.swapped) do
    local player = game.get_player(player_index)
    if not player then
      storage.swapped[player_index] = nil
    elseif not forces.is_local(player.force) then
      storage.swapped[player_index] = nil -- something else moved the player
    else
      swap.update(player)
    end
  end
  for local_name, owner_name in pairs(storage.owner_of) do
    local local_force, owner = game.forces[local_name], game.forces[owner_name]
    if local_force and owner then
      for _, player in pairs(local_force.players) do
        if not storage.swapped[player.index] then player.force = owner end
      end
    end
  end
end

return swap
