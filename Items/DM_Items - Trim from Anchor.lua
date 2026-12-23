-- @description Items - Trim from Anchor
-- @author Anthony Deneyer
-- @version 0.2.0
-- @changelog
--   Renamed from "Items - Trim from Snap Offset".
--   The anchor can be the snap offset, the item's start or its end.
-- @about
--   Trims the selected items around an anchor -- their snap offset, their
--   start or their end: the length kept BEFORE the anchor and the length
--   kept AFTER it are set independently. The anchor stays where it is on the
--   timeline; the item's start, end and take offsets follow, and the snap
--   point keeps its place on the timeline (held inside the item).
--
--   Drag a value (Shift = faster, Alt = finer, Ctrl+click = type it).
--   With "Live" on, the items follow the drag and one undo point is made on
--   release; otherwise "Apply" does it.
--
--   Look and feel: the DM-XYZ-Pad's theme (Lib/DM_UI.lua).

local TITLE   = 'Trim from Anchor'
local VERSION = '0.2.0'
local EXT     = 'DM_TrimFromAnchor'

-- The points an item can be trimmed from: key, button label, preview caption.
local ANCHORS = {
  { key = 'snap',  label = 'Snap Offset', caption = 'SNAP OFFSET' },
  { key = 'start', label = 'Start',       caption = 'ITEM START' },
  { key = 'end',   label = 'End',         caption = 'ITEM END' },
}
local function anchor_info(key)
  for _, a in ipairs(ANCHORS) do if a.key == key then return a end end
  return ANCHORS[1]
end

local IMGUI_API = '0.10'

-- ---------------------------------------------------------------------------
-- ReaImGui
-- ---------------------------------------------------------------------------

if not reaper.ImGui_GetBuiltinPath then
  reaper.MB('This script needs ReaImGui ' .. IMGUI_API .. ' or newer.\n\n'
    .. 'Install it from ReaPack (Extensions > ReaPack > Browse packages > "ReaImGui").',
    TITLE, 0)
  return
end
local script_dir = debug.getinfo(1, 'S').source:match('^@?(.*[\\/])')
local UI = dofile(script_dir .. '../Lib/DM_UI.lua')
local ok_imgui, ImGui = pcall(UI.imgui, IMGUI_API)
if not ok_imgui then
  reaper.MB('ReaImGui refused to load (API ' .. IMGUI_API .. '):\n\n' .. tostring(ImGui), TITLE, 0)
  return
end

-- The 0.10 shim raises on a name it lacks: optional names go through here.
local function has(name)
  local ok, v = pcall(function() return ImGui[name] end)
  return ok and v ~= nil
end

-- ---------------------------------------------------------------------------
-- Theme -- Lib/DM_UI, with this tool's spacings
-- ---------------------------------------------------------------------------

UI.style({ { 'StyleVar_WindowPadding', 12.0, 12.0 }, { 'StyleVar_ItemSpacing', 8.0, 8.0 } })
local P, with_alpha = UI.P, UI.with_alpha
local RADIUS_LG, RADIUS_SM = UI.RADIUS_LG, UI.RADIUS_SM
local solid_button, primary_button = ImGui.Button, UI.primary_button

local function tooltip(ctx, text)
  if ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_DelayNormal) then
    ImGui.SetTooltip(ctx, text)
  end
end

-- ---------------------------------------------------------------------------
-- Settings (persisted)
-- ---------------------------------------------------------------------------

local function load_num(key, default)
  local v = tonumber(reaper.GetExtState(EXT, key))
  if v == nil then return default end
  return v
end
local function load_bool(key, default)
  local v = reaper.GetExtState(EXT, key)
  if v == '' then return default end
  return v == '1'
end

local S = {
  anchor     = anchor_info(reaper.GetExtState(EXT, 'anchor')).key,
  before_ms  = load_num('before_ms', 50),
  after_ms   = load_num('after_ms', 500),
  use_before = load_bool('use_before', true),
  use_after  = load_bool('use_after', true),
  link       = load_bool('link', false),
  live       = load_bool('live', true),
  clamp      = load_bool('clamp', true),
}

