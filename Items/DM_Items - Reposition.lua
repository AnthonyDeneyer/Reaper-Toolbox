-- @description Items - Reposition (space items with a random delay, trigger rate or crossfade)
-- @author Anthony Deneyer
-- @version 1.4
-- @changelog
--   Delay from the snap offset: measured to the next snap offset, not to its start.
--   What the settings move is a preview until Commit: clicking elsewhere or closing
--   the window puts everything back.
--   Time and random ranges up to 10 minutes on the sliders.
--   The items always follow the settings: no more Live switch.
--   Crossfade: choice of the fades' type.
--   Delay and Trigger rate: measured from the start, the end or the snap offset.
-- @about
--   Lays the selected items out one after the other, as a Wwise random container
--   in continuous mode would play them:
--     Order       Shuffle (each item once, in a random order) or Sequence (order kept).
--     Transition  Delay: silence between the end of an item and the start of the next.
--                 Trigger rate: time between two starts; items may overlap.
--                 Crossfade: overlap between two items, their fades set to match,
--                 at most half of the shorter one. The type of the fades is a choice:
--                 equal power, linear, S-curve...
--     From        The point the time is measured from. Delay: from the start or the end
--                 of an item to the start of the next, or from snap offset to snap offset.
--                 Trigger rate: between the starts, the ends or the snap offsets of two
--                 items.
--     Time        The transition's base duration, with its own random range below (-)
--                 and above (+), without the 1 second limit. Ctrl+click types any value.
--
--   The first item's position is the starting point. The items follow every setting
--   as it moves, always from where they were first found, but only as a preview:
--   Commit (or Enter) keeps it, as one undo point. Clicking outside of the window or
--   closing it puts everything back as it was. Space plays and stops the project, so
--   that a preview can be heard before it is kept.
--
--   Keep layers    sounds stacked on each other stay together and count as one element.
--   Envelopes      the tracks' envelopes and automation items move with the sounds above
--                  them (when the setting is released).
--   Split tracks   one independent sequence per track.
--   Locked items stay where they are.
--
--   Needs ReaImGui 0.10 or later (ReaPack: ReaTeam Extensions). The look is
--   DM-XYZ-Pad's, and follows its theme (<resources>/DM-XYZ-Pad/theme.txt) when there is one.

local r = reaper
local TITLE = 'Reposition'
local SECTION = 'DEMUTE_Reposition'
local UNDO_LABEL = 'Reposition items'

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local settings = {
  shuffle = true, mode = 'delay',
  -- base time and random range, one set per transition
  delay_time = 3.0, delay_minus = 1.0, delay_plus = 5.0,
  rate_time  = 5.0, rate_minus  = 2.0, rate_plus  = 2.0,
  xfade_time = 0.5, xfade_minus = 0.2, xfade_plus = 0.2,
  delay_from = 'end', rate_from = 'start',
  xfade_shape = 7, -- REAPER's fade shape, 0..7 (7 = equal power)
  groups = true, automation = true, per_track = false,
}

local MODE_KEYS = { delay = true, rate = true, xfade = true }
local FROM_KEYS = { start = true, ['end'] = true, snap = true }

for key, def in pairs(settings) do
  local v = r.GetExtState(SECTION, key)
  if v ~= '' then
    if type(def) == 'boolean' then settings[key] = v == 'true'
    elseif type(def) == 'number' then settings[key] = math.max(0, tonumber(v) or def)
    elseif (key == 'mode' and MODE_KEYS or FROM_KEYS)[v] then settings[key] = v end
  end
end

settings.xfade_shape = math.min(7, math.floor(settings.xfade_shape))

local function save_settings()
  for key, v in pairs(settings) do r.SetExtState(SECTION, key, tostring(v), true) end
end

---------------------------------------------------------------------------
-- Snapshot: the selected items as they were found. Every placement starts from
-- it, so a setting can move back and forth without drifting.
---------------------------------------------------------------------------
local EPS = 1e-6
local FADES = { 'D_FADEINLEN', 'D_FADEOUTLEN', 'D_FADEINLEN_AUTO', 'D_FADEOUTLEN_AUTO',
                'C_FADEINSHAPE', 'C_FADEOUTSHAPE', 'D_FADEINDIR', 'D_FADEOUTDIR' }

local function info(item, key) return r.GetMediaItemInfo_Value(item, key) end

