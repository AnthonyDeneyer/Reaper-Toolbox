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
local script_dir = debug.getinfo(1, 'S').source:match('^@?(.*[\\/])')
local UI = dofile(script_dir .. '../Lib/DM_UI.lua')
local ImGui = UI.imgui('0.10')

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
-- Look: Lib/DM_UI
---------------------------------------------------------------------------
local ctx = ImGui.CreateContext(TITLE)
local function section(title, width) UI.section(ctx, title, width) end
local function help(text) UI.help(ctx, text) end
local function panel(id, width, fn) UI.panel(ctx, id, width, 0, fn) end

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
  local go = UI.primary_button(ctx, label .. '##go', WIDTH, 28)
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

  ImGui.SetNextWindowSize(ctx, WIDTH + 20, 0, ImGui.Cond_Always)
  local visible, open = ImGui.Begin(ctx, TITLE, true,
    ImGui.WindowFlags_NoCollapse | ImGui.WindowFlags_NoResize | ImGui.WindowFlags_AlwaysAutoResize
    | ImGui.WindowFlags_NoScrollbar | ImGui.WindowFlags_NoDocking)
  local escape = false
  if visible then
    escape = draw()
    ImGui.End(ctx)
  end

  if open and not escape then r.defer(loop) end
end

r.defer(loop)
