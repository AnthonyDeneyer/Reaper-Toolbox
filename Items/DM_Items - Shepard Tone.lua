-- @description Shepard Tone from selected item
-- @version 1.1
-- @author Demute
-- @about
--   Builds a Shepard tone (Shepard-Risset glissando) from the selected audio item.
--   One track per layer, one octave apart. Each layer travels the whole pitch range
--   and starts again at the bottom (or top) while its volume follows a bell curve,
--   so the sound seems to rise (or fall) forever.
--
--   Rate mode: changes the playrate (tape style, pitch and speed together),
--   drawn with stretch markers: one item per layer and per journey.
--   Pitch mode: keeps the speed and glides the pitch with take pitch envelopes.
--
--   Live preview builds the result on temporary tracks and rebuilds it each time
--   a setting is released, so it takes shape in the arrange view. Keep keeps it.
--
--   Requires ReaImGui 0.10.

local r = reaper
local NAME = 'DM_Shepard Tone'
local SECTION = 'DM_ShepardTone'
local PREVIEW_NAME = 'Shepard PREVIEW'
local IMGUI_HELP = 'This script requires ReaImGui 0.10 or newer.\n'
  .. 'Install it with ReaPack (Extensions > ReaPack > Browse packages).'

if not r.ImGui_GetBuiltinPath then
  r.ShowMessageBox(IMGUI_HELP, NAME, 0)
  return
end
local script_dir = debug.getinfo(1, 'S').source:match('^@?(.*[\\/])')
local UI = dofile(script_dir .. '../Lib/DM_UI.lua')
local imgui_ok, ImGui = pcall(UI.imgui, '0.10')
if not imgui_ok then
  r.ShowMessageBox(IMGUI_HELP, NAME, 0)
  return
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local MODE_RATE, MODE_PITCH = 0, 1
local DIR_UP, DIR_DOWN = 0, 1
local MAX_ITEMS = 20000

-- The pitch envelope range set in Preferences > Editing behavior > Envelope display.
local function detect_pitch_range()
  if not r.get_config_var_string then return nil end
  local ok, value = r.get_config_var_string('pitchenvrange')
  local n = ok and tonumber(value)
  if not n then return nil end
  n = math.floor(n) & 0xFF
  if n >= 1 and n <= 96 then return n end
  return nil
end

local DETECTED_RANGE = detect_pitch_range()

local DEFAULTS = {
  mode = MODE_RATE, direction = DIR_UP,
  layers = 6, center = 0, cycle = 4, duration = 24,
  markers = 4, xfade = 15, pitch_range = DETECTED_RANGE or 3,
  seamless = true, loop = false, random_offset = true, mute_source = true, at_cursor = false,
  time_sel = false,
  live = true,
}

local s = {}
for key, default in pairs(DEFAULTS) do
  local stored = r.GetExtState(SECTION, key)
  if type(default) == 'boolean' then
    if stored == '' then s[key] = default else s[key] = stored == 'true' end
  else
    s[key] = tonumber(stored) or default
  end
end
if DETECTED_RANGE then s.pitch_range = DETECTED_RANGE end

local function save_settings()
  for key in pairs(DEFAULTS) do r.SetExtState(SECTION, key, tostring(s[key]), true) end
end

---------------------------------------------------------------------------
-- Source
---------------------------------------------------------------------------

local function read_source(item)
  if not item or not r.ValidatePtr2(0, item, 'MediaItem*') then return nil, 'Select an audio item.' end
  local take = r.GetActiveTake(item)
  if not take or r.TakeIsMIDI(take) then return nil, 'The selected item must be an audio item.' end
  local src = r.GetMediaItemTake_Source(take)
  local srclen = src and r.GetMediaSourceLength(src) or 0
  if srclen <= 0 then return nil, 'The source of the selected item has no length.' end

  local offs = r.GetMediaItemTakeInfo_Value(take, 'D_STARTOFFS') % srclen
  local _, take_name = r.GetSetMediaItemTakeInfo_String(take, 'P_NAME', '', false)
  return {
    item = item, take = take, track = r.GetMediaItem_Track(item),
    pos = r.GetMediaItemInfo_Value(item, 'D_POSITION'),
    srclen = srclen, offs = offs, usable = srclen - offs,
    take_vol = r.GetMediaItemTakeInfo_Value(take, 'D_VOL'),
    take_pitch = r.GetMediaItemTakeInfo_Value(take, 'D_PITCH'),
    name = take_name,
  }