local function take_snapshot()
  local snap = { proj = r.EnumProjects(-1), count = r.GetProjectStateChangeCount(0),
                 items = {}, by_item = {} }
  for i = 0, r.CountSelectedMediaItems(0) - 1 do
    local item = r.GetSelectedMediaItem(0, i)
    local pos = info(item, 'D_POSITION')
    local it = { item = item, pos = pos, now = pos, kept = pos, len = info(item, 'D_LENGTH'), fades = {},
                 snap = info(item, 'D_SNAPOFFSET'),
                 tr = r.GetMediaItem_Track(item), locked = info(item, 'C_LOCK') & 1 == 1 }
    it.fin = pos + it.len
    it.track = r.GetMediaTrackInfo_Value(it.tr, 'IP_TRACKNUMBER')
    for _, key in ipairs(FADES) do it.fades[key] = info(item, key) end
    it.now_fades, it.kept_fades = it.fades, it.fades
    snap.items[i + 1] = it
    snap.by_item[item] = it
  end
  return snap
end

local function envelope_chunk(env)
  local _, chunk = r.GetEnvelopeStateChunk(env, '', false)
  return chunk
end

-- Whether the project still holds what the snapshot, or the last placement
-- made from it, left there.
local function still_valid(snap)
  if snap.proj ~= r.EnumProjects(-1) or #snap.items ~= r.CountSelectedMediaItems(0) then return false end
  for i = 0, #snap.items - 1 do
    if not snap.by_item[r.GetSelectedMediaItem(0, i)] then return false end
  end
  local count = r.GetProjectStateChangeCount(0)
  if count == snap.count then return true end
  for _, it in ipairs(snap.items) do
    if math.abs(info(it.item, 'D_POSITION') - it.now) > EPS or math.abs(info(it.item, 'D_LENGTH') - it.len) > EPS
       or math.abs(info(it.item, 'D_SNAPOFFSET') - it.snap) > EPS
       or r.GetMediaItem_Track(it.item) ~= it.tr or (info(it.item, 'C_LOCK') & 1 == 1) ~= it.locked then
      return false
    end
  end
  for _, e in ipairs(snap.envs or {}) do
    if not r.ValidatePtr2(0, e.env, 'TrackEnvelope*') or envelope_chunk(e.env) ~= e.now then return false end
  end
  snap.count = count
  return true
end

---------------------------------------------------------------------------
-- Units: what the container plays -- an item, or items that overlap
---------------------------------------------------------------------------
local function by_position(a, b)
  if a.pos ~= b.pos then return a.pos < b.pos end
  if a.track ~= b.track then return a.track < b.track end
  return a.fin < b.fin
end

