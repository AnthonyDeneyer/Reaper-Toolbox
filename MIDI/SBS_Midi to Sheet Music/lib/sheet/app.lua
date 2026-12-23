-- sheet/app.lua -- the window: a toolbar, the track list (show / hide each
-- track, its clef), and the score canvas, which zooms and scrolls on the
-- user's own REAPER view bindings (sheet/viewkeys).

local notation = require('sheet.notation')
local engrave = require('sheet.engrave')
local source = require('sheet.source')
local smufl = require('sheet.smufl')
local theme = require('sheet.theme')
local viewkeys = require('sheet.viewkeys')

local M = {}

local T = notation.TPQ
local P, SC = theme.P, theme.SCORE

local TITLE = 'MIDI to Sheet Music'
local EXT = 'SBS_MidiSheet'
local RULER_H = 24
local PANEL_W = 220
local LABEL_H = 18
local BASE_SP = 8      -- one staff space at vertical zoom 1, px
local REBUILD_DELAY = 0.25
local ZOOMV_MIN, ZOOMV_MAX = 0.25, 5   -- staff size: 2 px to 40 px per staff space

local S = {}

-- ---------------------------------------------------------------------------
-- Settings kept across sessions (ExtState) and in the project (ProjExtState).

local function get_ext(key, default)
  local v = reaper.GetExtState(EXT, key)
  if v == nil or v == '' then return default end
  return v
end

local function save_settings()
  reaper.SetExtState(EXT, 'grid', S.grid_id, true)
  reaper.SetExtState(EXT, 'follow', S.follow and '1' or '0', true)
  reaper.SetExtState(EXT, 'panel', S.panel_open and '1' or '0', true)
  reaper.SetExtState(EXT, 'solomute', S.follow_sm and '1' or '0', true)
  reaper.SetExtState(EXT, 'compact', S.compact and '1' or '0', true)
  reaper.SetExtState(EXT, 'ppq', string.format('%.3f', S.view.ppq), true)
  reaper.SetExtState(EXT, 'zoomv', string.format('%.3f', S.view.zoomv), true)
end

local function save_choices()
  if S.proj then source.save_choices(S.proj, S.hidden, S.clefs, S.key_mode, S.splits) end
end

-- ---------------------------------------------------------------------------
-- The model: read from the project when it changes, built into staves when
-- the reading or a choice changes.

-- One staff of up to two voices: { staff, staff2 (nil when one voice), poly
-- (measure -> voice 2 plays there), clef }.
local function make_staff(notes, clef, opts)
  local v1, v2 = notes, {}
  if not opts.perc then v1, v2 = notation.separate_voices(notes, opts.grid.ticks) end
  local st = { staff = notation.build_staff(v1, S.measures, opts), clef = clef }
  if #v2 > 0 then
    st.staff2 = notation.build_staff(v2, S.measures, opts)
    st.poly = {}
    for mi, m in ipairs(st.staff2.measures) do
      for _, it in ipairs(m.items) do
        if it.kind == 'chord' then st.poly[mi] = true; break end
      end
    end
  end
  return st
end

