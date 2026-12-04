-- Each player force gets one allied "local" force. Roboports and chests on
-- that force form logistic networks the engine keeps separate from the owner's
-- networks even where their areas overlap, while robot AI stays native.
local forces = {}

local LOCAL_PREFIX = "ldn-local-"

-- Research bonuses the local robots must share with their owner.
local SYNCED_MODIFIERS = {
  "worker_robots_speed_modifier",
  "worker_robots_battery_modifier",
  "worker_robots_storage_bonus",
}

function forces.init_storage()
  storage.local_of = storage.local_of or {} -- owner force name -> local force name
  storage.owner_of = storage.owner_of or {} -- local force name -> owner force name
end

--- @param force LuaForce
function forces.is_local(force)
  return storage.owner_of[force.name] ~= nil
end

--- @param owner LuaForce
function forces.sync_bonuses(owner)
  local name = storage.local_of[owner.name]
  local local_force = name and game.forces[name]
  if not local_force then return end
  for _, modifier in pairs(SYNCED_MODIFIERS) do
    local_force[modifier] = owner[modifier]
  end
end

--- Mirrors recipe and quality unlocks so a player temporarily moved to the
--- local force (see scripts/swap.lua) keeps their crafting options.
--- @param owner LuaForce
function forces.sync_unlocks(owner)
  local name = storage.local_of[owner.name]
  local local_force = name and game.forces[name]
  if not local_force then return end
  -- Shared map: a player moved to the local force still sees the owner's chart.
  owner.share_chart = true
  local_force.share_chart = true
  local local_recipes = local_force.recipes
  for recipe_name, recipe in pairs(owner.recipes) do
    local_recipes[recipe_name].enabled = recipe.enabled
  end
  for quality in pairs(prototypes.quality) do
    if owner.is_quality_unlocked(quality) and not local_force.is_quality_unlocked(quality) then
      local_force.unlock_quality(quality)
    end
  end
  forces.sync_bonuses(owner)
end

--- Incremental version of sync_unlocks for one technology.
--- @param technology LuaTechnology
function forces.sync_technology(technology)
  local owner = technology.force
  local name = storage.local_of[owner.name]
  local local_force = name and game.forces[name]
  if not local_force then return end
  for _, effect in pairs(technology.prototype.effects) do
    if effect.type == "unlock-recipe" then
      local_force.recipes[effect.recipe].enabled = owner.recipes[effect.recipe].enabled
    elseif effect.type == "unlock-quality" and owner.is_quality_unlocked(effect.quality)
      and not local_force.is_quality_unlocked(effect.quality) then
      local_force.unlock_quality(effect.quality)
    end
  end
  forces.sync_bonuses(owner)
end

local function befriend(a, b)
  a.set_friend(b, true)
  b.set_friend(a, true)
  a.set_cease_fire(b, true)
  b.set_cease_fire(a, true)
end

--- Local force of `force`, created on first use. Passing a local force returns it.
--- @param force LuaForce
--- @return LuaForce
function forces.local_of(force)
  if forces.is_local(force) then return force end
  local name = storage.local_of[force.name]
  local local_force = name and game.forces[name]
  if local_force then return local_force end

  name = LOCAL_PREFIX .. force.name
  local_force = game.forces[name] or game.create_force(name)
  storage.local_of[force.name] = name
  storage.owner_of[name] = force.name
  befriend(force, local_force)
  -- Stay hostile to whoever the owner is hostile to, friendly to its friends.
  for _, other in pairs(game.forces) do
    if other ~= force and other ~= local_force then
      local_force.set_cease_fire(other, force.get_cease_fire(other))
      other.set_cease_fire(local_force, other.get_cease_fire(force))
      if force.get_friend(other) then befriend(local_force, other) end
    end
  end
  forces.sync_unlocks(force)
  return local_force
end

--- Owner (global) force of `force`; non-local forces are their own owner.
--- @param force LuaForce
--- @return LuaForce
function forces.owner_of(force)
  local name = storage.owner_of[force.name]
  return name and game.forces[name] or force
end

local syncing = false

--- Keeps relations in line when diplomacy changes. Our own set_friend /
--- set_cease_fire calls raise the same events, hence the re-entrancy guard.
function forces.on_relations_changed()
  if syncing then return end
  syncing = true
  for owner_name, local_name in pairs(storage.local_of) do
    local owner, local_force = game.forces[owner_name], game.forces[local_name]
    if owner and local_force then
      for _, other in pairs(game.forces) do
        if other ~= owner and other ~= local_force and not forces.is_local(other) then
          local_force.set_cease_fire(other, owner.get_cease_fire(other))
          other.set_cease_fire(local_force, other.get_cease_fire(owner))
          local_force.set_friend(other, owner.get_friend(other))
          other.set_friend(local_force, other.get_friend(owner))
        end
      end
    end
  end
  syncing = false
end

return forces