end

---------------------------------------------------------------------------
-- Shepard maths
--
-- Each layer makes "journeys": it travels the whole range (layers octaves) in
-- layers * cycle seconds, from silence to full volume and back to silence.
-- Journeys restart at silence, so each one can start again from the beginning
-- of the source: the total duration is not limited, only the cycle is.
--
-- Seamless loop: the duration is a whole number of journeys and every journey
-- of a layer reads the same part of the source, so the end joins the start.
---------------------------------------------------------------------------

local function pitch_span()
  local lo = s.center / 12 - s.layers / 2
  return lo, lo + s.layers
end

-- Pitch (octaves from the source) after u octaves of a journey.
local function journey_pitch(u)
  local lo = pitch_span()
  if s.direction == DIR_DOWN then return lo + s.layers - u end
  return lo + u
end

-- Bell curve over the range: silent at both ends, full in the middle.
local function bell(u)
  if u <= 0 or u >= s.layers then return 0 end
  local v = math.sin(math.pi * u / s.layers)
  return v * v
end

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-- Pitch mode: each piece sweeps from -range to +range around its base pitch.
local function pieces_per_octave()
  return math.max(1, math.ceil(12 / (2 * s.pitch_range)))
end

-- Start and length of the time selection, or nil when there is none.
local function time_selection()
  local a, b = r.GetSet_LoopTimeRange2(0, false, false, 0, 0, false)
  if b - a > 0.01 then return a, b - a end
  return nil
end

-- The time selection in use, when the option is on and there is one.
local function used_selection()
  if not s.time_sel then return nil end
  return time_selection()
end

-- Journeys that fit in the time selection with Seamless loop.
local function selection_journeys(len)
  return math.max(1, math.floor(len / (s.layers * s.cycle) + 0.5))
end

-- The cycle actually used: with the time selection and Seamless loop, it is
-- adjusted so the selection holds a whole number of journeys.
local function cycle()
  local _, len = used_selection()
  if len and s.seamless then return len / (selection_journeys(len) * s.layers) end
  return s.cycle
end

local function journey_length() return s.layers * cycle() end

local function effective_duration()
  local _, len = used_selection()
  if len then return len end
  if not s.seamless then return s.duration end
  local j = journey_length()
  return math.max(1, math.floor(s.duration / j + 0.5)) * j
end

-- Rate mode: the playrate over a journey, sampled at each stretch marker
-- (markers per octave) and linear in between, as a stretch marker slope makes it.
-- R[k] is the rate at marker k, S[k] the source read since the journey start.
local function rate_grid()
  local K = s.markers
  local h = cycle() / K
  local n = s.layers * K
  local R, S = {}, { [0] = 0 }
  for k = 0, n do R[k] = 2 ^ journey_pitch(k / K) end
  for k = 1, n do S[k] = S[k - 1] + h * (R[k - 1] + R[k]) / 2 end
  return { h = h, n = n, R = R, S = S }
end

-- Journey time -> marker cell, rate, source read.
local function grid_eval(g, t)
  local k = clamp(math.floor(t / g.h), 0, g.n - 1)
  local x = t - k * g.h
  local ra = g.R[k]
  local accel = (g.R[k + 1] - ra) / g.h
  return k, ra + accel * x, g.S[k] + ra * x + accel * x * x / 2
end

-- Source seconds one journey reads.
local function journey_need()
  if s.mode == MODE_RATE then
    local g = rate_grid()
    return g.S[g.n]
  end
  return journey_length() + 2 * s.xfade / 1000
end

local function max_cycle(src)
  local per_cycle = journey_need() / cycle()
  return math.max(0, src.usable / per_cycle)
end

local function estimate_items()
  local D, J = effective_duration(), journey_length()
  if s.mode == MODE_RATE then return math.floor(s.layers * (D / J + 2)) end
  local dt = cycle() / pieces_per_octave()
  return math.floor(s.layers * (D / dt + 1))
end

