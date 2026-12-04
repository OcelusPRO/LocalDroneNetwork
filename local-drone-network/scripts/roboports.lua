-- Local roboports: always on the local force, range picked among prototypes.
local shared = require("shared")
local forces = require("scripts.forces")

local roboports = {}

local name_to_range = {}
for _, range in pairs(shared.ranges) do
  name_to_range[shared.roboport_name(range)] = range
end

--- @param entity LuaEntity?
function roboports.is_local_roboport(entity)
  return entity ~= nil and entity.valid and name_to_range[entity.name] ~= nil
end

--- @param entity LuaEntity
--- @return integer
function roboports.get_range(entity)
  return name_to_range[entity.name]
end

--- Moves a freshly built local roboport to the local force.
--- @param entity LuaEntity
function roboports.on_built(entity)
  if not forces.is_local(entity.force) then
    entity.force = forces.local_of(entity.force)
  end
end

--- Replaces the placement entity by a local roboport of the default range.
--- @param placer LuaEntity
--- @return LuaEntity?
function roboports.from_placer(placer)
  local surface, position, quality = placer.surface, placer.position, placer.quality
  local force = forces.local_of(placer.force)
  placer.destroy({ raise_destroy = false })
  return surface.create_entity({
    name = shared.roboport_name(shared.default_range),
    position = position,
    force = force,
    quality = quality,
    create_build_effect_smoke = false,
    raise_built = true,
  })
end

--- Swaps the roboport for the prototype matching `range`, keeping robots,
--- inventory, energy and circuit connections.
--- @param entity LuaEntity
--- @param range integer
--- @return LuaEntity? replacement (nil if unchanged)
function roboports.set_range(entity, range)
  if roboports.get_range(entity) == range or not name_to_range[shared.roboport_name(range)] then
    return nil
  end
  local energy = entity.energy
  local replacement = entity.surface.create_entity({
    name = shared.roboport_name(range),
    position = entity.position,
    force = entity.force,
    quality = entity.quality,
    fast_replace = true,
    spill = false,
    create_build_effect_smoke = false,
  })
  if not replacement then return nil end
  replacement.energy = energy
  return replacement
end

local construction_robot = {}
--- @param name string item name
local function is_construction_robot(name)
  local cached = construction_robot[name]
  if cached == nil then
    local result = prototypes.item[name].place_result
    cached = result ~= nil and result.type == "construction-robot"
    construction_robot[name] = cached
  end
  return cached
end

--- Local roboports are logistic only: hand construction robots back.
--- @param entity LuaEntity
--- @param player LuaPlayer?
function roboports.eject_construction_robots(entity, player)
  local inventory = entity.get_inventory(defines.inventory.roboport_robot)
  if not inventory or inventory.is_empty() then return end
  for i = 1, #inventory do
    local stack = inventory[i]
    if stack.valid_for_read and is_construction_robot(stack.name) then
      local inserted = player and player.valid and player.insert(stack) or 0
      if inserted < stack.count then
        stack.count = stack.count - inserted
        entity.surface.spill_item_stack({
          position = entity.position, stack = stack, enable_looted = true,
          force = forces.owner_of(entity.force), allow_belts = false,
        })
      end
      stack.clear()
      if player and player.valid then
        player.create_local_flying_text({ text = { "ldn-message.logistic-only" }, create_at_cursor = true })
      end
    end
  end
end

return roboports