local function save_settings()
  local function b(v) return v and '1' or '0' end
  reaper.SetExtState(EXT, 'anchor',     S.anchor, true)
  reaper.SetExtState(EXT, 'before_ms',  tostring(S.before_ms), true)
  reaper.SetExtState(EXT, 'after_ms',   tostring(S.after_ms), true)
  reaper.SetExtState(EXT, 'use_before', b(S.use_before), true)
  reaper.SetExtState(EXT, 'use_after',  b(S.use_after), true)
  reaper.SetExtState(EXT, 'link',       b(S.link), true)
  reaper.SetExtState(EXT, 'live',       b(S.live), true)
  reaper.SetExtState(EXT, 'clamp',      b(S.clamp), true)
end

-- ---------------------------------------------------------------------------
-- Trim
-- ---------------------------------------------------------------------------

local MAX_MS   = 600000   -- 10 minutes either side
local MIN_LEN  = 0.0001   -- an item never collapses to nothing

local function selected_items()
  local proj = reaper.EnumProjects(-1)
  local list = {}
  for i = 0, reaper.CountSelectedMediaItems(proj) - 1 do
    list[#list + 1] = reaper.GetSelectedMediaItem(proj, i)
  end
  return list
end

-- Where the active take's source lets the item start and end, on the
-- timeline -- or nil for a side with no limit (looped item, MIDI, empty item,
-- a source measured in beats).
local function source_bounds(item, pos)
  if reaper.GetMediaItemInfo_Value(item, 'B_LOOPSRC') ~= 0 then return nil, nil end
  local take = reaper.GetActiveTake(item)
  if not take or reaper.TakeIsMIDI(take) then return nil, nil end
  local src = reaper.GetMediaItemTake_Source(take)
  if not src then return nil, nil end
  local src_len, in_qn = reaper.GetMediaSourceLength(src)
  if in_qn or not src_len or src_len <= 0 then return nil, nil end
  local rate = reaper.GetMediaItemTakeInfo_Value(take, 'D_PLAYRATE')
  if rate <= 0 then return nil, nil end
  local offs = reaper.GetMediaItemTakeInfo_Value(take, 'D_STARTOFFS')
  return pos - offs / rate, pos + (src_len - offs) / rate
end

-- What the item looked like before the current gesture: where it started and
-- ended, where its snap point was on the timeline, and its fades (which a
-- shorter item clamps and a longer one must get back). Every trim of the
-- gesture is computed from these, so the anchor never drifts while dragging,
-- even when it is the item's own start or end.
local originals = {}

local function capture_one(item)
  local pos = reaper.GetMediaItemInfo_Value(item, 'D_POSITION')
  local o = {
    pos     = pos,
    len     = reaper.GetMediaItemInfo_Value(item, 'D_LENGTH'),
    snap_t  = pos + reaper.GetMediaItemInfo_Value(item, 'D_SNAPOFFSET'),
    fadein  = reaper.GetMediaItemInfo_Value(item, 'D_FADEINLEN'),
    fadeout = reaper.GetMediaItemInfo_Value(item, 'D_FADEOUTLEN'),
  }
  originals[item] = o
  return o
end

local function capture_originals(items)
  originals = {}
  for _, item in ipairs(items) do capture_one(item) end
end

-- The anchor's place on the timeline, for the item as it was captured.
local function anchor_time(o)
  if S.anchor == 'start' then return o.pos end
  if S.anchor == 'end'   then return o.pos + o.len end
  return o.snap_t
end

-- The item's lengths either side of the anchor, in seconds.
local function sides_of(item)
  local pos  = reaper.GetMediaItemInfo_Value(item, 'D_POSITION')
  local len  = reaper.GetMediaItemInfo_Value(item, 'D_LENGTH')
  local snap = reaper.GetMediaItemInfo_Value(item, 'D_SNAPOFFSET')
  local t = anchor_time({ pos = pos, len = len, snap_t = pos + snap })
  return t - pos, pos + len - t
end

-- Trims one item. The anchor stays put on the timeline: every value below is
-- computed from the captured item, so applying twice gives the same item.
-- Returns true when the requested length had to be shortened by the source.
local function trim_item(item, before, after)
  local o = originals[item] or capture_one(item)
  local pos    = reaper.GetMediaItemInfo_Value(item, 'D_POSITION')
  local anchor = anchor_time(o)

  local new_start = before and (anchor - before) or o.pos
  local new_end   = after  and (anchor + after)  or (o.pos + o.len)

  local clamped = false
  if S.clamp then
    local lo, hi = source_bounds(item, pos)
    if lo and new_start < lo - 1e-9 then new_start = lo; clamped = true end
    if hi and new_end   > hi + 1e-9 then new_end   = hi; clamped = true end
  end
  -- The anchor must stay inside the item.
  if new_start > anchor then new_start = anchor end
  if new_end   < anchor then new_end   = anchor end
  if new_end - new_start < MIN_LEN then
    if after then new_end = new_start + MIN_LEN else new_start = new_end - MIN_LEN end
  end

  local delta = new_start - pos
  local new_len = new_end - new_start
  -- The snap point keeps its place on the timeline, held inside the item.
  local snap_t = math.max(new_start, math.min(new_end, o.snap_t))

  -- Every take keeps its audio where it was on the timeline.
  for t = 0, reaper.CountTakes(item) - 1 do
    local take = reaper.GetTake(item, t)
    if take then
      local rate = reaper.GetMediaItemTakeInfo_Value(take, 'D_PLAYRATE')
      local offs = reaper.GetMediaItemTakeInfo_Value(take, 'D_STARTOFFS')
      reaper.SetMediaItemTakeInfo_Value(take, 'D_STARTOFFS', offs + delta * rate)
    end
  end

  reaper.SetMediaItemInfo_Value(item, 'D_POSITION', new_start)
  reaper.SetMediaItemInfo_Value(item, 'D_LENGTH', new_len)
  reaper.SetMediaItemInfo_Value(item, 'D_SNAPOFFSET', snap_t - new_start)

  -- Fades: as they were before the gesture, never longer than the item.
  local fin, fout = o.fadein, o.fadeout
  if fin + fout > new_len then
    local k = new_len / (fin + fout)
    fin, fout = fin * k, fout * k
  end
  reaper.SetMediaItemInfo_Value(item, 'D_FADEINLEN', fin)
  reaper.SetMediaItemInfo_Value(item, 'D_FADEOUTLEN', fout)

  return clamped
end

local last_clamped = 0

local function apply(items)
  if #items == 0 then return end
  if not S.use_before and not S.use_after then return end
  local before = S.use_before and S.before_ms / 1000 or nil
  local after  = S.use_after  and S.after_ms  / 1000 or nil
  reaper.PreventUIRefresh(1)
  local n = 0
  for _, item in ipairs(items) do
    if trim_item(item, before, after) then n = n + 1 end
    reaper.UpdateItemInProject(item)
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  last_clamped = n
end

-- One undo point for the whole gesture. Undo returns to the state before it,
-- the last point anyone made.
local function commit()
  reaper.Undo_OnStateChangeEx2(reaper.EnumProjects(-1),
    'Trim items from ' .. anchor_info(S.anchor).label:lower(), 4, -1)
end

-- ---------------------------------------------------------------------------
-- Interface
-- ---------------------------------------------------------------------------

local ctx = ImGui.CreateContext(TITLE)

local function fmt_ms(ms)
  if ms >= 1000 then return string.format('%.3f s', ms / 1000) end
  return string.format('%.0f ms', ms)
end

-- The preview: the item as a bar, the snap point in the accent, the part
-- kept before it and after it, in proportion.
local function draw_preview(w, h)
  local dl = ImGui.GetWindowDrawList(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  ImGui.Dummy(ctx, w, h)

  ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, P.surface, RADIUS_LG)
  ImGui.DrawList_AddRect(dl, x, y, x + w, y + h, P.stroke, RADIUS_LG)

  local pad = 12
  local bx1, bx2 = x + pad, x + w - pad
  local by1, by2 = y + 22, y + h - 14
  local bw = bx2 - bx1

  local b = S.use_before and S.before_ms or nil
  local a = S.use_after  and S.after_ms  or nil
  -- A side left alone is drawn at a fixed share, hatched in faint.
  local bv = b or math.max((a or 0) * 0.5, 1)
  local av = a or math.max((b or 0) * 0.5, 1)
  local total = bv + av
  local f = total > 0 and bv / total or 0.5
  f = math.max(0.08, math.min(0.92, f))
  local sx = bx1 + bw * f

  local fill_on  = with_alpha(P.accent, 0x33)
  local fill_off = P.raised
  ImGui.DrawList_AddRectFilled(dl, bx1, by1, sx, by2, b and fill_on or fill_off, RADIUS_SM,
    ImGui.DrawFlags_RoundCornersLeft)
  ImGui.DrawList_AddRectFilled(dl, sx, by1, bx2, by2, a and fill_on or fill_off, RADIUS_SM,
    ImGui.DrawFlags_RoundCornersRight)
  ImGui.DrawList_AddRect(dl, bx1, by1, bx2, by2, P.stroke_strong, RADIUS_SM)

  -- The snap point: a line and a small flag on top.
  ImGui.DrawList_AddLine(dl, sx, by1 - 6, sx, by2 + 4, P.accent, 2)
  ImGui.DrawList_AddTriangleFilled(dl, sx - 5, by1 - 10, sx + 5, by1 - 10, sx, by1 - 4, P.accent)

  -- Labels.
  local function label_in(x1, x2, text, col)
    local tw, th = ImGui.CalcTextSize(ctx, text)
    if tw + 6 > x2 - x1 then return end
    ImGui.DrawList_AddText(dl, (x1 + x2 - tw) / 2, (by1 + by2 - th) / 2, col, text)
  end
  label_in(bx1, sx, b and fmt_ms(b) or 'unchanged', b and P.text or P.faint)
  label_in(sx, bx2, a and fmt_ms(a) or 'unchanged', a and P.text or P.faint)

  local cap = anchor_info(S.anchor).caption
  local cw = ImGui.CalcTextSize(ctx, cap)
  local cx = math.max(x + 6, math.min(sx - cw / 2, x + w - cw - 6))
  ImGui.DrawList_AddText(dl, cx, y + 4, P.muted, cap)
end

-- One side's row: its checkbox, its drag. Returns (changed, activated,
-- deactivated after edit).
local function side_row(label, key_use, key_ms, field_w)
  local changed, activated, released = false, false, false
  local rv, v = ImGui.Checkbox(ctx, '##use_' .. key_ms, S[key_use])
  if rv then S[key_use] = v; changed = true; activated = true; released = true end
  tooltip(ctx, 'Trim this side. Unticked, it is left as it is.')
  ImGui.SameLine(ctx)
  ImGui.AlignTextToFramePadding(ctx)
  if S[key_use] then ImGui.Text(ctx, label)
  else ImGui.TextDisabled(ctx, label) end
  ImGui.SameLine(ctx, 90)

  if not S[key_use] then ImGui.BeginDisabled(ctx) end
  ImGui.SetNextItemWidth(ctx, field_w)
  local fmt = S[key_ms] >= 1000 and '%.0f ms' or '%.1f ms'
  local drv, nv = ImGui.DragDouble(ctx, '##' .. key_ms, S[key_ms], 1.0, 0, MAX_MS, fmt,
    ImGui.SliderFlags_AlwaysClamp)
  if ImGui.IsItemActivated(ctx) then activated = true end
  if drv then
    local d = nv - S[key_ms]
    S[key_ms] = nv
    if S.link then
      local other = key_ms == 'before_ms' and 'after_ms' or 'before_ms'
      S[other] = math.max(0, math.min(MAX_MS, S[other] + d))
    end
    changed = true
  end
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then released = true end
  if not S[key_use] then ImGui.EndDisabled(ctx) end
  tooltip(ctx, 'Drag: 1 ms per pixel. Shift: faster. Alt: finer. Ctrl+click: type a value.')
  return changed, activated, released
