-- @description Items - Render in place selected items (one glue per item, take FX, pre-roll / tail)
-- @author Anthony Deneyer
-- @version 2.0
-- @about
--   Glues every selected item on its own, its take FX chain baked in, with some
--   pre-roll before it and some tail after it. The glued item replaces the
--   original, at its place, on its track. No new take, no new track.
--
--   How, for each item:
--     1. its take FX are set aside, and the item is glued as it plays (trim, fades,
--        volume, pitch, rate) -- so nothing of the source past its edges remains;
--     2. that glued item is stretched by the pre-roll and the tail (silence);
--     3. the take FX go back on it, and it is glued again: the FX are baked, their
--        tail included.
--
--   Needs ReaImGui 0.10 or later (ReaPack: ReaTeam Extensions). The look is
--   DM-XYZ-Pad's, and follows its theme (<resources>/DM-XYZ-Pad/theme.txt) when there is one.

local r = reaper
local TITLE = 'Render in place'
local SECTION = 'DEMUTE_RenderInPlaceSelectedItems'

if not r.ImGui_GetBuiltinPath then
  r.MB('This script needs ReaImGui 0.10 or later.\nInstall it with ReaPack (ReaTeam Extensions).', TITLE, 0)
  return
end
package.path = r.ImGui_GetBuiltinPath() .. '/?.lua;' .. package.path
local ImGui = require 'imgui' '0.10'

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local function ext_num(key, def)
  return tonumber(r.GetExtState(SECTION, key)) or def
end

local settings = {
  preroll = ext_num('preroll', 0),
  tail    = ext_num('tail', 2),
}

local function save_settings()
  r.SetExtState(SECTION, 'preroll', tostring(settings.preroll), true)
  r.SetExtState(SECTION, 'tail', tostring(settings.tail), true)
end

---------------------------------------------------------------------------
-- The glue, one item at a time
---------------------------------------------------------------------------
local GLUE = 40362 -- Item: Glue items, ignoring time selection

local function glue_selected_only(item)
  r.SelectAllMediaItems(0, false)
  r.SetMediaItemSelected(item, true)
  r.Main_OnCommand(GLUE, 0)
  return r.GetSelectedMediaItem(0, 0)
end

-- Moves every take FX of `from` onto `to`, in order.
local function move_take_fx(from, to)
  for i = 0, r.TakeFX_GetCount(from) - 1 do
    r.TakeFX_CopyToTake(from, 0, to, i, true)
  end
end

local function render_item(item, preroll, tail)
  local take = r.GetActiveTake(item)
  if not take or r.TakeIsMIDI(take) then return nil, 'midi' end
  local track = r.GetMediaItem_Track(item)

  -- 1. the take FX set aside on a holder take, the item glued dry
  local holder = r.AddMediaItemToTrack(track)
  local holder_take = r.AddTakeToMediaItem(holder)
  move_take_fx(take, holder_take)

  local dry = glue_selected_only(item)
  if not dry then
    r.DeleteTrackMediaItem(track, holder)
    return nil, 'glue'
  end

  -- 2. stretched by the pre-roll and the tail, into silence
  local pos = r.GetMediaItemInfo_Value(dry, 'D_POSITION')
  local len = r.GetMediaItemInfo_Value(dry, 'D_LENGTH')
  local pre = math.min(preroll, pos)
  local dry_take = r.GetActiveTake(dry)
  r.SetMediaItemInfo_Value(dry, 'B_LOOPSRC', 0)
  r.SetMediaItemInfo_Value(dry, 'D_POSITION', pos - pre)
  r.SetMediaItemInfo_Value(dry, 'D_LENGTH', len + pre + tail)
  r.SetMediaItemTakeInfo_Value(dry_take, 'D_STARTOFFS',
    r.GetMediaItemTakeInfo_Value(dry_take, 'D_STARTOFFS') - pre)

  -- 3. the FX back on it, and glued again
  move_take_fx(holder_take, dry_take)
  r.DeleteTrackMediaItem(track, holder)

  if r.TakeFX_GetCount(dry_take) == 0 and pre == 0 and tail == 0 then return dry end
  return glue_selected_only(dry)
