-- Each player force gets one allied "local" force. Roboports and chests on
-- that force form logistic networks the engine keeps separate from the owner's
-- networks even where their areas overlap, while robot AI stays native.
local forces = {}

local LOCAL_PREFIX = "ldn-local-"

function forces.init_storage()
  storage.local_of = storage.local_of or {} -- owner force name -> local force name
  storage.owner_of = storage.owner_of or {} -- local force name -> owner force name
end

--- @param force LuaForce
function forces.is_local(force)
  return storage.owner_of[force.name] ~= nil
end

local function befriend(a, b)
  a.set_friend(b, true)
  b.set_friend(a, true)
  a.set_cease_fire(b, true)
  b.set_cease_fire(a, true)
end

local syncing = false

--- Allied with its owner; towards everyone else, mirrors the owner's
--- relations (hostile to its enemies, friendly to its friends). Our own
--- set_friend / set_cease_fire calls raise diplomacy events, hence the guard.
local function apply_relations(owner, local_force)
  if syncing then return end
  syncing = true
  befriend(owner, local_force)
  for _, other in pairs(game.forces) do
    if other ~= owner and other ~= local_force then
      local_force.set_cease_fire(other, owner.get_cease_fire(other))
      other.set_cease_fire(local_force, other.get_cease_fire(owner))
      local_force.set_friend(other, owner.get_friend(other))
      other.set_friend(local_force, other.get_friend(owner))
    end
  end
  syncing = false
end

--- Copies research (technologies, levels, recipes, bonuses such as robot
--- speed, battery and cargo) from the owner to its local force. copy_from
--- raises no research events, so other mods do not react, and also resets
--- relations, which are applied again right after.
--- @param owner LuaForce
function forces.sync_research(owner)
  local name = storage.local_of[owner.name]
  local local_force = name and game.forces[name]
  if not local_force then return end
  local_force.copy_from(owner)
  apply_relations(owner, local_force)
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
  forces.sync_research(force)
  return local_force
end

--- Owner (global) force of `force`; non-local forces are their own owner.
--- @param force LuaForce
--- @return LuaForce
function forces.owner_of(force)
  local name = storage.owner_of[force.name]
  return name and game.forces[name] or force
end

--- Keeps relations in line when diplomacy changes.
function forces.on_relations_changed()
  for owner_name, local_name in pairs(storage.local_of) do
    local owner, local_force = game.forces[owner_name], game.forces[local_name]
    if owner and local_force then apply_relations(owner, local_force) end
  end
end

return forces