end

local function frame()
  local items = selected_items()
  local n = #items

  -- Header.
  if n == 0 then ImGui.TextDisabled(ctx, 'No item selected')
  else ImGui.Text(ctx, n == 1 and '1 item selected' or (n .. ' items selected')) end

  local avail_w = ImGui.GetContentRegionAvail(ctx)

  -- The anchor: a segmented choice. Changing it trims nothing by itself.
  local seg_w = (avail_w - 8 * (#ANCHORS - 1)) / #ANCHORS
  for i, a in ipairs(ANCHORS) do
    if i > 1 then ImGui.SameLine(ctx) end
    local pick = a.key == S.anchor and primary_button or solid_button
    if pick(ctx, a.label .. '##anchor_' .. a.key, seg_w, 26) and a.key ~= S.anchor then
      S.anchor = a.key
      save_settings()
    end
    tooltip(ctx, 'Trim from the item\'s ' .. a.label:lower()
      .. ': Before and After are measured from it, and it stays in place.')
  end

  draw_preview(avail_w, 74)

  -- The two sides.
  local field_w = avail_w - 78
  local c1, a1, r1 = side_row('Before', 'use_before', 'before_ms', field_w)
  local c2, a2, r2 = side_row('After',  'use_after',  'after_ms',  field_w)

  if a1 or a2 then capture_originals(items) end
  if S.live and n > 0 and (c1 or c2) then apply(items) end
  if S.live and n > 0 and (r1 or r2) then commit() end
  if c1 or c2 then save_settings() end

  -- Options.
  ImGui.Spacing(ctx)
  local rv, v = ImGui.Checkbox(ctx, 'Live', S.live)
  if rv then S.live = v; save_settings() end
  tooltip(ctx, 'The items follow the values while you drag them. One undo point per gesture.')
  ImGui.SameLine(ctx)
  rv, v = ImGui.Checkbox(ctx, 'Link', S.link)
  if rv then S.link = v; save_settings() end
  tooltip(ctx, 'Dragging one side moves the other by the same amount.')
  ImGui.SameLine(ctx)
  rv, v = ImGui.Checkbox(ctx, 'Clamp to source', S.clamp)
  if rv then S.clamp = v; save_settings() end
  tooltip(ctx, 'Never extend an item past the start or the end of its audio.\n'
    .. 'Looped items, MIDI and empty items are never clamped.')

  ImGui.Spacing(ctx)
  ImGui.Separator(ctx)
  ImGui.Spacing(ctx)

  -- Actions.
  local bw = (avail_w - 8) / 2
  if n == 0 then ImGui.BeginDisabled(ctx) end
  if solid_button(ctx, 'Read from item', bw, 28) then
    local before, after = sides_of(items[1])
    S.before_ms = math.floor(before * 1000 * 10 + 0.5) / 10
    S.after_ms  = math.floor(after  * 1000 * 10 + 0.5) / 10
    save_settings()
  end
  tooltip(ctx, 'Takes both lengths, measured from the anchor, from the first selected item.')
  ImGui.SameLine(ctx)
  if primary_button(ctx, 'Apply', bw, 28) then
    capture_originals(items)
    apply(items)
    commit()
  end
  if n == 0 then ImGui.EndDisabled(ctx) end

  -- Footer: what the source refused, and the version.
  if last_clamped > 0 and n > 0 then
    ImGui.TextColored(ctx, 0xE3B341FF,
      last_clamped .. (last_clamped == 1 and ' item' or ' items') .. ' limited by the source length')
  else
    ImGui.TextDisabled(ctx, ' ')
  end
  local vt = 'v' .. VERSION
  local vw = ImGui.CalcTextSize(ctx, vt)
  ImGui.SameLine(ctx, math.max(0, avail_w - vw + 12))
  ImGui.TextColored(ctx, with_alpha(P.muted, 0x80), vt)
end

local function loop()
  ImGui.SetNextWindowSize(ctx, 380, 370, ImGui.Cond_FirstUseEver)
  if has('SetNextWindowSizeConstraints') then
    ImGui.SetNextWindowSizeConstraints(ctx, 320, 340, 900, 600)
  end
  local visible, open = ImGui.Begin(ctx, TITLE, true,
    ImGui.WindowFlags_NoCollapse | ImGui.WindowFlags_NoScrollbar)
  if visible then
    frame()
    -- Escape closes, when nothing is being typed.
    if ImGui.IsWindowFocused(ctx) and not ImGui.IsAnyItemActive(ctx)
       and ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) then
      open = false
    end
    ImGui.End(ctx)
  end

  if open then reaper.defer(loop) end
end

reaper.defer(loop)
