-- Visuals of the local roboport.
--
-- The current look is the vanilla roboport shrunk to 2x2 and tinted. Everything
-- visual lives here so a dedicated asset can replace it later without touching
-- the entity definitions: return the same fields from `graphics.roboport()`.

local graphics = {}

graphics.tint = { r = 0.78, g = 0.55, b = 1.0, a = 1.0 }
-- Colour of local logistic areas (placement preview and in-cursor overlay).
graphics.area_tint = { r = 0.6, g = 0.3, b = 1.0, a = 1.0 }
graphics.icon = "__base__/graphics/icons/roboport.png"

local SCALE = 0.5

local function scale_shift(shift, factor)
  if not shift then return nil end
  local x = shift[1] or shift.x or 0
  local y = shift[2] or shift.y or 0
  return { x * factor, y * factor }
end

--- Recursively scales (and optionally tints) a sprite/animation definition.
--- Shadows and glow layers keep their colour.
local function transform(sprite, factor, tint)
  if type(sprite) ~= "table" then return sprite end
  if sprite.layers then
    for _, layer in pairs(sprite.layers) do transform(layer, factor, tint) end
    return sprite
  end
  if sprite.sheets then
    for _, sheet in pairs(sprite.sheets) do transform(sheet, factor, tint) end
    return sprite
  end
  if sprite.filename or sprite.filenames or sprite.stripes then
    sprite.scale = (sprite.scale or 1) * factor
    sprite.shift = scale_shift(sprite.shift, factor)
    if tint and not sprite.draw_as_shadow and not sprite.draw_as_glow and not sprite.draw_as_light then
      sprite.tint = tint
    end
    return sprite
  end
  -- Arrays of sprites (e.g. variations).
  for _, value in pairs(sprite) do
    if type(value) == "table" then transform(value, factor, tint) end
  end
  return sprite
end

graphics.transform = transform

function graphics.icons()
  return { { icon = graphics.icon, icon_size = 64, tint = graphics.tint } }
end

--- Builds the graphic fields of the local roboport from the vanilla one.
--- @param vanilla data.RoboportPrototype
--- @return table fields to merge into the entity prototype
function graphics.roboport(vanilla)
  local copy = table.deepcopy
  local fields = {
    base = transform(copy(vanilla.base), SCALE, graphics.tint),
    base_patch = transform(copy(vanilla.base_patch), SCALE, graphics.tint),
    base_animation = transform(copy(vanilla.base_animation), SCALE, graphics.tint),
    door_animation_up = transform(copy(vanilla.door_animation_up), SCALE, graphics.tint),
    door_animation_down = transform(copy(vanilla.door_animation_down), SCALE, graphics.tint),
    recharging_animation = transform(copy(vanilla.recharging_animation), 0.75),
    frozen_patch = vanilla.frozen_patch and transform(copy(vanilla.frozen_patch), SCALE, graphics.tint) or nil,
    water_reflection = copy(vanilla.water_reflection),
    recharging_light = { intensity = 0.2, size = 2, color = { 0.75, 0.5, 1 } },
    -- Accumulator is a 2x2 entity: its connector sprites line up with our footprint.
    circuit_connector = circuit_connector_definitions["accumulator"],
  }
  if fields.water_reflection then
    transform(fields.water_reflection.pictures, SCALE)
  end
  return fields
end

--- Smaller, tinted copy of the vanilla roboport remnants.
--- @return data.CorpsePrototype?
function graphics.remnants()
  local vanilla = data.raw["corpse"]["roboport-remnants"]
  if not vanilla then return nil end
  local corpse = table.deepcopy(vanilla)
  corpse.name = "ldn-roboport-remnants"
  corpse.icons = graphics.icons()
  corpse.icon = nil
  corpse.tile_width = 2
  corpse.tile_height = 2
  corpse.selection_box = { { -1, -1 }, { 1, 1 } }
  transform(corpse.animation, SCALE, graphics.tint)
  return corpse
end

return graphics