local function build()
  S.built = {}
  if not S.tracks then return end
  local fifths = 0
  if S.key_mode == 'auto' then
    local all = {}
    for _, t in ipairs(S.tracks) do for _, n in ipairs(t.notes) do all[#all + 1] = n end end
    fifths = notation.detect_key(all)
  else
    fifths = S.key_mode
  end
  S.fifths = fifths
  local grid = notation.grid_by_id(S.grid_id)
  for _, t in ipairs(S.tracks) do
    local mode = S.clefs[t.guid] or 'auto'
    local clef = mode == 'auto' and notation.auto_clef(t.notes, t.name) or mode
    local b = { track = t, clef = clef, mode = mode, staves = {} }
    if clef == 'grand' then
      local hi, lo = notation.split_grand(t.notes, S.measures, S.splits[t.guid] or 'auto')
      b.staves[1] = make_staff(hi, 'treble', { grid = grid, fifths = fifths, bottom_step = notation.BOTTOM_STEP.treble })
      b.staves[2] = make_staff(lo, 'bass', { grid = grid, fifths = fifths, bottom_step = notation.BOTTOM_STEP.bass })
    else
      local perc = clef == 'perc'
      local opts = { grid = grid, fifths = perc and 0 or fifths, perc = perc,
                     bottom_step = perc and notation.perc_bottom_step(t.notes) or notation.BOTTOM_STEP[clef] }
      b.staves[1] = make_staff(t.notes, clef, opts)
    end
    for _, s in ipairs(b.staves) do
      s.lo, s.hi = engrave.range(s.staff, s.clef)
      if s.staff2 then
        local lo2, hi2 = engrave.range(s.staff2, s.clef)
        s.lo, s.hi = math.min(s.lo, lo2), math.max(s.hi, hi2)
      end
    end
    S.built[#S.built + 1] = b
  end
  -- Ticks of each measure, for finding the visible ones.
  S.mt = {}
  for i, m in ipairs(S.measures) do S.mt[i] = { t0 = math.floor(m.qn * T + 0.5), t1 = math.floor(m.qe * T + 0.5) } end
end

local function read_project()
  local tracks, last = source.collect_tracks(S.proj)
  S.tracks = tracks
  S.end_qn = math.max(last, 0)
  S.measures = source.collect_measures(S.proj, S.end_qn, 4)
  -- The score ends with the measure holding the last note.
  local keep = #S.measures
  for i, m in ipairs(S.measures) do
    if m.qe >= S.end_qn - 1e-6 then keep = i; break end
  end
  for i = #S.measures, math.max(keep, 4) + 1, -1 do S.measures[i] = nil end
  build()
end

local function check_project(now)
  local proj = reaper.EnumProjects(-1)
  if proj ~= S.proj then
    S.proj = proj
    S.hidden, S.clefs, S.key_mode, S.splits = source.load_choices(proj)
    S.change = reaper.GetProjectStateChangeCount(proj)
    read_project()
    -- Open on the edit cursor.
    S.view.qn0 = reaper.TimeMap2_timeToQN(proj, reaper.GetCursorPositionEx(proj)) - 1
    return
  end
  local cc = reaper.GetProjectStateChangeCount(proj)
  if cc ~= S.change then
    S.change = cc
    S.pending = now
  end
  if S.pending and now - S.pending >= REBUILD_DELAY then
    S.pending = nil
    read_project()
  end
end

-- ---------------------------------------------------------------------------
-- Solo / mute: when followed, a track REAPER does not let through is not
-- shown -- muted (itself or a parent folder), or not soloed while some track
-- is (a soloed parent folder lets its children through). Read every frame: a
-- mute or a solo is seen at once. S.sm_out[guid] = why it is left out.

local function update_solo_mute()
  S.sm_out = {}
  S.any_solo = false
  if not S.follow_sm or not S.tracks then return end
  local proj = S.proj
  local any_solo = false
  for i = 0, reaper.CountTracks(proj) - 1 do
    if reaper.GetMediaTrackInfo_Value(reaper.GetTrack(proj, i), 'I_SOLO') > 0 then any_solo = true; break end
  end
  S.any_solo = any_solo
  for _, t in ipairs(S.tracks) do
    if reaper.ValidatePtr2(proj, t.track, 'MediaTrack*') then
      local muted, soloed = false, false
      local p = t.track
      while p do
        if reaper.GetMediaTrackInfo_Value(p, 'B_MUTE') == 1 then muted = true end
        if reaper.GetMediaTrackInfo_Value(p, 'I_SOLO') > 0 then soloed = true end
        p = reaper.GetParentTrack(p)
      end
      if muted then S.sm_out[t.guid] = 'muted'
      elseif any_solo and not soloed then S.sm_out[t.guid] = 'not soloed' end
    end
  end
end

-- Shown on the score. With Solo/Mute on and some track soloed, the solo
-- decides alone (a soloed track shows even when unchecked in the list: it is
-- isolated); otherwise a track shows when checked and not muted.
local function is_shown(guid)
  if S.follow_sm and S.any_solo then return not S.sm_out[guid] end
  return not S.hidden[guid] and not S.sm_out[guid]
end

-- ---------------------------------------------------------------------------
-- View.

local function sp() return BASE_SP * S.view.zoomv end

local function make_draw_ctx(dl, notes_x0)
  local s = sp()
  local gsize, gasc = smufl.scale(S.metrics, s)
  local v = S.view
  return {
    ImGui = S.ImGui, dl = dl, font = S.music_font, gsize = gsize, gasc = gasc, sp = s, pad = 1.2 * s,
    x = function(tick) return notes_x0 + (tick / T - v.qn0) * v.ppq end,
  }
end

-- The vertical layout of the visible tracks, in px from the canvas' top
-- (before scrolling): { b, y, h, tops = { staff tops } }.
local function layout(s)
  local out, y = {}, 0
  for _, b in ipairs(S.built) do
    if is_shown(b.track.guid) then
      local entry = { b = b, y = y, tops = {} }
      local cy = y + LABEL_H
      for i, st in ipairs(b.staves) do
        local above = math.min(9, math.max(2.5, (st.hi - 8) / 2 + 1.5))
        local below = math.min(9, math.max(2.5, (-st.lo) / 2 + 1.5))
        if i == 1 then cy = cy + above * s
        else cy = cy + math.max(above, 3) * s end
        entry.tops[i] = cy
        cy = cy + 4 * s + below * s
      end
      entry.h = cy - y + 0.5 * s
      out[#out + 1] = entry
      y = y + entry.h
    end
  end
  return out, y
end

-- The measure under a tick (binary search), clamped to the score.
local function measure_at(tick)
  local mt = S.mt
  if not mt or #mt == 0 then return 1 end
  local lo, hi = 1, #mt
  while lo < hi do
    local mid = (lo + hi + 1) // 2
    if mt[mid].t0 <= tick then lo = mid else hi = mid - 1 end
  end
  return lo
end

local function header_w(D)
  local w = 0
  local digits = 1
  for _, m in ipairs(S.measures or {}) do digits = math.max(digits, #tostring(m.num), #tostring(m.den)) end
  local grand = false
  for _, b in ipairs(S.built) do
    if is_shown(b.track.guid) and #b.staves > 1 then grand = true end
  end
  w = engrave.header_width(D, S.fifths or 0, digits) + (grand and 1.4 * D.sp or 0) + 8
  return math.max(w, 70)
end

local function clamp_view(view_w, content_h, view_h)
  local v = S.view
  v.ppq = math.max(2, math.min(4000, v.ppq))
  v.zoomv = math.max(ZOOMV_MIN, math.min(ZOOMV_MAX, v.zoomv))
  local view_qn = view_w / v.ppq
  local end_qn = (S.measures and #S.measures > 0) and S.measures[#S.measures].qe or 16
  v.qn0 = math.max(-0.5, math.min(v.qn0, end_qn - view_qn * 0.25))
  v.sy = math.max(0, math.min(v.sy, math.max(0, content_h - view_h + 20)))
end

-- ---------------------------------------------------------------------------
-- Input: REAPER's view bindings, a middle drag, a click to move the edit
-- cursor, Space to play / stop.

local VK_TO_KEY = nil
local function vk_to_imgui(ImGui, vk)
  if not VK_TO_KEY then
    VK_TO_KEY = {}
    local function put(code, name)
      local ok, v = pcall(function() return ImGui[name] end)
      if ok and v then VK_TO_KEY[code] = v end
    end
    for c = 0x41, 0x5A do put(c, 'Key_' .. string.char(c)) end
    for c = 0x30, 0x39 do put(c, 'Key_' .. string.char(c)) end
    for i = 0, 9 do put(0x60 + i, 'Key_Keypad' .. i) end
    for i = 1, 12 do put(0x6F + i, 'Key_F' .. i) end
    put(0x6B, 'Key_KeypadAdd'); put(0x6D, 'Key_KeypadSubtract'); put(0x6A, 'Key_KeypadMultiply')
    put(0x6F, 'Key_KeypadDivide'); put(0x6E, 'Key_KeypadDecimal')
    put(0xBB, 'Key_Equal'); put(0xBD, 'Key_Minus'); put(0xBC, 'Key_Comma'); put(0xBE, 'Key_Period')
    put(0xBA, 'Key_Semicolon'); put(0xBF, 'Key_Slash'); put(0xDB, 'Key_LeftBracket'); put(0xDD, 'Key_RightBracket')
    put(0xDC, 'Key_Backslash'); put(0xDE, 'Key_Apostrophe'); put(0xC0, 'Key_GraveAccent')
    put(0x25, 'Key_LeftArrow'); put(0x26, 'Key_UpArrow'); put(0x27, 'Key_RightArrow'); put(0x28, 'Key_DownArrow')
    put(0x21, 'Key_PageUp'); put(0x22, 'Key_PageDown'); put(0x24, 'Key_Home'); put(0x23, 'Key_End')
    put(0x2D, 'Key_Insert'); put(0x2E, 'Key_Delete'); put(0x20, 'Key_Space'); put(0x0D, 'Key_Enter')
    put(0x09, 'Key_Tab'); put(0x08, 'Key_Backspace'); put(0x1B, 'Key_Escape')
  end
  return VK_TO_KEY[vk]
end

local function current_mods(ImGui, ctx)
  local m = 0
  if ImGui.IsKeyDown(ctx, ImGui.Mod_Ctrl) then m = m | viewkeys.MOD_CTRL end
  if ImGui.IsKeyDown(ctx, ImGui.Mod_Alt) then m = m | viewkeys.MOD_ALT end
  if ImGui.IsKeyDown(ctx, ImGui.Mod_Shift) then m = m | viewkeys.MOD_SHIFT end
  return m
end

-- The rows whose key was pressed this frame.
local function key_rows(ImGui, ctx, map, mods)
  local rows = {}
  for _, k in ipairs(map.keys) do
    if not k.key.is_char then
      local ik = vk_to_imgui(ImGui, k.key.code)
      if ik and k.key.mods == mods and ImGui.IsKeyPressed(ctx, ik, true) then rows[#rows + 1] = k.row end
    end
  end
  -- Keys bound as characters ("+"): Shift is part of the character.
  local i = 0
  while true do
    local ok, ch = ImGui.GetInputQueueCharacter(ctx, i)
    if not ok then break end
    for _, k in ipairs(map.keys) do
      if k.key.is_char and k.key.code == ch
         and (k.key.mods & (viewkeys.MOD_CTRL | viewkeys.MOD_ALT)) == (mods & (viewkeys.MOD_CTRL | viewkeys.MOD_ALT)) then
        rows[#rows + 1] = k.row
      end
    end
    i = i + 1
  end
  return rows
end

local function apply_step(st, cx, cy, view_w, view_h, notes_x0, canvas_y)
  local v = S.view
  if st.zoom_h ~= 0 then
    local ax = cx or (notes_x0 + view_w / 2)
    local q_at = v.qn0 + (ax - notes_x0) / v.ppq
    v.ppq = math.max(2, math.min(4000, v.ppq * (1.25 ^ st.zoom_h)))
    v.qn0 = q_at - (ax - notes_x0) / v.ppq
  end
  if st.scroll_h ~= 0 or st.scroll_h_pages ~= 0 then
    v.qn0 = v.qn0 + (st.scroll_h * 0.1 + st.scroll_h_pages) * (view_w / v.ppq)
  end
  if st.zoom_v ~= 0 then
    local ay = (cy or (canvas_y + view_h / 2)) - canvas_y
    local old = v.zoomv
    v.zoomv = math.max(ZOOMV_MIN, math.min(ZOOMV_MAX, v.zoomv * (1.25 ^ st.zoom_v)))
    local r = v.zoomv / old
    v.sy = (v.sy + ay) * r - ay
  end
  if st.scroll_v ~= 0 or st.scroll_v_pages ~= 0 then
    v.sy = v.sy + (st.scroll_v * 0.1 + st.scroll_v_pages) * view_h
  end
end

-- ---------------------------------------------------------------------------
-- Drawing the canvas.

local function draw_ruler(D, dl, x0, y0, x1, notes_x0, mf, ml)
  local I = S.ImGui
  I.DrawList_AddRectFilled(dl, x0, y0, x1, y0 + RULER_H, SC.ruler_bg)
  I.DrawList_AddLine(dl, x0, y0 + RULER_H - 0.5, x1, y0 + RULER_H - 0.5, P.stroke, 1)
  I.PushClipRect(S.ctx, notes_x0, y0, x1, y0 + RULER_H, true)
  local last_label_x = -math.huge
  for mi = mf, ml do
    local m = S.measures[mi]
    local mt = S.mt[mi]
    if m and mt then
      local x = D.x(mt.t0)
      I.DrawList_AddLine(dl, x, y0 + RULER_H - 8, x, y0 + RULER_H - 1, SC.ruler_txt, 1)
      local prev = S.measures[mi - 1]
      local sig = (not prev or prev.num ~= m.num or prev.den ~= m.den)
      local label = tostring(mi)
      if x - last_label_x > 28 or sig then
        I.DrawList_AddText(dl, x + 3, y0 + 4, SC.ruler_txt, label)
        last_label_x = x
      end
      if sig then
        local tw = I.CalcTextSize(S.ctx, label)
        I.DrawList_AddText(dl, x + 3 + tw + 6, y0 + 4, SC.ruler_sig, m.num .. '/' .. m.den)
      end
    end
  end
  I.PopClipRect(S.ctx)
end

local function draw_canvas(cx0, cy0, cw, ch)
  local I, ctx = S.ImGui, S.ctx
  local dl = I.GetWindowDrawList(ctx)
  local D0 = make_draw_ctx(dl, 0)
  local hw = header_w(D0)
  local notes_x0 = cx0 + hw
  local D = make_draw_ctx(dl, notes_x0)
  local s = D.sp
  local staff_y0 = cy0 + RULER_H
  local view_h = ch - RULER_H
  local view_w = cw - hw

  local lay, content_h = layout(s)
  clamp_view(view_w, content_h, view_h)
  D = make_draw_ctx(dl, notes_x0)

  -- Input over the canvas.
  I.SetCursorScreenPos(ctx, cx0, cy0)
  -- The compact view's expand button is drawn over the canvas afterwards.
  I.SetNextItemAllowOverlap(ctx)
  I.InvisibleButton(ctx, '##canvas', math.max(1, cw), math.max(1, ch),
                    I.ButtonFlags_MouseButtonLeft | I.ButtonFlags_MouseButtonMiddle)
  local hovered = I.IsItemHovered(ctx)
  local mx, my = I.GetMousePos(ctx)
  local map = viewkeys.current(reaper.time_precise())
  S.map = map
  local mods = current_mods(I, ctx)
  local wheel, hwheel = 0, 0
  if hovered then wheel, hwheel = I.GetMouseWheel(ctx) end
  local rows = {}
  if I.IsWindowFocused(ctx, I.FocusedFlags_RootAndChildWindows) and not I.IsAnyItemActive(ctx)
     and not I.IsPopupOpen(ctx, '', I.PopupFlags_AnyPopupId) then
    rows = key_rows(I, ctx, map, mods)
    if I.IsKeyPressed(ctx, I.Key_Space, false) and mods == 0 then
      reaper.Main_OnCommand(40044, 0)  -- Transport: Play/stop
    end
  end
  local st = viewkeys.step(map, mods, wheel, hwheel, rows)
  apply_step(st, hovered and mx >= notes_x0 and mx or nil, hovered and my or nil, view_w, view_h, notes_x0, staff_y0)
  if I.IsItemActive(ctx) and I.IsMouseDragging(ctx, I.MouseButton_Middle, 2) then
    local dx, dy = I.GetMouseDelta(ctx)
    S.view.qn0 = S.view.qn0 - dx / S.view.ppq
    S.view.sy = S.view.sy - dy
  end
  if hovered and I.IsMouseClicked(ctx, I.MouseButton_Left) and mx >= notes_x0 then
    local qn = S.view.qn0 + (mx - notes_x0) / S.view.ppq
    local g = notation.grid_by_id(S.grid_id).ticks / T
    qn = math.max(0, math.floor(qn / g + 0.5) * g)
    local playing = (reaper.GetPlayStateEx(S.proj) & 1) == 1
    reaper.SetEditCurPos2(S.proj, reaper.TimeMap2_QNToTime(S.proj, qn), false, playing)
  end

  -- Follow the play cursor, page by page as REAPER does.
  local play_state = reaper.GetPlayStateEx(S.proj)
  local playing = (play_state & 1) == 1
  local play_qn = reaper.TimeMap2_timeToQN(S.proj, playing and reaper.GetPlayPositionEx(S.proj) or reaper.GetCursorPositionEx(S.proj))
  if playing and S.follow then
    local view_qn = view_w / S.view.ppq
    if play_qn < S.view.qn0 or play_qn > S.view.qn0 + view_qn * 0.92 then
      S.view.qn0 = play_qn - view_qn * 0.04
    end
  end
  clamp_view(view_w, content_h, view_h)
  D = make_draw_ctx(dl, notes_x0)

  -- Background and the visible measures.
  I.DrawList_AddRectFilled(dl, cx0, cy0, cx0 + cw, cy0 + ch, P.bg)
  local mf, ml = 1, 0
  if S.mt and #S.mt > 0 then
    mf = measure_at(math.floor(S.view.qn0 * T))
    ml = measure_at(math.floor((S.view.qn0 + view_w / S.view.ppq) * T))
  end
  draw_ruler(D, dl, cx0, cy0, cx0 + cw, notes_x0, mf, ml)

  I.PushClipRect(ctx, cx0, staff_y0, cx0 + cw, cy0 + ch, true)
  local x_right = cx0 + cw
  local last_mt = S.mt and S.mt[#S.mt]
  local x_end = last_mt and math.min(x_right, D.x(last_mt.t1)) or x_right
  -- The header shows the time signature of the first measure in view.
  local hm = S.measures[mf] or { num = 4, den = 4 }

  for _, e in ipairs(lay) do
    local y_top = staff_y0 + e.y - S.view.sy
    local y_bot = y_top + e.h
    if y_bot >= staff_y0 and y_top <= cy0 + ch then
      local b = e.b
      local tops = {}
      for i, t in ipairs(e.tops) do tops[i] = staff_y0 + t - S.view.sy end
      local first_top, last_bot = tops[1], tops[#tops] + 4 * s

      -- Staff lines and barlines.
      for i, _ in ipairs(b.staves) do engrave.staff_lines(D, notes_x0, x_end, tops[i], SC.staff) end
      if S.mt then
        for mi = mf, ml + 1 do
          local mt = S.mt[mi]
          if mt then
            local x = math.floor(D.x(mt.t0)) + 0.5
            if x >= notes_x0 then
              I.DrawList_AddLine(dl, x, first_top, x, last_bot, SC.barline, math.max(1, 0.16 * s))
            end
          end
        end
        if last_mt then
          local x = D.x(last_mt.t1)
          if x <= x_right + 10 then
            I.DrawList_AddLine(dl, x - 0.9 * s, first_top, x - 0.9 * s, last_bot, SC.barline, math.max(1, 0.16 * s))
            I.DrawList_AddRectFilled(dl, x - 0.5 * s, first_top, x, last_bot, SC.barline)
          end
        end
      end

      -- The notes, clipped to the right of the header.
      I.PushClipRect(ctx, notes_x0, math.max(staff_y0, y_top), x_right, math.min(cy0 + ch, y_bot + 4 * s), true)
      for i, stv in ipairs(b.staves) do
        local m0, m1 = math.max(1, mf - 1), ml + 1
        if stv.staff2 then
          engrave.measures(D, stv.staff, stv.clef, tops[i], m0, m1, SC.ink, 1, stv.poly)
          engrave.measures(D, stv.staff2, stv.clef, tops[i], m0, m1, SC.ink, 2, stv.poly)
        else
          engrave.measures(D, stv.staff, stv.clef, tops[i], m0, m1, SC.ink)
        end
      end
      I.PopClipRect(ctx)

      -- The header over whatever scrolled under it.
      I.DrawList_AddRectFilled(dl, cx0, y_top, notes_x0, y_bot, P.bg)
      local hx = cx0 + 4
      if #b.staves > 1 then
        engrave.brace(D, hx, first_top, last_bot, SC.ink)
        hx = hx + 1.4 * s
      end
      for i, stv in ipairs(b.staves) do
        engrave.staff_lines(D, hx, notes_x0, tops[i], SC.staff)
        engrave.header(D, hx, tops[i], stv.clef, S.fifths or 0, hm.num, hm.den, SC.ink)
      end
      I.DrawList_AddLine(dl, hx, first_top, hx, last_bot, SC.barline, math.max(1, 0.16 * s))
      -- The track's name, its colour before it.
      local ly = y_top + 2
      local col = b.track.color or P.faint
      I.DrawList_AddRectFilled(dl, cx0 + 6, ly + 4, cx0 + 14, ly + 12, col, 2)
      I.DrawList_AddText(dl, cx0 + 20, ly, SC.label, b.track.name ~= '' and b.track.name or ('Track ' .. b.track.index))
    end
  end
  I.PopClipRect(ctx)

  -- The header's edge, the edit cursor and the play cursor.
  I.DrawList_AddLine(dl, notes_x0 - 0.5, cy0, notes_x0 - 0.5, cy0 + ch, P.stroke, 1)
  local function cursor_line(qn, col)
    local x = notes_x0 + (qn - S.view.qn0) * S.view.ppq
    if x >= notes_x0 and x <= x_right then
      I.DrawList_AddLine(dl, x, cy0, x, cy0 + ch, col, 1.5)
      I.DrawList_AddTriangleFilled(dl, x - 5, cy0, x + 5, cy0, x, cy0 + 7, col)
    end
  end
  cursor_line(reaper.TimeMap2_timeToQN(S.proj, reaper.GetCursorPositionEx(S.proj)), SC.editcur)
  if playing or (play_state & 2) == 2 then cursor_line(play_qn, SC.playhead) end

  if #lay == 0 then
    local msg = (#(S.built or {}) == 0) and 'No track with MIDI notes in this project.'
                 or 'Every track is hidden: show some in the track list.'
    local tw = I.CalcTextSize(ctx, msg)
    I.DrawList_AddText(dl, cx0 + (cw - tw) / 2, cy0 + ch / 2 - 8, P.muted, msg)
  end

  -- Compact view: one small button, top left over the ruler, brings the
  -- toolbar and the track list back.
  if S.compact then
    I.SetCursorScreenPos(ctx, cx0 + 3, cy0 + 2)
    if theme.button(I, ctx, '+##expand', 20, RULER_H - 4) then S.compact = false; save_settings() end
    theme.tooltip(I, ctx, 'Show the toolbar and the track list')
  end
  S.view_w = view_w
end

-- ---------------------------------------------------------------------------
-- The track list.

local function clef_label(id)
  for _, c in ipairs(notation.CLEFS) do if c.id == id then return c.label end end
  return id
end

local function draw_panel(h)
  local I, ctx = S.ImGui, S.ctx
  if not I.BeginChild(ctx, '##tracks', PANEL_W, h, I.ChildFlags_None) then return end
  local w = PANEL_W - 20
  I.SetCursorPos(ctx, 10, 10)
  I.BeginGroup(ctx)
  theme.section(I, ctx, 'Tracks', w)
  local bw = (w - 2 * 6) / 3
  local changed = false
  if theme.button(I, ctx, 'All', bw) then S.hidden = {}; changed = true end
  theme.tooltip(I, ctx, 'Show every track')
  I.SameLine(ctx, 0, 6)
  if theme.button(I, ctx, 'None', bw) then
    for _, t in ipairs(S.tracks or {}) do S.hidden[t.guid] = true end
    changed = true
  end
  theme.tooltip(I, ctx, 'Hide every track')
  I.SameLine(ctx, 0, 6)
  if theme.button(I, ctx, 'Selected', bw) then
    S.hidden = {}
    for _, t in ipairs(S.tracks or {}) do
      if not (reaper.ValidatePtr2(S.proj, t.track, 'MediaTrack*') and reaper.IsTrackSelected(t.track)) then
        S.hidden[t.guid] = true
      end
    end
    changed = true
  end
  theme.tooltip(I, ctx, 'Show only the tracks selected in REAPER')
  I.Dummy(ctx, 0, 4)
  I.EndGroup(ctx)

  local list_h = h - I.GetCursorPosY(ctx) - 34
  I.SetCursorPosX(ctx, 4)
  local c = 0
  c = c + 1; I.PushStyleColor(ctx, I.Col_ChildBg, P.surface)
  if I.BeginChild(ctx, '##tracklist', PANEL_W - 8, math.max(20, list_h), I.ChildFlags_None) then
    for _, b in ipairs(S.built or {}) do
      local t = b.track
      I.PushID(ctx, t.guid)
      local shown = not S.hidden[t.guid]
      I.SetCursorPosX(ctx, 6)
      local rv, v = theme.checkbox(I, ctx, '##show', shown)
      if rv then
        if v then S.hidden[t.guid] = nil else S.hidden[t.guid] = true end
        changed = true
      end
      I.SameLine(ctx, 0, 6)
      local x, y = I.GetCursorScreenPos(ctx)
      local lh = I.GetFrameHeight(ctx)
      I.DrawList_AddRectFilled(I.GetWindowDrawList(ctx), x, y + lh / 2 - 4, x + 8, y + lh / 2 + 4, t.color or P.faint, 2)
      I.Dummy(ctx, 10, lh)
      I.SameLine(ctx, 0, 6)
      local name = t.name ~= '' and t.name or ('Track ' .. t.index)
      I.AlignTextToFramePadding(ctx)
      local why = S.sm_out[t.guid]
      local dim = not is_shown(t.guid)
      if dim then I.PushStyleColor(ctx, I.Col_Text, P.faint) end
      if I.Selectable(ctx, name .. '##name', false, I.SelectableFlags_AllowOverlap, 0, 0) then
        if shown then S.hidden[t.guid] = true else S.hidden[t.guid] = nil end
        changed = true
      end
      if dim then I.PopStyleColor(ctx) end
      local row_hovered = I.IsItemHovered(ctx, I.HoveredFlags_DelayNormal)
      if why then
        -- Why solo / mute leaves it out, at the row's right: M muted, S not soloed.
        local tag = why == 'muted' and 'M' or 'S'
        local tw = I.CalcTextSize(ctx, tag)
        local wx = I.GetWindowPos(ctx)
        local rx = wx + I.GetWindowWidth(ctx)
        local _, ry = I.GetItemRectMin(ctx)
        I.DrawList_AddText(I.GetWindowDrawList(ctx), rx - tw - 10, ry + 3,
                           why == 'muted' and 0xF0645AFF or 0xE3B341FF, tag)
      end
      if I.BeginPopupContextItem(ctx, '##clef') then
        I.PushStyleColor(ctx, I.Col_Text, P.muted)
        I.Text(ctx, 'Clef')
        I.PopStyleColor(ctx)
        I.Separator(ctx)
        for _, cdef in ipairs(notation.CLEFS) do
          local label = cdef.label
          if cdef.id == 'auto' then label = 'Auto (' .. clef_label(notation.auto_clef(t.notes, t.name)) .. ')' end
          if I.MenuItem(ctx, label, nil, b.mode == cdef.id) then
            S.clefs[t.guid] = cdef.id ~= 'auto' and cdef.id or nil
            S.need_build = true
            changed = true
          end
        end
        if b.clef == 'grand' then
          I.Dummy(ctx, 0, 4)
          I.PushStyleColor(ctx, I.Col_Text, P.muted)
          I.Text(ctx, 'Piano split')
          I.PopStyleColor(ctx)
          I.Separator(ctx)
          local cur = S.splits[t.guid] or 'auto'
          for _, sdef in ipairs(notation.SPLITS) do
            if I.MenuItem(ctx, sdef.label, nil, cur == sdef.id) then
              S.splits[t.guid] = sdef.id ~= 'auto' and sdef.id or nil
              S.need_build = true
              changed = true
            end
          end
        end
        I.EndPopup(ctx)
      end
      if row_hovered then
        I.SetTooltip(ctx, name .. '\nClef: ' .. clef_label(b.clef) .. (b.mode == 'auto' and ' (auto)' or '')
                     .. (why and ('\nLeft out: ' .. why .. ' in REAPER (Solo/Mute is on)') or '')
                     .. '\nClick to show / hide, right-click for the clef.')
      end
      I.PopID(ctx)
    end
    I.EndChild(ctx)
  end
  I.PopStyleColor(ctx, c)

  local n_shown, n = 0, #(S.built or {})
  for _, b in ipairs(S.built or {}) do if is_shown(b.track.guid) then n_shown = n_shown + 1 end end
  I.SetCursorPos(ctx, 10, h - 24)
  theme.muted_text(I, ctx, string.format('%d of %d shown  ·  %d measures', n_shown, n, #(S.measures or {})))
  I.EndChild(ctx)
  if changed then save_choices() end
end

-- ---------------------------------------------------------------------------
-- The toolbar.

local SIZE_PRESETS = { 25, 35, 50, 65, 80, 100, 125, 150, 200 }

-- Scales the whole score by f: staff size and horizontal spacing together,
-- the left edge of the view and the top of what is shown kept in place.
local function scale_score(f)
  local v = S.view
  local old = v.zoomv
  v.zoomv = math.max(ZOOMV_MIN, math.min(ZOOMV_MAX, v.zoomv * f))
  local r = v.zoomv / old
  v.ppq = math.max(2, math.min(4000, v.ppq * r))
  v.sy = v.sy * r
  save_settings()
end

local function key_label()
  if S.key_mode == 'auto' then
    local short = 'C'
    for _, k in ipairs(notation.KEYS) do if k.fifths == (S.fifths or 0) then short = k.short end end
    return 'Auto (' .. short .. ')'
  end
  for _, k in ipairs(notation.KEYS) do if k.fifths == S.key_mode then return k.label end end
  return 'C'
end

local function draw_toolbar()
  local I, ctx = S.ImGui, S.ctx
  local h = I.GetFrameHeight(ctx)
  if theme.button(I, ctx, 'Tracks', 0, h, S.panel_open) then S.panel_open = not S.panel_open; save_settings() end
  theme.tooltip(I, ctx, 'Show or hide the track list')
  I.SameLine(ctx, 0, 14)

  I.AlignTextToFramePadding(ctx)
  theme.muted_text(I, ctx, 'Grid')
  I.SameLine(ctx, 0, 6)
  if theme.begin_combo(I, ctx, '##grid', notation.grid_by_id(S.grid_id).label, 110) then
    for _, g in ipairs(notation.GRIDS) do
      if I.Selectable(ctx, g.label, g.id == S.grid_id) then
        S.grid_id = g.id; S.need_build = true; save_settings()
      end
    end
    I.EndCombo(ctx)
  end
  theme.tooltip(I, ctx, 'The shortest value written: notes are snapped to it')
  I.SameLine(ctx, 0, 14)

  I.AlignTextToFramePadding(ctx)
  theme.muted_text(I, ctx, 'Key')
  I.SameLine(ctx, 0, 6)
  if theme.begin_combo(I, ctx, '##key', key_label(), 190) then
    if I.Selectable(ctx, 'Auto (detected)', S.key_mode == 'auto') then
      S.key_mode = 'auto'; S.need_build = true; save_choices()
    end
    I.Separator(ctx)
    for _, k in ipairs(notation.KEYS) do
      if I.Selectable(ctx, k.label, S.key_mode == k.fifths) then
        S.key_mode = k.fifths; S.need_build = true; save_choices()
      end
    end
    I.EndCombo(ctx)
  end
  theme.tooltip(I, ctx, 'The key signature (kept in the project)')
  I.SameLine(ctx, 0, 14)

  -- Size: the whole score scaled -- staff height and horizontal spacing
  -- together, so smaller shows more music without the notes colliding.
  I.AlignTextToFramePadding(ctx)
  theme.muted_text(I, ctx, 'Size')
  I.SameLine(ctx, 0, 6)
  if theme.button(I, ctx, '-##size', h, h) then scale_score(1 / 1.15) end
  theme.tooltip(I, ctx, 'Smaller score')
  I.SameLine(ctx, 0, 2)
  if theme.begin_combo(I, ctx, '##sizepct', string.format('%d%%', math.floor(S.view.zoomv * 100 + 0.5)), 72) then
    for _, pct in ipairs(SIZE_PRESETS) do
      if I.Selectable(ctx, pct .. '%', math.abs(S.view.zoomv * 100 - pct) < 0.5) then
        scale_score((pct / 100) / S.view.zoomv)
      end
    end
    I.EndCombo(ctx)
  end
  theme.tooltip(I, ctx, 'Score size')
  I.SameLine(ctx, 0, 2)
  if theme.button(I, ctx, '+##size', h, h) then scale_score(1.15) end
  theme.tooltip(I, ctx, 'Larger score')
  I.SameLine(ctx, 0, 14)

  if theme.button(I, ctx, 'Follow', 0, h, S.follow) then S.follow = not S.follow; save_settings() end
  theme.tooltip(I, ctx, 'Keep the play cursor in view while playing')
  I.SameLine(ctx, 0, 6)
  if theme.button(I, ctx, 'Solo/Mute', 0, h, S.follow_sm) then S.follow_sm = not S.follow_sm; save_settings() end
  theme.tooltip(I, ctx, "Follow REAPER's solo and mute: show only the soloed tracks," .. '\n'
                        .. 'or, with no solo, hide the muted ones (parent folders count)')
  I.SameLine(ctx, 0, 6)
  if theme.button(I, ctx, 'Fit', 0, h) then
    local end_qn = (S.measures and #S.measures > 0) and S.measures[#S.measures].qe or 16
    S.view.qn0 = 0
    if S.view_w and S.view_w > 50 then S.view.ppq = (S.view_w - 20) / end_qn end
  end
  theme.tooltip(I, ctx, 'Zoom to show the whole score')
  I.SameLine(ctx, 0, 6)
  if theme.button(I, ctx, 'Compact', 0, h) then S.compact = true; save_settings() end
  theme.tooltip(I, ctx, 'Compact view: the score alone, without the toolbar and the track list.\n'
                        .. 'The + button at the top left brings them back.')

  -- The navigation as REAPER binds it, on the right.
  if S.map then
    local parts = {}
    local z, sh, sv = viewkeys.wheel_hint(S.map, 'ZoomH'), viewkeys.wheel_hint(S.map, 'ScrollH'),
                      viewkeys.wheel_hint(S.map, 'ScrollV')
    local zv = viewkeys.wheel_hint(S.map, 'ZoomV')
    if z then parts[#parts + 1] = 'Zoom ' .. z end
    if sh then parts[#parts + 1] = 'Scroll ' .. sh end
    if sv then parts[#parts + 1] = 'Up/down ' .. sv end
    if zv then parts[#parts + 1] = 'Staff size ' .. zv end
    local hint = table.concat(parts, '  ·  ')
    local tw = I.CalcTextSize(ctx, hint)
    local avail = I.GetContentRegionAvail(ctx)
    if tw + 20 < avail then
      I.SameLine(ctx, 0, avail - tw)
      I.AlignTextToFramePadding(ctx)
      I.PushStyleColor(ctx, I.Col_Text, P.faint)
      I.Text(ctx, hint)
      I.PopStyleColor(ctx)
      theme.tooltip(I, ctx, "Your REAPER view shortcuts (Main section), read from reaper-kb.ini.\n"
                            .. "Middle-drag pans, a click moves the edit cursor, Space plays / stops.")
    end
  end
end

-- ---------------------------------------------------------------------------
-- The frame.

local function frame()
  local I, ctx = S.ImGui, S.ctx
  local now = reaper.time_precise()
  check_project(now)
  if S.need_build then S.need_build = false; build() end
  update_solo_mute()

  local fonts = 0
  if S.ui_font then I.PushFont(ctx, S.ui_font, theme.FONT_SIZE); fonts = 1 end
  local c, v = theme.push(I, ctx)
  if S.compact then
    -- Compact: the score alone, with a thin margin.
    I.PushStyleVar(ctx, I.StyleVar_WindowPadding, 3, 3)
    v = v + 1
  end
  I.SetNextWindowSize(ctx, 1100, 650, I.Cond_FirstUseEver)
  local visible, open = I.Begin(ctx, TITLE, true, I.WindowFlags_NoScrollbar | I.WindowFlags_NoScrollWithMouse)
  if visible then
    if not S.compact then
      draw_toolbar()
      I.Dummy(ctx, 0, 2)
    end
    local aw, ah = I.GetContentRegionAvail(ctx)
    if S.panel_open and not S.compact then
      draw_panel(ah)
      I.SameLine(ctx, 0, 8)
      aw = aw - PANEL_W - 8
    end
    local x, y = I.GetCursorScreenPos(ctx)
    if I.BeginChild(ctx, '##score', aw, ah, I.ChildFlags_None,
                    I.WindowFlags_NoScrollbar | I.WindowFlags_NoScrollWithMouse) then
      draw_canvas(x, y, aw, ah)
      I.EndChild(ctx)
    end
    I.End(ctx)
  end
  theme.pop(I, ctx, c, v)
  if fonts > 0 then I.PopFont(ctx) end
  return open
end

function M.run(ImGui, script_dir)
  S.ImGui = ImGui
  S.ctx = ImGui.CreateContext(TITLE)
  local path = smufl.find_font(script_dir)
  S.metrics = path and smufl.load_metrics(path) or nil
  S.ui_font, S.music_font = theme.create_fonts(ImGui, S.ctx, S.metrics and path or nil)
  if not S.music_font then S.metrics = nil end
  S.grid_id = get_ext('grid', '16')
  S.follow = get_ext('follow', '1') == '1'
  S.panel_open = get_ext('panel', '1') == '1'
  S.follow_sm = get_ext('solomute', '0') == '1'
  S.compact = get_ext('compact', '0') == '1'
  S.sm_out = {}
  S.view = { qn0 = 0, ppq = tonumber(get_ext('ppq', '60')) or 60, zoomv = tonumber(get_ext('zoomv', '1')) or 1, sy = 0 }
  S.hidden, S.clefs, S.key_mode, S.splits = {}, {}, 'auto', {}
  S.built = {}

  reaper.atexit(save_settings)
  local function loop()
    local ok, open = xpcall(frame, debug.traceback)
    if not ok then
      reaper.ShowConsoleMsg('\n' .. TITLE .. ' error:\n' .. tostring(open) .. '\n')
      return
    end
    if open then reaper.defer(loop) end
  end
  reaper.defer(loop)
end

return M
