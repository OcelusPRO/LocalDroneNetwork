-- Small panels attached to the vanilla chest and roboport windows.
local shared = require("shared")
local chests = require("scripts.chests")
local roboports = require("scripts.roboports")
local transfer = require("scripts.transfer")
local preview = require("scripts.preview")

local gui = {}

local PANEL = "ldn_panel"

local function destroy(player)
  local panel = player.gui.relative[PANEL]
  if panel then panel.destroy() end
end

local function new_panel(player, gui_type, entity)
  destroy(player)
  return player.gui.relative.add({
    type = "frame",
    name = PANEL,
    caption = { "ldn-gui.title" },
    direction = "vertical",
    anchor = {
      gui = gui_type,
      position = defines.relative_gui_position.right,
      name = entity.name,
    },
  })
end

local function build_chest_panel(player, entity)
  local panel = new_panel(player, defines.relative_gui_type.container_gui, entity)
  local inner = panel.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  local current = chests.get_mode(entity)
  for _, mode in pairs(shared.mode_order) do
    inner.add({
      type = "radiobutton",
      caption = { "ldn-gui.mode-" .. mode },
      tooltip = { "ldn-gui.mode-" .. mode .. "-tooltip" },
      state = mode == current,
      tags = { ldn_mode = mode },
    })
  end
  inner.add({ type = "label", caption = { "ldn-gui.hotkey-hint" } })
end

local function build_transfer_panel(player, entity)
  local panel = new_panel(player, defines.relative_gui_type.container_gui, entity)
  local inner = panel.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  inner.add({ type = "label", caption = { "ldn-gui.direction" }, style = "caption_label" })
  local current = transfer.get_direction(entity)
  for _, direction in pairs(shared.direction_order) do
    inner.add({
      type = "radiobutton",
      caption = { "ldn-gui.direction-" .. direction },
      tooltip = { "ldn-gui.direction-" .. direction .. "-tooltip" },
      state = direction == current,
      tags = { ldn_direction = direction },
    })
  end
  inner.add({ type = "label", caption = { "ldn-gui.hotkey-hint" } })
end

local function build_roboport_panel(player, entity)
  local panel = new_panel(player, defines.relative_gui_type.roboport_gui, entity)
  local inner = panel.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
  inner.add({ type = "label", caption = { "ldn-gui.range" }, style = "caption_label" })
  local items, selected = {}, 1
  local current = roboports.get_range(entity)
  for i, range in pairs(shared.ranges) do
    items[i] = { "ldn-gui.range-item", range }
    if range == current then selected = i end
  end
  inner.add({ type = "drop-down", items = items, selected_index = selected, tags = { ldn_range = true } })
end

--- @param event EventData.on_gui_opened
function gui.on_opened(event)
  local player = game.get_player(event.player_index)
  local entity = event.entity
  if not (player and entity and entity.valid) then return end
  if chests.is_eligible(entity) then
    build_chest_panel(player, entity)
  elseif transfer.is_transfer(entity) then
    build_transfer_panel(player, entity)
  elseif roboports.is_local_roboport(entity) then
    build_roboport_panel(player, entity)
  end
end

--- @param event EventData.on_gui_closed
function gui.on_closed(event)
  local player = game.get_player(event.player_index)
  if player then destroy(player) end
end

--- @param player LuaPlayer
--- @return LuaEntity?
local function opened_entity(player)
  local opened = player.opened
  if opened and player.opened_gui_type == defines.gui_type.entity and opened.valid then
    return opened --[[@as LuaEntity]]
  end
end

--- @param event EventData.on_gui_checked_state_changed
function gui.on_checked(event)
  local element = event.element
  if not element.valid then return end
  local mode, direction = element.tags.ldn_mode, element.tags.ldn_direction
  if not (mode or direction) then return end
  local player = game.get_player(event.player_index)
  local entity = player and opened_entity(player)
  if not entity then return end
  -- Re-render after the change: the radio group is exclusive and the change may have failed.
  if mode and chests.is_eligible(entity) then
    chests.set_mode(entity, mode)
    build_chest_panel(player, entity)
  elseif direction and transfer.is_transfer(entity) then
    transfer.set_direction(entity, direction)
    build_transfer_panel(player, entity)
  end
  preview.refresh_all()
end

--- @param event EventData.on_gui_selection_state_changed
function gui.on_selection(event)
  local element = event.element
  if not (element.valid and element.tags.ldn_range) then return end
  local player = game.get_player(event.player_index)
  local entity = player and opened_entity(player)
  if not (entity and roboports.is_local_roboport(entity)) then return end
  local replacement = roboports.set_range(entity, shared.ranges[element.selected_index])
  if replacement then
    player.opened = replacement
    preview.refresh_all()
  end
end

return gui