-- Returns the units free to move, and how many are locked. Per track, only
-- the items of one track can overlap.
local function build_units(snap, opt)
  local items = { table.unpack(snap.items) }
  table.sort(items, by_position)

  local free, locked, open = {}, 0, {}
  local units = {}
  for _, it in ipairs(items) do
    local key = opt.per_track and it.track or 0
    local unit = opt.groups and open[key]
    if not unit or it.pos >= unit.fin - EPS then
      -- a block's snap offset is its first item's
      unit = { items = {}, pos = it.pos, fin = it.fin, track = it.track, snap = it.snap }
      units[#units + 1] = unit
      open[key] = unit
    end
    unit.items[#unit.items + 1] = it
    unit.fin = math.max(unit.fin, it.fin)
    unit.track = math.min(unit.track, it.track)
    unit.locked = unit.locked or it.locked
  end
  for _, unit in ipairs(units) do
    unit.len = unit.fin - unit.pos
    if unit.locked then locked = locked + 1 else free[#free + 1] = unit end
  end
  return free, locked
end

---------------------------------------------------------------------------
-- The draw: every unit's new position. Same seed, same draw.
---------------------------------------------------------------------------
-- Where a unit's reference point is, from its start.
local function ref_offset(unit, from)
  return from == 'end' and unit.len or from == 'snap' and unit.snap or 0
end

local function lay_out(units, opt, seed)
  local lanes, by_track = {}, {}
  for _, unit in ipairs(units) do
    local key = opt.per_track and unit.track or 0
    if not by_track[key] then
      by_track[key] = {}
      lanes[#lanes + 1] = by_track[key]
    end
    table.insert(by_track[key], unit)
  end

  local base  = opt[opt.mode .. '_time']
  local minus = opt[opt.mode .. '_minus']
  local plus  = opt[opt.mode .. '_plus']

  math.randomseed(seed)
  for _, lane in ipairs(lanes) do
    local start = lane[1].pos
    -- drawn before the shuffle: moving a slider stretches the draw, never redraws it
    local rnd = {}
    for i = 1, #lane do rnd[i] = math.random() end
    if opt.shuffle then
      for i = #lane, 2, -1 do
        local j = math.random(i)
        lane[i], lane[j] = lane[j], lane[i]
      end
    end

    for i, unit in ipairs(lane) do
      unit.fade_in, unit.fade_out = nil, nil
      if i == 1 then
        unit.new = start
      else
        local prev = lane[i - 1]
        local t = math.max(0, base - minus + rnd[i] * (minus + plus))
        if opt.mode == 'delay' then
          unit.new = prev.new + ref_offset(prev, opt.delay_from) + t
          if opt.delay_from == 'snap' then unit.new = unit.new - unit.snap end
        elseif opt.mode == 'rate' then
          unit.new = prev.new + ref_offset(prev, opt.rate_from) + t - ref_offset(unit, opt.rate_from)
        else
          t = math.min(t, prev.len / 2, unit.len / 2)
          unit.new = prev.new + prev.len - t
          prev.fade_out, unit.fade_in = t, t
        end
      end
    end

    -- Measured between ends or snap offsets, a long item can start before the
    -- first one: the lane is shifted so that nothing starts before its origin.
    local first = start
    for _, unit in ipairs(lane) do first = math.min(first, unit.new) end
    if first < start then
      for _, unit in ipairs(lane) do unit.new = unit.new + start - first end
    end
  end
  return lanes
end

---------------------------------------------------------------------------
-- Automation: what lies under the items on their tracks' envelopes
---------------------------------------------------------------------------
-- The stretches of timeline each unit covers on each track, overlaps merged.
local function covered_ranges(units)
  local by_track = {}
  for _, unit in ipairs(units) do
    local mine = {}
    for _, it in ipairs(unit.items) do
      local tr = it.tr
      mine[tr] = mine[tr] or {}
      table.insert(mine[tr], { a = it.pos, b = it.fin })
    end
    for tr, list in pairs(mine) do
      table.sort(list, function(x, y) return x.a < y.a end)
      by_track[tr] = by_track[tr] or {}
      local cur
      for _, one in ipairs(list) do
        if cur and one.a <= cur.b then
          cur.b = math.max(cur.b, one.b)
        else
          cur = { a = one.a, b = one.b, delta = unit.new - unit.pos }
          table.insert(by_track[tr], cur)
        end
      end
    end
  end
  return by_track
end

local function move_envelope(env, ranges)
  -- automation items starting under an item follow it
  local n_ai = r.CountAutomationItems(env)
  local ai_moves = {}
  for i = 0, n_ai - 1 do
    local pos = r.GetSetAutomationItemInfo(env, i, 'D_POSITION', 0, false)
    for _, g in ipairs(ranges) do
      if pos >= g.a - EPS and pos < g.b - EPS then
        ai_moves[#ai_moves + 1] = { i, pos + g.delta }
        break
      end
    end
  end

  local points, flat = {}, true
  for i = 0, r.CountEnvelopePoints(env) - 1 do
    local _, t, v, shape, tension, sel = r.GetEnvelopePoint(env, i)
    points[#points + 1] = { t = t, v = v, shape = shape, tension = tension, sel = sel }
    if v ~= points[1].v then flat = false end
  end

  if not flat then
    -- Each stretch leaves with its points and its value at both edges. With
    -- automation items the value read is not the points' own: points only.
    local out = {}
    local function put(t, v, shape, tension, sel)
      out[#out + 1] = { t = t, v = v, shape = shape, tension = tension, sel = sel }
    end
    for _, g in ipairs(ranges) do
      local last = points[1]
      local function edge(t, at)
        if n_ai > 0 then return end
        local _, v = r.Envelope_Evaluate(env, at, 0, 0)
        put(t + g.delta, v, last.shape, last.tension, false)
      end
      local inside, margin = {}, n_ai > 0 and 0 or EPS
      for _, p in ipairs(points) do
        if p.t <= g.a + margin then last = p end
        if p.t >= g.a + margin and p.t < g.b - 2 * margin then inside[#inside + 1] = p end
      end
      edge(g.a, g.a + EPS)
      for _, p in ipairs(inside) do
        put(p.t + g.delta, p.v, p.shape, p.tension, p.sel)
        last = p
      end
      edge(g.b - 2 * EPS, g.b - 2 * EPS)
    end

    for _, g in ipairs(ranges) do
      r.DeleteEnvelopePointRange(env, g.a - EPS / 2, g.b - EPS / 2)
      r.DeleteEnvelopePointRange(env, g.a + g.delta - EPS / 2, g.b + g.delta - EPS / 2)
    end
    for _, p in ipairs(out) do
      r.InsertEnvelopePoint(env, p.t, p.v, p.shape, p.tension, p.sel, true)
    end
    r.Envelope_SortPoints(env)
  end

  -- An index may change as an automation item passes another: each is found
  -- again by its position, the ones already moved left out by their target.
  table.sort(ai_moves, function(x, y) return x[2] > y[2] end)
  local parked = {}
  for k, m in ipairs(ai_moves) do parked[k] = { id = m[1], target = m[2] } end
  -- first far away in a known order, then home: no two ever share a place
  local FAR = 1e6
  table.sort(parked, function(x, y) return x.id > y.id end)
  for k, m in ipairs(parked) do
    m.far = FAR + (#parked - k) * 1e4
    r.GetSetAutomationItemInfo(env, m.id, 'D_POSITION', m.far, true)
  end
  for _, m in ipairs(parked) do
    for i = 0, n_ai - 1 do
      if math.abs(r.GetSetAutomationItemInfo(env, i, 'D_POSITION', 0, false) - m.far) < 1 then
        r.GetSetAutomationItemInfo(env, i, 'D_POSITION', m.target, true)
        break
      end
    end
  end
end

---------------------------------------------------------------------------
-- Placing: `place` moves the items, as often as a setting moves, and
-- `place_envelopes` their automation; both are a preview. `commit` keeps it, as one
-- undo point; `revert` goes back to what was last kept.
---------------------------------------------------------------------------
local function capture_envelopes(snap)
  if snap.envs then return end
  snap.envs = {}
  local seen = {}
  for _, it in ipairs(snap.items) do
    if not seen[it.tr] then
      seen[it.tr] = true
      for i = 0, r.CountTrackEnvelopes(it.tr) - 1 do
        local env = r.GetTrackEnvelope(it.tr, i)
        local chunk = envelope_chunk(env)
        table.insert(snap.envs, { env = env, track = it.tr, was = chunk, now = chunk, kept = chunk })
      end
    end
  end
end

local function place(snap, units, opt, seed)
  capture_envelopes(snap)
  lay_out(units, opt, seed)
  local unit_of = {}
  for _, unit in ipairs(units) do
    for _, it in ipairs(unit.items) do unit_of[it] = unit end
  end

  r.PreventUIRefresh(1)
  for _, it in ipairs(snap.items) do
    if not it.locked then
      local unit = unit_of[it]
      it.now = it.pos + (unit and unit.new - unit.pos or 0)
      local fades = {}
      for key, v in pairs(it.fades) do fades[key] = v end
      if unit then
        if #unit.items == 1 then
          -- the automatic crossfades with the former neighbours
          fades.D_FADEINLEN_AUTO, fades.D_FADEOUTLEN_AUTO = -1, -1
        end
        if unit.fade_in and it.pos - unit.pos < EPS then
          fades.C_FADEINSHAPE, fades.D_FADEINDIR = opt.xfade_shape, 0
          fades.D_FADEINLEN_AUTO, fades.D_FADEINLEN = -1, math.min(unit.fade_in, it.len)
        end
        if unit.fade_out and unit.fin - it.fin < EPS then
          fades.C_FADEOUTSHAPE, fades.D_FADEOUTDIR = opt.xfade_shape, 0
          fades.D_FADEOUTLEN_AUTO, fades.D_FADEOUTLEN = -1, math.min(unit.fade_out, it.len)
        end
      end
      it.now_fades = fades
      r.SetMediaItemInfo_Value(it.item, 'D_POSITION', it.now)
      for _, key in ipairs(FADES) do r.SetMediaItemInfo_Value(it.item, key, fades[key]) end
    end
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  snap.previewing = true
  snap.count = r.GetProjectStateChangeCount(0)
end

-- `units` as the last `place` laid them out.
local function place_envelopes(snap, units, opt)
  r.PreventUIRefresh(1)
  local by_track = opt.automation and covered_ranges(units) or {}
  for _, e in ipairs(snap.envs) do
    if r.ValidatePtr2(0, e.env, 'TrackEnvelope*') then
      if e.now ~= e.was then r.SetEnvelopeStateChunk(e.env, e.was, false) end
      if by_track[e.track] then move_envelope(e.env, by_track[e.track]) end
      e.now = envelope_chunk(e.env)
    end
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  snap.count = r.GetProjectStateChangeCount(0)
end

local function commit(snap, units, opt)
  r.Undo_BeginBlock()
  place_envelopes(snap, units, opt)
  r.Undo_EndBlock(UNDO_LABEL, -1)
  for _, it in ipairs(snap.items) do it.kept, it.kept_fades = it.now, it.now_fades end
  for _, e in ipairs(snap.envs) do e.kept = e.now end
  snap.previewing = false
  snap.count = r.GetProjectStateChangeCount(0)
end

-- What was moved or edited by hand since the preview is left alone.
local function revert(snap)
  if not snap.previewing then return end
  snap.previewing = false
  local proj = snap.proj
  if not r.ValidatePtr(proj, 'ReaProject*') then return end
  local touched = r.GetProjectStateChangeCount(proj) ~= snap.count
  local restored = false

  r.PreventUIRefresh(1)
  for _, it in ipairs(snap.items) do
    if not it.locked and r.ValidatePtr2(proj, it.item, 'MediaItem*')
       and math.abs(info(it.item, 'D_POSITION') - it.now) < EPS then
      r.SetMediaItemInfo_Value(it.item, 'D_POSITION', it.kept)
      for _, key in ipairs(FADES) do r.SetMediaItemInfo_Value(it.item, key, it.kept_fades[key]) end
      it.now, it.now_fades = it.kept, it.kept_fades
      restored = true
    end
  end
  for _, e in ipairs(snap.envs) do
    if e.now ~= e.kept and r.ValidatePtr2(proj, e.env, 'TrackEnvelope*') and envelope_chunk(e.env) == e.now then
      r.SetEnvelopeStateChunk(e.env, e.kept, false)
      e.kept = envelope_chunk(e.env)
      e.now = e.kept
      restored = true
    end
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  -- An undo point made meanwhile (the click that selects an item) holds the
  -- preview: another one after it holds the real positions.
  if touched and restored then r.Undo_OnStateChangeEx2(proj, UNDO_LABEL .. ': preview dropped', -1, -1) end
  snap.count = r.GetProjectStateChangeCount(proj)
end

---------------------------------------------------------------------------
-- ReaImGui
---------------------------------------------------------------------------
if not r.ImGui_GetBuiltinPath then
  r.MB('This script needs ReaImGui 0.10 or later.\nInstall it with ReaPack (ReaTeam Extensions).', TITLE, 0)
  return
end
local script_dir = debug.getinfo(1, 'S').source:match('^@?(.*[\\/])')
local UI = dofile(script_dir .. '../Lib/DM_UI.lua')
local ImGui = UI.imgui('0.10')

---------------------------------------------------------------------------
-- Look: Lib/DM_UI
---------------------------------------------------------------------------
local ctx = ImGui.CreateContext(TITLE)
local P = UI.P
local WIDTH, GAP = 320, 8

local function section(title) UI.section(ctx, title, WIDTH) end
local function help(text) UI.help(ctx, text) end
local function button(label, w, h, primary)
  return (primary and UI.primary_button or ImGui.Button)(ctx, label, w, h)
end

-- A segmented choice; returns the value picked.
local function segments(id, value, choices)
  local w = (WIDTH - GAP * (#choices - 1)) / #choices
  for i, c in ipairs(choices) do
    if i > 1 then ImGui.SameLine(ctx, 0, GAP) end
    if button(c.label .. '##' .. id .. i, w, 24, c.value == value) then value = c.value end
    help(c.tip)
  end
  return value
end

local LABEL_W = 84
local function time_row(label, key, hi, tip)
  ImGui.AlignTextToFramePadding(ctx)
  ImGui.TextDisabled(ctx, label)
  help(tip)
  ImGui.SameLine(ctx, LABEL_W)
  ImGui.SetNextItemWidth(ctx, WIDTH - LABEL_W + 10)
  -- a typed value may go past the slider's end
  local changed, v = ImGui.SliderDouble(ctx, '##' .. key, settings[key], 0, hi, '%.2f s',
                                        ImGui.SliderFlags_Logarithmic)
  if changed then settings[key] = math.max(0, v) end
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then save_settings() end
  help(tip .. '\nCtrl+click to type any value.')
end

local function check(label, key, tip)
  local changed, v = ImGui.Checkbox(ctx, label, settings[key])
  if changed then settings[key] = v; save_settings() end
  help(tip)
end

-- The crossfade types: REAPER's fade shapes, their gain curves as it plays them.
-- The fade out takes the same shape, mirrored in time.
local XFADES = {
  { shape = 7, label = 'Equal power', tip = 'Constant power. For sounds that differ from each other.',
    gain = function(x) return math.sin(x * math.pi / 2) end },
  { shape = 0, label = 'Linear', tip = 'Constant amplitude. For sounds that are alike.',
    gain = function(x) return x end },
  { shape = 5, label = 'S-curve', tip = 'Constant amplitude, soft at both ends.',
    gain = function(x) return x * x * (3 - 2 * x) end },
  { shape = 6, label = 'Steep S-curve', tip = 'Constant amplitude, a quick switch in the middle.',
    gain = function(x) return x < 0.5 and 8 * x ^ 4 or 1 - 8 * (1 - x) ^ 4 end },
  { shape = 1, label = 'Fast start', tip = 'Both sounds stay loud: a bump in the middle.',
    gain = function(x) return 1 - (1 - x) ^ 2 end },
  { shape = 3, label = 'Very fast start', tip = 'Both sounds stay almost full: a strong bump in the middle.',
    gain = function(x) return 1 - (1 - x) ^ 4 end },
  { shape = 2, label = 'Slow start', tip = 'Both sounds are low in the middle: a dip.',
    gain = function(x) return x * x end },
  { shape = 4, label = 'Very slow start', tip = 'Almost silent in the middle: a deep dip.',
    gain = function(x) return x ^ 4 end },
}

local function xfade_row()
  local gap, h, pad, steps = 4, 28, 6, 16
  local w = (WIDTH - gap * (#XFADES - 1)) / #XFADES
  local dl = ImGui.GetWindowDrawList(ctx)
  local current
  for i, one in ipairs(XFADES) do
    if i > 1 then ImGui.SameLine(ctx, 0, gap) end
    local x, y = ImGui.GetCursorScreenPos(ctx)
    local on = one.shape == settings.xfade_shape
    if button('##xfade' .. i, w, h, on) then
      settings.xfade_shape = one.shape
      save_settings()
    end
    help(one.label .. '\n' .. one.tip)
    if on then current = one end
    -- the fade out, then the fade in over it
    for pass = 1, 2 do
      local col = pass == 2 and (on and 0xFFFFFFFF or P.text) or (on and 0xFFFFFF90 or P.muted)
      local px, py
      for s = 0, steps do
        local f = s / steps
        local g = one.gain(pass == 2 and f or 1 - f)
        local qx, qy = x + pad + f * (w - 2 * pad), y + h - pad - g * (h - 2 * pad)
        if px then ImGui.DrawList_AddLine(dl, px, py, qx, qy, col, 1.3) end
        px, py = qx, qy
      end
    end
  end
  return current
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local ORDERS = {
  { value = true,  label = 'Shuffle',  tip = 'Random order, each item once.' },
  { value = false, label = 'Sequence', tip = 'The items keep their order.' },
}
local MODES = {
  { value = 'delay', label = 'Delay',        tip = 'Time from an item to the start of the next.\nFrom its end: the silence between them.' },
  { value = 'rate',  label = 'Trigger rate', tip = 'Time between the same point of two items. They may overlap.' },
  { value = 'xfade', label = 'Crossfade',    tip = 'Overlap between two items, at most half of the shorter one.\nTheir fades are set to match.' },
}
local FROMS = {
  delay = {
    { value = 'start', label = 'Start',       tip = 'From the start of an item to the start of the next.' },
    { value = 'end',   label = 'End',         tip = 'From the end of an item to the start of the next.' },
    { value = 'snap',  label = 'Snap offset', tip = 'From the snap offset of an item to the snap offset of the next.\nThe items may overlap.' },
  },
  rate = {
    { value = 'start', label = 'Start',       tip = 'From start to start.' },
    { value = 'end',   label = 'End',         tip = 'From end to end.' },
    { value = 'snap',  label = 'Snap offset', tip = 'From snap offset to snap offset.' },
  },
}
local FROM_NAMES = { start = 'Start', ['end'] = 'End', snap = 'Snap offset' }
local SLIDER_MAX = { delay = 600, rate = 600, xfade = 10 }

local function new_seed() return math.floor(r.time_precise() * 1e6) & 0x7FFFFFFF end
local seed = new_seed()
local status = nil

-- The snapshot is taken again when the selection or the items changed outside
-- of this window; the units, when what groups them did too.
local snap, cache = nil, {}
local pending = false -- items moved, their automation not yet

local function current_units()
  if not snap or not still_valid(snap) then
    if snap then revert(snap) end
    snap = take_snapshot()
    pending = false
  end
  local key = tostring(settings.groups) .. tostring(settings.per_track)
  if cache.snap ~= snap or cache.key ~= key then
    cache.snap, cache.key = snap, key
    cache.units, cache.locked = build_units(snap, settings)
  end
  return cache.units, cache.locked
end

-- What a placement depends on: when it changes, the items are placed again.
local function signature()
  local mode = settings.mode
  return table.concat({ tostring(settings.shuffle), mode, settings[mode .. '_time'],
    settings[mode .. '_minus'], settings[mode .. '_plus'], tostring(settings.groups),
    tostring(settings.automation), tostring(settings.per_track), seed,
    mode == 'xfade' and settings.xfade_shape or settings[mode .. '_from'] }, '|')
end

local function drop_preview()
  if snap then revert(snap) end
  pending = false
end

local MAX_LANES = 8
local function preview(lanes)
  local h = 54
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local dl = ImGui.GetWindowDrawList(ctx)
  ImGui.Dummy(ctx, WIDTH, h)
  ImGui.DrawList_AddRectFilled(dl, x, y, x + WIDTH, y + h, P.surface, UI.RADIUS_MD)
  ImGui.DrawList_AddRect(dl, x, y, x + WIDTH, y + h, P.stroke, UI.RADIUS_MD)

  local t0, t1 = math.huge, -math.huge
  for _, lane in ipairs(lanes) do
    for _, u in ipairs(lane) do
      t0, t1 = math.min(t0, u.new), math.max(t1, u.new + u.len)
    end
  end
  if t1 <= t0 then return 0 end

  local pad = 8
  local rows = math.min(#lanes, MAX_LANES)
  local row_h = (h - 2 * pad) / rows
  local k = (WIDTH - 2 * pad) / (t1 - t0)
  for i = 1, rows do
    local top = y + pad + (i - 1) * row_h
    for _, u in ipairs(lanes[i]) do
      local a = x + pad + (u.new - t0) * k
      local b = math.min(x + WIDTH - pad, math.max(a + 1.5, a + u.len * k))
      ImGui.DrawList_AddRectFilled(dl, a, top + 1, b, top + row_h - 1,
                                   (P.accent & 0xFFFFFF00) | 0x70, 2)
      ImGui.DrawList_AddLine(dl, a, top + 1, a, top + row_h - 1, P.accent, 1)
    end
  end
  return t1 - t0
end

local function fmt_len(s)
  if s < 60 then return string.format('%.1f s', s) end
  return string.format('%d min %02d s', s // 60, math.floor(s % 60))
end

local function draw()
  if not ImGui.IsWindowFocused(ctx) then drop_preview() end
  local units, locked = current_units()
  local n = #units
  local before = signature()

  section('Order')
  local order = segments('order', settings.shuffle, ORDERS)
  if order ~= settings.shuffle then settings.shuffle = order; save_settings() end

  section('Transition')
  local mode = segments('mode', settings.mode, MODES)
  if mode ~= settings.mode then settings.mode = mode; save_settings() end
  local span
  if mode == 'xfade' then
    local current = xfade_row()
    ImGui.TextDisabled(ctx, 'Type: ' .. (current or XFADES[1]).label)
    span = 'Overlap'
  else
    local key = mode .. '_from'
    ImGui.TextDisabled(ctx, 'From')
    local from = segments('from', settings[key], FROMS[mode])
    if from ~= settings[key] then settings[key] = from; save_settings() end
    span = FROM_NAMES[from] .. ' to ' .. (mode == 'delay' and from ~= 'snap' and 'start' or FROM_NAMES[from]:lower())
  end
  local hi = SLIDER_MAX[mode]
  time_row('Time', mode .. '_time', hi, 'Base duration of the transition.')
  time_row('Random  -', mode .. '_minus', hi, 'How much shorter it can be, at random.')
  time_row('Random  +', mode .. '_plus', hi, 'How much longer it can be, at random.')
  local base = settings[mode .. '_time']
  ImGui.TextDisabled(ctx, string.format('%s: %.2f to %.2f s', span,
    math.max(0, base - settings[mode .. '_minus']), base + settings[mode .. '_plus']))

  section('Options')
  check('Keep layers', 'groups', 'Sounds stacked on each other stay together\nand play as a single element.')
  ImGui.SameLine(ctx, 0, 12)
  check('Envelopes', 'automation', 'Volume, pan, FX automation... moves along with the sounds,\nonce the mouse is released.')
  ImGui.SameLine(ctx, 0, 12)
  check('Split tracks', 'per_track', 'On: one independent sequence per track.\nOff: a single sequence across all the tracks.')

  units, locked = current_units()
  n = #units
  section('Preview')
  local total = preview(lay_out(units, settings, seed))
  if n == 0 then
    ImGui.TextDisabled(ctx, locked > 0 and 'Only locked items selected' or 'No item selected')
  else
    ImGui.TextDisabled(ctx, string.format('%d element%s, %s%s', n, n > 1 and 's' or '', fmt_len(total),
      locked > 0 and string.format(' (%d locked, left in place)', locked) or ''))
  end

  local can_undo = snap.previewing or r.Undo_CanUndo2(0) == UNDO_LABEL
  local side = 64
  ImGui.BeginDisabled(ctx, not can_undo)
  local undo = button('Undo', side, 30)
  if undo then
    if snap.previewing then drop_preview() else r.Undo_DoUndo2(0) end
    status = nil
  end
  ImGui.EndDisabled(ctx)
  help('Drops the preview, or undoes the last commit.')
  ImGui.SameLine(ctx, 0, GAP)
  ImGui.BeginDisabled(ctx, n < 2)
  if button('Reroll', side, 30) then seed = new_seed() end
  help('Previews a new random draw.')
  ImGui.SameLine(ctx, 0, GAP)
  local go = button('Commit', WIDTH - 2 * (side + GAP), 30, true)
  ImGui.EndDisabled(ctx)
  help('Keeps the items as previewed. Enter does it too.\nUntil then, clicking elsewhere or closing puts everything back.\nSpace: play / stop.')

  local focused = ImGui.IsWindowFocused(ctx) and not ImGui.IsAnyItemActive(ctx)
  if focused and n > 1 and (ImGui.IsKeyPressed(ctx, ImGui.Key_Enter, false)
     or ImGui.IsKeyPressed(ctx, ImGui.Key_KeypadEnter, false)) then
    go = true
  end
  if focused and ImGui.IsKeyPressed(ctx, ImGui.Key_Space, false) then
    r.Main_OnCommand(40044, 0) -- Transport: Play/stop
  end
  if go then
    save_settings()
    place(snap, units, settings, seed)
    commit(snap, units, settings)
    pending = false
    status = string.format('%d committed', n)
  elseif not undo and signature() ~= before and (n > 1 or (n > 0 and snap.envs)) then
    place(snap, units, settings, seed)
    pending = true
    status = nil
  end
  -- the automation follows when the slider is let go
  if pending and not ImGui.IsAnyItemActive(ctx) then
    place_envelopes(snap, units, settings)
    pending = false
  end
  if snap.previewing then ImGui.TextDisabled(ctx, 'Preview: not kept until Commit')
  else ImGui.TextDisabled(ctx, status or '') end

  return focused and ImGui.IsKeyPressed(ctx, ImGui.Key_Escape, false)
end

local function loop()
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

r.atexit(drop_preview)

r.defer(loop)