-- Where each layer's journeys start reading the source.
local function offset_picker(src)
  local spare = s.loop and src.srclen or math.max(0, src.usable - journey_need())
  return function() return src.offs + (s.random_offset and math.random() * spare or 0) end
end

-- Rate mode: one item per journey, the glide drawn with stretch markers.
local function build_plan_rate(src)
  local T, N, D = cycle(), s.layers, effective_duration()
  local J = N * T
  local pick = offset_picker(src)
  local edge = s.seamless and 0 or 0.005 -- fades where the duration cuts a journey

  local plan = {}
  for i = 0, N - 1 do
    local layer = {}
    local layer_offs = pick()
    local start = -i * T -- layer i is i octaves into its first journey at time 0
    while start < D do
      local ia, ib = math.max(start, 0), math.min(start + J, D)
      if ib - ia > 0.0005 then
        layer[#layer + 1] = {
          journey = start, pos = ia, len = ib - ia,
          offs = s.seamless and layer_offs or pick(),
          fade_in = ia > start and edge or 0,
          fade_out = ib < start + J and edge or 0,
        }
      end
      start = start + J
    end
    plan[i + 1] = layer
  end
  return plan
end

-- Pitch mode: pieces of one octave or less, each gliding with a pitch envelope.
local function build_plan_pitch(src)
  local T, N, D = cycle(), s.layers, effective_duration()
  local S = pieces_per_octave()
  local M = N * S
  local dt = T / S
  local X = math.min(s.xfade / 1000, dt / 2)
  local J = N * T
  local pick = offset_picker(src)
  local edge = s.seamless and 0 or nil

  local plan = {}
  for i = 0, N - 1 do
    local layer = {}
    local layer_offs = pick()
    local start = -i * T - J -- one journey earlier, for the crossfade tail at time 0
    while start < D do
      local offs0 = s.seamless and layer_offs or pick()
      for k = 0, M - 1 do
        local a = start + k * dt
        local b = a + dt
        if b + X > 0 and a < D then
          local ia = math.max(a, 0)
          local ib = math.min(b + X, D)
          local len = ib - ia
          if len > 0.0005 then
            layer[#layer + 1] = {
              journey = start, u0 = k / S, u1 = (k + 1) / S, a = a, b = b,
              pos = ia, len = len, pitch = journey_pitch((k + 0.5) / S),
              offs = offs0 + (ia - start),
              fade_in = (ia > a) and (edge or math.min(0.005, len / 2)) or X,
              fade_out = (ib < b + X) and (edge or math.min(0.01, len / 2)) or X,
            }
          end
        end
      end
      start = start + J
    end
    plan[i + 1] = layer
  end
  return plan
end

local function build_plan(src)
  if s.mode == MODE_RATE then return build_plan_rate(src) end
  return build_plan_pitch(src)
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local STRIP = { VOLENV = true, PANENV = true, MUTEENV = true, PITCHENV = true }