end

local function render_selected(preroll, tail)
  local items = {}
  for i = 0, r.CountSelectedMediaItems(0) - 1 do items[#items + 1] = r.GetSelectedMediaItem(0, i) end
  if #items == 0 then return 0, 0, 0 end

  r.Undo_BeginBlock()
  r.PreventUIRefresh(1)

  local done, skipped, failed, results = 0, 0, 0, {}
  for _, item in ipairs(items) do
    if r.GetMediaItemInfo_Value(item, 'C_LOCK') & 1 == 1 then
      skipped = skipped + 1
    else
      local out, why = render_item(item, preroll, tail)
      if out then
        done = done + 1
        results[#results + 1] = out
      elseif why == 'midi' then
        skipped = skipped + 1
      else
        failed = failed + 1
      end
    end
  end

  r.SelectAllMediaItems(0, false)
  for _, it in ipairs(results) do
    if r.ValidatePtr2(0, it, 'MediaItem*') then r.SetMediaItemSelected(it, true) end
  end

  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  r.Undo_EndBlock(TITLE, -1)
  return done, skipped, failed
end

---------------------------------------------------------------------------
-- Theme -- DM-XYZ-Pad's (lib/ui/theme.lua), its roles read from its theme.txt
---------------------------------------------------------------------------
local roles = {
  bg = 0x121317FF, surface = 0x191B20FF, raised = 0x20232AFF, button = 0x282C34FF,
  field = 0x2E313EFF, stroke = 0x2B2F37FF, stroke_strong = 0x3A3F49FF,
  text = 0xE7E9EEFF, muted = 0x8B919CFF, faint = 0x5D636EFF,
  accent = 0x5B8CFFFF, accent_soft = 0x5B8CFF29,
  hover = 0.05, press = -0.05,
}

do
  local f = io.open(r.GetResourcePath() .. '/DM-XYZ-Pad/theme.txt', 'r')
  if f then
    for line in f:lines() do
      local k, v = line:gsub('^\239\187\191', ''):match('^%s*([%w_]+)%s*=%s*(%S+)')
      if k and roles[k] ~= nil then
        if k == 'hover' or k == 'press' then
          roles[k] = tonumber(v) or roles[k]
        elseif v:match('^%x%x%x%x%x%x%x%x$') then
          roles[k] = tonumber(v, 16)
        end
      end
    end
    f:close()
  end
end

local function shade(c, k)
  local out = c & 0xFF
  if k > 0 then out = math.floor(out + (255 - out) * k + 0.5) end
  for shift = 8, 24, 8 do
    local v = (c >> shift) & 0xFF
    v = k >= 0 and v + (255 - v) * k or v * (1 + k)
    out = out | (math.floor(v + 0.5) << shift)
  end
  return out
end
local function hover_of(c) return shade(c, roles.hover) end
local function active_of(c) return shade(c, roles.press) end

local RADIUS_LG, RADIUS_MD, RADIUS_SM = 10.0, 7.0, 5.0
local FONT_SIZE = 12

local COLOURS = {
  { ImGui.Col_WindowBg,         roles.bg },
  { ImGui.Col_ChildBg,          roles.raised },
  { ImGui.Col_PopupBg,          roles.raised },
  { ImGui.Col_Border,           roles.stroke },
  { ImGui.Col_Separator,        roles.stroke },
  { ImGui.Col_Text,             roles.text },
  { ImGui.Col_TextDisabled,     roles.muted },
  { ImGui.Col_FrameBg,          roles.field },
  { ImGui.Col_FrameBgHovered,   hover_of(roles.field) },
  { ImGui.Col_FrameBgActive,    active_of(roles.field) },
  { ImGui.Col_TitleBg,          roles.bg },
  { ImGui.Col_TitleBgActive,    roles.surface },
  { ImGui.Col_TitleBgCollapsed, roles.bg },
  { ImGui.Col_Button,           roles.button },
  { ImGui.Col_ButtonHovered,    hover_of(roles.button) },
  { ImGui.Col_ButtonActive,     active_of(roles.button) },
  { ImGui.Col_CheckMark,        roles.accent },
  { ImGui.Col_SliderGrab,       roles.accent },
  { ImGui.Col_SliderGrabActive, active_of(roles.accent) },
}

local STYLE_VARS = {
  { ImGui.StyleVar_WindowRounding,  RADIUS_LG },
  { ImGui.StyleVar_ChildRounding,   RADIUS_LG },
  { ImGui.StyleVar_PopupRounding,   RADIUS_LG },
  { ImGui.StyleVar_FrameRounding,   RADIUS_MD },
  { ImGui.StyleVar_GrabRounding,    RADIUS_SM },
  { ImGui.StyleVar_WindowPadding,   10.0, 10.0 },
  { ImGui.StyleVar_FrameBorderSize, 0.0 },
}

local ctx = ImGui.CreateContext(TITLE)
local font = ImGui.CreateFont('Segoe UI', 0)
if font then ImGui.Attach(ctx, font) end

local function push_theme()
  for _, c in ipairs(COLOURS) do ImGui.PushStyleColor(ctx, c[1], c[2]) end
  for _, v in ipairs(STYLE_VARS) do
    if v[3] then ImGui.PushStyleVar(ctx, v[1], v[2], v[3]) else ImGui.PushStyleVar(ctx, v[1], v[2]) end
  end
  if font then ImGui.PushFont(ctx, font, FONT_SIZE) end
end

local function pop_theme()
  if font then ImGui.PopFont(ctx) end
  ImGui.PopStyleVar(ctx, #STYLE_VARS)
  ImGui.PopStyleColor(ctx, #COLOURS)
end

---------------------------------------------------------------------------
-- Widgets -- as DM-XYZ-Pad's ui/widgets.lua draws them
---------------------------------------------------------------------------
local function rule(width)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  ImGui.DrawList_AddLine(ImGui.GetWindowDrawList(ctx), x, y, x + width, y,
                         roles.text & 0xFFFFFF30, 1.0)
  ImGui.Dummy(ctx, width, 4)
end

local function section(title, width)
  ImGui.TextDisabled(ctx, title:upper())
  rule(width)
end

local function help(text)
  if ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_AllowWhenDisabled) then ImGui.SetTooltip(ctx, text) end
end

-- The inspector's surface: a region a step lighter, padded, with a faint edge.
local function panel(id, width, fn)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local flags = ImGui.ChildFlags_AlwaysUseWindowPadding | ImGui.ChildFlags_AutoResizeY
  if ImGui.BeginChild(ctx, id, width, 0, flags) then
    fn(ImGui.GetContentRegionAvail(ctx))
    ImGui.EndChild(ctx)
  end
  local _, h = ImGui.GetItemRectSize(ctx)
  ImGui.DrawList_AddRect(ImGui.GetWindowDrawList(ctx), x, y, x + width, y + h,
                         roles.text & 0xFFFFFF30, RADIUS_LG, 0, 1.0)
end

-- A labelled slider row: the label in the muted text, the slider after it.
local LABEL_W = 70
local function slider_row(label, id, value, lo, hi, fmt, width, tip)
  ImGui.AlignTextToFramePadding(ctx)
  ImGui.TextDisabled(ctx, label)
  if tip then help(tip) end
  ImGui.SameLine(ctx, LABEL_W)
  ImGui.SetNextItemWidth(ctx, width - LABEL_W)
  local changed, v = ImGui.SliderDouble(ctx, id, value, lo, hi, fmt)
  if tip then help(tip) end
  return changed, math.max(0, v)
end

-- The primary button: the accent, white text, its hover and press derived.
local function primary_button(label, w, h)
  ImGui.PushStyleColor(ctx, ImGui.Col_Button, roles.accent)
  ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, hover_of(roles.accent))
  ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, active_of(roles.accent))
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, 0xFFFFFFFF)
  local clicked = ImGui.Button(ctx, label, w, h)
  ImGui.PopStyleColor(ctx, 4)
  return clicked
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local WIDTH = 300
local status = nil   -- last result, shown under the button
local pending = 0    -- frames to wait before running, so "Rendering..." shows