-- The source item chunk without its take envelopes (they are rebuilt).
local function template_chunk(item)
  local _, chunk = r.GetItemStateChunk(item, '', false)
  local out, skip = {}, 0
  for line in chunk:gmatch('[^\r\n]+') do
    if skip > 0 then
      if line:match('^%s*<') then skip = skip + 1
      elseif line:match('^%s*>') then skip = skip - 1 end
    else
      local tag = line:match('^%s*<(%u+)')
      if tag and STRIP[tag] then skip = 1 else out[#out + 1] = line end
    end
  end
  return table.concat(out, '\n')
end

local function fresh_guids(chunk)
  return (chunk:gsub('(\n%s*I?GUID%s+){[^}\n]+}', function(prefix)
    return prefix .. r.genGuid('')
  end))
end

local function final_name(src)
  return 'Shepard - ' .. (src.name ~= '' and src.name or 'item')
end

local function create_tracks(src, parent_name)
  local idx = math.floor(r.GetMediaTrackInfo_Value(src.track, 'IP_TRACKNUMBER'))

  r.InsertTrackAtIndex(idx, true)
  local parent = r.GetTrack(0, idx)
  r.GetSetMediaTrackInfo_String(parent, 'P_NAME', parent_name, true)
  r.SetMediaTrackInfo_Value(parent, 'I_FOLDERDEPTH', 1)
  -- The layers are uncorrelated: their power sums to 3N/8.
  r.SetMediaTrackInfo_Value(parent, 'D_VOL', 1 / math.sqrt(3 * s.layers / 8))

  local tracks = {}
  for i = 1, s.layers do
    r.InsertTrackAtIndex(idx + i, true)
    local track = r.GetTrack(0, idx + i)
    r.GetSetMediaTrackInfo_String(track, 'P_NAME', 'Shepard layer ' .. i, true)
    r.SetMediaTrackInfo_Value(track, 'I_FOLDERDEPTH', i == s.layers and -1 or 0)
    tracks[i] = track
  end
  return parent, tracks
end

-- Rate mode: stretch markers drawing the playrate glide of a journey.
-- Take envelopes do not follow stretch markers: the volume bell stays on the timeline.
local function write_stretch_markers(take, piece, grid)
  r.DeleteTakeStretchMarkers(take, 0, r.GetTakeNumStretchMarkers(take))
  local ja = piece.pos - piece.journey
  local jb = ja + piece.len

  local times = { ja }
  for k = math.floor(ja / grid.h) + 1, grid.n do
    local t = k * grid.h
    if t >= jb - 1e-6 then break end
    if t > ja + 1e-6 then times[#times + 1] = t end
  end
  times[#times + 1] = jb

  for _, t in ipairs(times) do
    local _, _, read = grid_eval(grid, t)
    r.SetTakeStretchMarker(take, -1, t - ja, piece.offs + read)
  end
  -- Slopes only hold once the next marker exists. Linear rate from r1 to r2: (r2 - r1) / (r2 + r1).
  for n = 1, #times - 1 do
    local t, t2 = times[n], times[n + 1]
    local k, r1 = grid_eval(grid, t)
    local r2 = grid.R[k] + (grid.R[k + 1] - grid.R[k]) * (t2 - k * grid.h) / grid.h
    r.SetTakeStretchMarkerSlope(take, n - 1, (r2 - r1) / (r2 + r1))
  end
end

local function write_envelopes(created)
  for _, c in ipairs(created) do
    local piece, take = c.piece, c.take
    local vol = r.GetTakeEnvelopeByName(take, 'Volume')
    local pitch = s.mode == MODE_PITCH and r.GetTakeEnvelopeByName(take, 'Pitch')
    local t_end = piece.pos + piece.len

    if vol then
      r.DeleteEnvelopePointRange(vol, -1, math.huge)
      local mode = r.GetEnvelopeScalingMode(vol)
      local T = cycle()
      local count = math.max(2, math.ceil(piece.len / (T / 16)) + 1)
      for n = 0, count - 1 do
        local t = piece.pos + piece.len * n / (count - 1)
        local u = (t - piece.journey) / T
        r.InsertEnvelopePoint(vol, t - piece.pos, r.ScaleToEnvelopeMode(mode, bell(u)), 0, 0, false, true)
      end
      r.Envelope_SortPoints(vol)
    end

    if pitch then
      r.DeleteEnvelopePointRange(pitch, -1, math.huge)
      local base = 12 * piece.pitch
      local function value_at(t)
        local u = clamp((t - piece.journey) / cycle(), piece.u0, piece.u1)
        return clamp(12 * journey_pitch(u) - base, -s.pitch_range, s.pitch_range)
      end
      local t1 = math.min(piece.b, t_end)
      r.InsertEnvelopePoint(pitch, 0, value_at(piece.pos), 0, 0, false, true)
      r.InsertEnvelopePoint(pitch, t1 - piece.pos, value_at(t1), 0, 0, false, true)
      r.Envelope_SortPoints(pitch)
    end
  end
end

-- Builds the tracks and items. The caller handles undo and UI refresh.
local function build(src, parent_name)
  local plan = build_plan(src)
  local origin = used_selection() or (s.at_cursor and r.GetCursorPosition()) or src.pos
  local template = template_chunk(src.item)
  local parent, tracks = create_tracks(src, parent_name)
  local grid = s.mode == MODE_RATE and rate_grid()
  local created = {}

  for i, layer in ipairs(plan) do
    for _, piece in ipairs(layer) do
      local item = r.AddMediaItemToTrack(tracks[i])
      r.SetItemStateChunk(item, fresh_guids(template), false)
      local take = r.GetActiveTake(item)
      if take then
        r.SetMediaItemInfo_Value(item, 'D_POSITION', origin + piece.pos)
        r.SetMediaItemInfo_Value(item, 'D_LENGTH', piece.len)
        r.SetMediaItemInfo_Value(item, 'D_SNAPOFFSET', 0)
        r.SetMediaItemInfo_Value(item, 'B_MUTE', 0)
        r.SetMediaItemInfo_Value(item, 'B_LOOPSRC', s.loop and 1 or 0)
        r.SetMediaItemInfo_Value(item, 'D_FADEINLEN', piece.fade_in)
        r.SetMediaItemInfo_Value(item, 'D_FADEOUTLEN', piece.fade_out)
        r.SetMediaItemInfo_Value(item, 'D_FADEINLEN_AUTO', -1)
        r.SetMediaItemInfo_Value(item, 'D_FADEOUTLEN_AUTO', -1)

        r.SetMediaItemTakeInfo_Value(take, 'B_PPITCH', 0)
        r.SetMediaItemTakeInfo_Value(take, 'D_PLAYRATE', 1)
        r.SetMediaItemTakeInfo_Value(take, 'D_VOL', src.take_vol)
        if s.mode == MODE_RATE then
          -- The markers hold the source positions, read from the start of the source.
          r.SetMediaItemTakeInfo_Value(take, 'D_STARTOFFS', 0)
          r.SetMediaItemTakeInfo_Value(take, 'D_PITCH', src.take_pitch)
          -- The default 2.5 ms fade at each marker dips the level (-2 dB): heard as a click.
          -- The markers join seamlessly, so no fade is needed.
          r.SetMediaItemTakeInfo_Value(take, 'F_STRETCHFADESIZE', 0)
          write_stretch_markers(take, piece, grid)
        else
          local offs = piece.offs
          if s.loop then offs = offs % src.srclen end
          r.SetMediaItemTakeInfo_Value(take, 'D_STARTOFFS', offs)
          r.SetMediaItemTakeInfo_Value(take, 'D_PITCH', src.take_pitch + 12 * piece.pitch)
        end
        created[#created + 1] = { item = item, take = take, piece = piece }
      end
    end
  end

  r.SelectAllMediaItems(0, false)
  if #created > 0 then
    for _, c in ipairs(created) do r.SetMediaItemSelected(c.item, true) end
    r.Main_OnCommand(40693, 0) -- Take: Toggle take volume envelope
    if s.mode == MODE_PITCH then
      r.Main_OnCommand(41612, 0) -- Take: Toggle take pitch envelope
    end
    write_envelopes(created)
    r.SelectAllMediaItems(0, false)
  end
  r.SetMediaItemSelected(src.item, true)

  return {
    parent = parent, tracks = tracks, count = #created,
    origin = origin, length = effective_duration(),
  }
end

local function delete_built(built)
  for i = #built.tracks, 1, -1 do
    if r.ValidatePtr2(0, built.tracks[i], 'MediaTrack*') then r.DeleteTrack(built.tracks[i]) end
  end
  if r.ValidatePtr2(0, built.parent, 'MediaTrack*') then r.DeleteTrack(built.parent) end
end

local function refresh()
  r.UpdateArrange()
  r.TrackList_AdjustWindows(false)
end

---------------------------------------------------------------------------
-- Live preview: the result is built on temporary tracks and rebuilt each time
-- a setting is released, so it can be seen taking shape in the arrange view.
-- No undo point is made for it: Keep makes the only one, Cancel removes it.
---------------------------------------------------------------------------

local preview = nil
local status = ''

local function new_seed() return math.random(1, 2147483646) end

local function rebuild_preview()
  local src = read_source(preview.src_item)
  if not src then return end
  r.PreventUIRefresh(1)
  if preview.built then delete_built(preview.built) end
  r.SetMediaItemInfo_Value(src.item, 'B_MUTE', s.mute_source and 1 or preview.mute)
  math.randomseed(preview.seed)
  preview.built = build(src, PREVIEW_NAME)
  r.PreventUIRefresh(-1)
  refresh()
  local b = preview.built
  status = ('Preview: %d items, %.2f s'):format(b.count, b.length)
end

local function start_preview(src)
  preview = { src_item = src.item, mute = r.GetMediaItemInfo_Value(src.item, 'B_MUTE'), seed = new_seed() }
  rebuild_preview()
end

-- keep: the preview tracks become the result.
local function stop_preview(keep)
  if not preview then return end
  r.PreventUIRefresh(1)
  if not keep and preview.built then delete_built(preview.built) end
  if r.ValidatePtr2(0, preview.src_item, 'MediaItem*') then
    local mute = (keep and s.mute_source) and 1 or preview.mute
    r.SetMediaItemInfo_Value(preview.src_item, 'B_MUTE', mute)
  end
  r.PreventUIRefresh(-1)
  refresh()
  preview = nil
end

-- Whether an item sits on the preview tracks (clicking those does not change the source).
local function on_preview_track(item)
  if not preview or not preview.built then return false end
  local track = r.GetMediaItem_Track(item)
  if track == preview.built.parent then return true end
  for _, t in ipairs(preview.built.tracks) do
    if t == track then return true end
  end
  return false
end

-- Keep rebuilds the preview inside an undo block, with the same random seed so the
-- result is identical: changes made without an undo block cannot be undone reliably.
local function create(src)
  save_settings()
  local seed = preview and preview.seed or new_seed()
  stop_preview(false)
  r.Undo_BeginBlock()
  r.PreventUIRefresh(1)
  math.randomseed(seed)
  local built = build(src, final_name(src))
  if s.mute_source then r.SetMediaItemInfo_Value(src.item, 'B_MUTE', 1) end
  r.PreventUIRefresh(-1)
  refresh()
  r.Undo_EndBlock(NAME .. ': create', -1)
  status = ('Created %d items.'):format(built.count)
end

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------

local ctx = ImGui.CreateContext(NAME)
local RED, ORANGE, GREY, GREEN = 0xFF6060FF, 0xFFB040FF, 0x999999FF, 0x60D060FF
local LABEL_W, FIELD_W = 150, 220
local dirty = false -- a setting was released: rebuild the preview

local function label(text, help)
  ImGui.AlignTextToFramePadding(ctx)
  ImGui.Text(ctx, text)
  if help and ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, help) end
  ImGui.SameLine(ctx, LABEL_W)
  ImGui.SetNextItemWidth(ctx, FIELD_W)
end

-- Sliders rebuild the preview when released, not while dragged.
local function released()
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then dirty = true end
end

local function slider_double(key, text, min, max, fmt, help, flags)
  label(text, help)
  local changed, v = ImGui.SliderDouble(ctx, '##' .. key, s[key], min, max, fmt, flags or 0)
  if changed then s[key] = v end
  released()
end

local function slider_int(key, text, min, max, help, fmt)
  label(text, help)
  local changed, v = ImGui.SliderInt(ctx, '##' .. key, s[key], min, max, fmt or '%d')
  if changed then s[key] = v end
  released()
end

local function combo(key, text, items, help)
  label(text, help)
  local changed, v = ImGui.Combo(ctx, '##' .. key, s[key], items)
  if changed then s[key] = v; dirty = true end
end

local function checkbox(key, text, help)
  local changed, v = ImGui.Checkbox(ctx, text, s[key])
  if changed then s[key] = v; dirty = true end
  if help and ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, help) end
end

local last_selected = nil -- the selected item seen last frame
local last_ts = nil -- the time selection seen last frame
local ts_pending = nil -- when the time selection last changed, until the preview follows
local TS_SETTLE = 0.3

local function draw()
  -- The source is the selected item; selecting a preview item keeps the current one.
  local selected = r.GetSelectedMediaItem(0, 0)
  if selected and on_preview_track(selected) then selected = preview.src_item end
  local selection_changed = selected ~= last_selected
  last_selected = selected

  -- A new time selection rebuilds the preview once it has stopped moving.
  local ts_start, ts_len = time_selection()
  local ts_key = ts_start and ('%.6f:%.6f'):format(ts_start, ts_len) or ''
  local now = r.time_precise()
  if ts_key ~= last_ts then
    if last_ts ~= nil then ts_pending = now end
    last_ts = ts_key
  end
  if ts_pending and now - ts_pending > TS_SETTLE then
    ts_pending = nil
    if s.time_sel then dirty = true end
  end

  if preview and selected and selected ~= preview.src_item and read_source(selected) then
    stop_preview(false) -- another audio item was selected: preview that one instead
  end
  if preview and not read_source(preview.src_item) then stop_preview(false) end

  local src, err
  if preview then
    src, err = read_source(preview.src_item)
  else
    src, err = read_source(selected)
  end

  ImGui.SeparatorText(ctx, 'Source')
  if src then
    ImGui.Text(ctx, src.name ~= '' and src.name or '(unnamed take)')
    ImGui.TextColored(ctx, GREY, ('Source %.2f s, usable from item offset: %.2f s'):format(src.srclen, src.usable))
  else
    ImGui.TextColored(ctx, ORANGE, err)
  end

  ImGui.SeparatorText(ctx, 'Shepard')
  combo('mode', 'Mode', 'Rate (tape, stretch markers)\0Pitch shift (envelope)\0',
    'Rate: speed and pitch change together, like a tape, drawn with stretch markers.\n'
    .. 'Pitch: speed stays the same, pitch glides smoothly with a take pitch envelope.')
  combo('direction', 'Direction', 'Rising\0Falling\0')
  slider_int('layers', 'Layers (octaves)', 2, 10,
    'One track per layer, one octave apart. The range covers this many octaves.')
  slider_double('center', 'Center pitch', -24, 24, '%.1f st',
    'Pitch at the middle of the range (loudest point), relative to the source.')
  slider_double('cycle', 'Cycle (s / octave)', 0.25, 60, '%.2f s',
    'Time for a layer to climb one octave. Shorter = faster glissando.',
    ImGui.SliderFlags_Logarithmic)
  local sel_start, sel_len = used_selection()
  ImGui.BeginDisabled(ctx, sel_len ~= nil)
  slider_double('duration', 'Total duration', 1, 900, '%.1f s',
    'With Seamless loop, rounded to a whole number of journeys (layers x cycle).',
    ImGui.SliderFlags_Logarithmic)
  ImGui.EndDisabled(ctx)
  if sel_len then
    ImGui.TextColored(ctx, GREY, ('Time selection: %.2f s from %s'):format(sel_len, r.format_timestr(sel_start, '')))
    if s.seamless then
      ImGui.TextColored(ctx, GREY, ('Cycle adjusted to %.2f s: %d journey(s) of %.2f s')
        :format(cycle(), selection_journeys(sel_len), journey_length()))
    end
  elseif s.time_sel then
    ImGui.TextColored(ctx, ORANGE, 'No time selection: using duration and start below.')
  elseif s.seamless then
    local j = journey_length()
    ImGui.TextColored(ctx, GREY, ('Loop length: %.2f s (%d x %.2f s)')
      :format(effective_duration(), math.floor(effective_duration() / j + 0.5), j))
  end

  if s.mode == MODE_RATE then
    slider_int('markers', 'Markers / octave', 1, 16,
      'Stretch markers per octave. The rate glides linearly between them:\n'
      .. 'more markers follow the exponential curve more closely (4 is plenty).')
  else
    slider_int('pitch_range', 'Pitch env range', 1, 48,
      'Must match Preferences > Editing behavior > Envelope display > Pitch envelope range.\n'
      .. 'Each pitch piece sweeps within +/- this range.', '%d st')
    if not DETECTED_RANGE then
      ImGui.TextColored(ctx, ORANGE, 'Could not read the preference: check it matches.')
    end
    slider_double('xfade', 'Crossfade', 1, 100, '%.0f ms', 'Crossfade between consecutive pieces.')
  end

  ImGui.SeparatorText(ctx, 'Options')
  checkbox('seamless', 'Seamless loop',
    'The end joins the start without a gap: the result can be looped.\n'
    .. 'Duration is rounded to whole journeys and each layer reuses the same part of the source.')
  checkbox('loop', 'Loop source',
    'Lets the pieces wrap around the source: no limit on the cycle, but the loop point may be heard.')
  checkbox('random_offset', 'Random start offset',
    'Each layer (each journey without Seamless loop) starts at a random place in the source.')
  if preview and s.random_offset then
    ImGui.SameLine(ctx)
    if ImGui.SmallButton(ctx, 'Re-roll') then preview.seed = new_seed(); dirty = true end
  end
  checkbox('mute_source', 'Mute source item')
  checkbox('time_sel', 'Fill the time selection',
    'Starts at the time selection and lasts its length.\n'
    .. 'With Seamless loop, the cycle is adjusted so the selection holds whole journeys.')
  ImGui.BeginDisabled(ctx, sel_len ~= nil)
  checkbox('at_cursor', 'Start at edit cursor (instead of item position)')
  ImGui.EndDisabled(ctx)

  ImGui.SeparatorText(ctx, 'Info')
  local lo, hi = pitch_span()
  if s.mode == MODE_RATE then
    ImGui.Text(ctx, ('Playrate range: x%.3f to x%.2f'):format(2 ^ lo, 2 ^ hi))
    if 2 ^ hi > 8 then ImGui.TextColored(ctx, ORANGE, 'Very high playrates: lower Center or Layers.') end
  else
    ImGui.Text(ctx, ('Pitch range: %+.1f to %+.1f st'):format(12 * lo, 12 * hi))
  end

  local valid = src ~= nil
  if src then
    local need = journey_need()
    ImGui.Text(ctx, ('One journey (%d octaves) reads %.2f s of source'):format(s.layers, need))
    if not s.loop then
      local maxc = max_cycle(src)
      local too_long = cycle() > maxc
      ImGui.TextColored(ctx, too_long and RED or GREY, ('Max cycle with this source: %.2f s / octave'):format(maxc))
      if too_long then
        valid = false
        if maxc > 0.01 then
          if ImGui.Button(ctx, 'Set cycle to max') then
            s.cycle = math.floor(maxc * 100) / 100
            dirty = true
          end
          ImGui.SameLine(ctx)
        end
        ImGui.TextColored(ctx, RED, 'Source too short: shorten cycle or enable Loop source.')
      end
    end
  end
  local count = estimate_items()
  if count > MAX_ITEMS then valid = false end
  ImGui.TextColored(ctx, count > MAX_ITEMS and RED or count > 5000 and ORANGE or GREY,
    ('About %d items%s'):format(count, count > MAX_ITEMS and ' (too many)' or ''))

  ImGui.Spacing(ctx)
  local changed_live, live = ImGui.Checkbox(ctx, 'Live preview', s.live)
  if ImGui.IsItemHovered(ctx) then
    ImGui.SetTooltip(ctx, 'Builds the result on temporary tracks and rebuilds it each time a setting is released.')
  end
  if changed_live then
    s.live = live
    if live then dirty = true else stop_preview(false); status = '' end
  end

  local avail = ImGui.GetContentRegionAvail(ctx)
  local half = (avail - 8) / 2
  if preview then
    if ImGui.Button(ctx, 'Keep', half, 30) then create(src); dirty = false end
    ImGui.SameLine(ctx)
    if ImGui.Button(ctx, 'Cancel', half, 30) then stop_preview(false); status = ''; dirty = false end
    ImGui.TextColored(ctx, GREEN, 'Preview: settings apply when a slider is released.')
  else
    ImGui.BeginDisabled(ctx, not valid)
    if ImGui.Button(ctx, 'Create', -1, 30) then create(src); dirty = false end
    ImGui.EndDisabled(ctx)
  end
  if status ~= '' then ImGui.TextColored(ctx, GREY, status) end

  -- Live: a new preview starts when the source changes or a setting is released.
  if s.live and src and (dirty or (selection_changed and not preview)) then
    if not valid then
      status = 'Preview not updated: settings are not valid.'
    elseif preview then
      rebuild_preview()
    else
      start_preview(src)
    end
  end
  dirty = false
end

local function loop()
  ImGui.SetNextWindowSize(ctx, 420, 0, ImGui.Cond_FirstUseEver)
  local visible, open = ImGui.Begin(ctx, NAME, true, ImGui.WindowFlags_AlwaysAutoResize)
  if visible then
    draw()
    ImGui.End(ctx)
  end
  if open then r.defer(loop) end
end

r.atexit(function()
  stop_preview(false)
  save_settings()
end)
math.randomseed(math.floor(r.time_precise() * 1000) % 2147483647)
r.defer(loop)