local function count_selection()
  local n = r.CountSelectedMediaItems(0)
  local tracks, seen = 0, {}
  for i = 0, n - 1 do
    local tr = r.GetMediaItem_Track(r.GetSelectedMediaItem(0, i))
    if not seen[tr] then seen[tr] = true; tracks = tracks + 1 end
  end
  return n, tracks
end

local function draw()
  local n, tracks = count_selection()

  section('Selection', WIDTH)
  if n == 0 then
    ImGui.TextDisabled(ctx, 'No item selected')
  else
    ImGui.Text(ctx, string.format('%d item%s on %d track%s', n, n > 1 and 's' or '',
                                  tracks, tracks > 1 and 's' or ''))
  end
  ImGui.Dummy(ctx, 0, 4)

  section('Render', WIDTH)
  panel('##settings', WIDTH, function(inner)
    local ch, v
    ch, v = slider_row('Pre-roll', '##preroll', settings.preroll, 0, 5, '%.2f s', inner,
                       'Silence added before the item, rendered through the take FX.\nCtrl+click to type a value.')
    if ch then settings.preroll = v end
    if ImGui.IsItemDeactivatedAfterEdit(ctx) then save_settings() end

    ch, v = slider_row('Tail', '##tail', settings.tail, 0, 30, '%.2f s', inner,
                       'Time kept after the item, for the reverb or delay tails.\nCtrl+click to type a value.')
    if ch then settings.tail = v end
    if ImGui.IsItemDeactivatedAfterEdit(ctx) then save_settings() end
  end)
  ImGui.Dummy(ctx, 0, 6)

  local label = pending > 0 and 'Rendering...'
                or (n > 1 and string.format('Render %d items in place', n) or 'Render in place')
  ImGui.BeginDisabled(ctx, n == 0 or pending > 0)
  local go = primary_button(label .. '##go', WIDTH, 28)
  ImGui.EndDisabled(ctx)
  help('Each item is glued on its own, its take FX baked in,\nand replaces the original. Enter does it too.')

  local focused = ImGui.IsWindowFocused(ctx, ImGui.FocusedFlags_RootAndChildWindows)
  if focused and n > 0 and pending == 0
     and (ImGui.IsKeyPressed(ctx, ImGui.Key_Enter, false) or ImGui.IsKeyPressed(ctx, ImGui.Key_KeypadEnter, false)) then
    go = true
  end
  if go and n > 0 then pending = 2; status = nil end

  if status then
    ImGui.Dummy(ctx, 0, 2)
    ImGui.TextDisabled(ctx, status)
  end

  return focused and ImGui.IsKeyPressed(ctx, ImGui.Key_Escape, false)
end

local function loop()
  -- the render runs between frames, once "Rendering..." has been drawn
  if pending > 0 then
    pending = pending - 1
    if pending == 0 then
      save_settings()
      local done, skipped, failed = render_selected(settings.preroll, settings.tail)
      local parts = { string.format('%d rendered', done) }
      if skipped > 0 then parts[#parts + 1] = string.format('%d skipped (MIDI or locked)', skipped) end
      if failed > 0 then parts[#parts + 1] = string.format('%d failed', failed) end
      status = table.concat(parts, ', ')
    end
  end

  push_theme()
  ImGui.SetNextWindowSize(ctx, WIDTH + 20, 0, ImGui.Cond_Always)
  local visible, open = ImGui.Begin(ctx, TITLE, true,
    ImGui.WindowFlags_NoCollapse | ImGui.WindowFlags_NoResize | ImGui.WindowFlags_AlwaysAutoResize
    | ImGui.WindowFlags_NoScrollbar | ImGui.WindowFlags_NoDocking)
  local escape = false
  if visible then
    escape = draw()
    ImGui.End(ctx)
  end
  pop_theme()

  if open and not escape then r.defer(loop) end
end

r.defer(loop)
