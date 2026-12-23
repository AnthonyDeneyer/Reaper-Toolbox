-- @description Items - Randomize enveloppe (LFO / Random on take envelopes)
-- @version 1.8
-- @changelog
--   Random: Phase shifts the pattern in time, wrapping around the item.
--   Random: a New seed button draws a new pattern without touching the other settings.
--   Random: Baseline stays the middle of the pattern when Amplitude goes past the envelope limits.
--   Commit: changes are kept only once committed; closing the tool undoes the others.
--   Loop: the last point joins the first, for items played in a loop.
-- @author Demute
-- @about
--   Writes an LFO or a random pattern on the take envelopes (volume, pan, pitch and
--   existing plugin envelopes) of the selected items, each with its own settings.
--   Requires ReaImGui 0.10.
--   Take envelopes do not support automation items, so the result is written as points.
--   Changes are only kept once committed: closing the tool undoes the ones made since
--   the last Commit.

local r = reaper
local NAME = 'DM_Items - Randomize enveloppe'
local SECTION = 'DM_ItemsRandomizeEnveloppe'
local IMGUI_HELP = 'This script requires ReaImGui 0.10 or newer.\n'
  .. 'Install it with ReaPack (Extensions > ReaPack > Browse packages).'

if not r.ImGui_GetBuiltinPath then
  r.ShowMessageBox(IMGUI_HELP, NAME, 0)
  return
end
package.path = r.ImGui_GetBuiltinPath() .. '/?.lua'
local imgui_ok, ImGui = pcall(function() return require('imgui')('0.10') end)
if not imgui_ok then
  r.ShowMessageBox(IMGUI_HELP, NAME, 0)
  return
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local SHAPE_NONE, SHAPE_SINE, SHAPE_TRIANGLE, SHAPE_SAW, SHAPE_SQUARE, SHAPE_RANDOM = 0, 1, 2, 3, 4, 5
local DIRECTION_POSITIVE, DIRECTION_NEGATIVE = 1, 2 -- 0 is bidirectional

-- The settings each envelope owns.
local DEFAULTS = {
  range_volume = 6, range_pitch = 2,
  baseline = 0, amplitude = 100, loop = 0,
  -- LFO
  shape = SHAPE_SINE, phase = 0, amp_skew = 0, pulse_width = 50,
  cycles = 1, freq_skew = 0, tilt = 0,
  -- Random
  points = 8, time_random = 0, point_shape = 0, direction = 0, chaos = 50, seed = 1,
}

-- Native actions acting on the active take of the selected items.
local NATIVE = {
  { name = 'Volume', action = 40693 },
  { name = 'Pan',    action = 40694 },
  { name = 'Pitch',  action = 41612 },
}
local NATIVE_BY_NAME = {}
for _, def in ipairs(NATIVE) do NATIVE_BY_NAME[def.name] = def end

local settings = {} -- envelope name -> its settings

local function settings_of(name)
  local s = settings[name]
  if not s then
    s = {}
    for key, default in pairs(DEFAULTS) do s[key] = default end
    settings[name] = s
  end
  return s
end

for _, def in ipairs(NATIVE) do
  local s = settings_of(def.name)
  for key in pairs(DEFAULTS) do
    s[key] = tonumber(r.GetExtState(SECTION, def.name .. '.' .. key)) or s[key]
  end
end

local live = r.GetExtState(SECTION, 'live') ~= 'false'

-- The envelopes selected in the list; `primary` is the one whose settings are shown.
local primary = r.GetExtState(SECTION, 'current')
if primary == '' then primary = NATIVE[1].name end
local selection = { [primary] = true }

-- Plugin envelope settings last for the session; only the native ones are kept.
local function save_settings()
  for _, def in ipairs(NATIVE) do
    local s = settings_of(def.name)
    for key in pairs(DEFAULTS) do
      r.SetExtState(SECTION, def.name .. '.' .. key, tostring(s[key]), true)
    end
  end
  r.SetExtState(SECTION, 'live', tostring(live), true)
  r.SetExtState(SECTION, 'current', primary, true)
end

---------------------------------------------------------------------------
-- Envelope access
---------------------------------------------------------------------------

local function selected_takes()
  local list = {}
  for i = 0, r.CountSelectedMediaItems(0) - 1 do
    local item = r.GetSelectedMediaItem(0, i)
    local take = r.GetActiveTake(item)
    if take then list[#list + 1] = { item = item, take = take } end
  end
  return list
end

local function envelope_missing(list, def)
  for _, e in ipairs(list) do
    if not r.GetTakeEnvelopeByName(e.take, def.name) then return true end
  end
  return false
end

---------------------------------------------------------------------------
-- Uncommitted changes: each envelope and stored setting is remembered as it was before
-- its first change since the last Commit, so closing the tool can put it back.
---------------------------------------------------------------------------

local PROJECT = r.EnumProjects(-1)
local pending_envs = {}    -- envelope -> { take, chunk } (chunk nil: the tool created it)
local pending_ext = {}     -- take -> { key -> value before }
local pending_count = 0

local function remember_envelope(take, env, created)
  if not env or pending_envs[env] then return end
  local chunk = nil
  if not created then _, chunk = r.GetEnvelopeStateChunk(env, '', false) end
  pending_envs[env] = { take = take, chunk = chunk }
  pending_count = pending_count + 1
end

local function remember_take_setting(take, key)
  local before = pending_ext[take]
  if not before then before = {}; pending_ext[take] = before end
  if before[key] == nil then
    local _, value = r.GetSetMediaItemTakeInfo_String(take, key, '', false)
    before[key] = value
  end
end

local function commit_changes()
  pending_envs, pending_ext, pending_count = {}, {}, 0
end

local function take_alive(take)
  return r.ValidatePtr2(PROJECT, take, 'MediaItem_Take*')
end

local function envelope_of_take(take, env)
  for i = 0, r.CountTakeEnvelopes(take) - 1 do
    if r.GetTakeEnvelope(take, i) == env then return true end
  end
  return false
end

-- Puts back every envelope and setting changed since the last Commit.
local function revert_changes()
  if pending_count == 0 and not next(pending_ext) then return end
  if not r.ValidatePtr(PROJECT, 'ReaProject*') then return end
  r.Undo_BeginBlock2(PROJECT)
  r.PreventUIRefresh(1)
  for env, before in pairs(pending_envs) do
    if take_alive(before.take) and envelope_of_take(before.take, env) then
      if before.chunk then
        r.SetEnvelopeStateChunk(env, before.chunk, false)
      else
        -- An envelope the tool created: emptied and turned off, as if it was never there.
        r.DeleteEnvelopePointRangeEx(env, -1, -1e9, 1e9)
        r.GetSetEnvelopeInfo_String(env, 'ACTIVE', '0', true)
        r.GetSetEnvelopeInfo_String(env, 'VISIBLE', '0', true)
      end
    end
  end
  for take, keys in pairs(pending_ext) do
    if take_alive(take) then
      for key, value in pairs(keys) do r.GetSetMediaItemTakeInfo_String(take, key, value, true) end
    end
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  r.Undo_EndBlock2(PROJECT, NAME .. ': undo uncommitted changes', -1)
  commit_changes()
end

-- Creates the missing envelopes one item at a time, because the actions toggle
-- the envelope on every selected item.
local function create_missing_envelopes(list, def)
  local all = {}
  for i = 0, r.CountSelectedMediaItems(0) - 1 do all[#all + 1] = r.GetSelectedMediaItem(0, i) end
  for _, item in ipairs(all) do r.SetMediaItemSelected(item, false) end

  for _, e in ipairs(list) do
    if not r.GetTakeEnvelopeByName(e.take, def.name) then
      r.SetMediaItemSelected(e.item, true)
      r.Main_OnCommand(def.action, 0)
      r.SetMediaItemSelected(e.item, false)
      remember_envelope(e.take, r.GetTakeEnvelopeByName(e.take, def.name), true)
    end
  end

  for _, item in ipairs(all) do r.SetMediaItemSelected(item, true) end
end

local function set_envelope_enabled(env, enabled)
  local value = enabled and '1' or '0'
  r.GetSetEnvelopeInfo_String(env, 'ACTIVE', value, true)
  r.GetSetEnvelopeInfo_String(env, 'VISIBLE', value, true)
end

-- Converts a normalized value (-1..1) to the units of a native envelope.
local function native_value(def, env, v, s)
  if def.name == 'Volume' then
    local amp = math.min(10 ^ (v * s.range_volume / 20), 2) -- take volume tops out at +6 dB
    return r.ScaleToEnvelopeMode(r.GetEnvelopeScalingMode(env), amp)
  elseif def.name == 'Pan' then
    return v
  end
  return v * s.range_pitch -- semitones
end

-- Plugin envelopes already present on a take: { env, name, fx, param }.
local function take_fx_envelopes(take)
  local list = {}
  for i = 0, r.CountTakeEnvelopes(take) - 1 do
    local env = r.GetTakeEnvelope(take, i)
    local _, fx, param = r.Envelope_GetParentTake(env)
    if fx and fx >= 0 and param >= 0 then
      local _, name = r.GetEnvelopeName(env)
      list[#list + 1] = { env = env, name = name, fx = fx, param = param }
    end
  end
  return list
end

-- What the selected items hold, refreshed a few times per second.
local fx_names = {}
local native_shown = {} -- native envelope name -> shown on at least one selected item
local next_scan = 0

local function scan_selection()
  local now = r.time_precise()
  if now < next_scan then return end
  next_scan = now + 0.25

  local seen, names, shown = {}, {}, {}
  for _, e in ipairs(selected_takes()) do
    for _, target in ipairs(take_fx_envelopes(e.take)) do
      if not seen[target.name] then
        seen[target.name] = true
        names[#names + 1] = target.name
      end
    end
    for _, def in ipairs(NATIVE) do
      local env = r.GetTakeEnvelopeByName(e.take, def.name)
      if env then
        local _, visible = r.GetSetEnvelopeInfo_String(env, 'VISIBLE', '', false)
        if visible == '1' then shown[def.name] = true end
      end
    end
  end
  table.sort(names)
  fx_names, native_shown = names, shown
end

-- The envelopes called `name` on a take, with their value conversion.
local function take_targets(take, name, s)
  local def = NATIVE_BY_NAME[name]
  if def then
    local env = r.GetTakeEnvelopeByName(take, name)
    if not env then return {} end
    return { {
      env = env, name = name,
      convert = function(v) return native_value(def, env, v, s) end,
    } }
  end

  local targets = {}
  for _, target in ipairs(take_fx_envelopes(take)) do
    if target.name == name then
      local _, min, max = r.TakeFX_GetParam(take, target.fx, target.param)
      target.convert = function(v) return (min + max) / 2 + v * (max - min) / 2 end
      targets[#targets + 1] = target
    end
  end
  return targets
end

---------------------------------------------------------------------------
-- Point generation: every generator returns a list of { x (0..1), v (-1..1) }
---------------------------------------------------------------------------

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function lfo_wave(shape, q)
  if shape == SHAPE_SINE then return math.sin(2 * math.pi * q) end
  if shape == SHAPE_TRIANGLE then
    if q < 0.25 then return 4 * q end
    if q < 0.75 then return 2 - 4 * q end
    return 4 * q - 4
  end
  if shape == SHAPE_SAW then return 2 * q - 1 end
  if shape == SHAPE_SQUARE then return q < 0.5 and 1 or -1 end
  return 0
end

-- Vertical edges of each wave, as positions within a cycle.
local WAVE_EDGES = {
  [SHAPE_SAW] = { [0] = true },
  [SHAPE_SQUARE] = { [0] = true, [0.5] = true },
}

local function generate_lfo(s, length)
  local baseline, amplitude = s.baseline / 100, s.amplitude / 100
  local amp_skew, tilt = s.amp_skew / 100, s.tilt / 100
  local width = clamp(s.pulse_width / 100, 0.01, 0.99)
  local loop = s.loop ~= 0
  -- A loop needs whole cycles so the wave ends where it starts.
  local cycles = loop and math.max(math.floor(s.cycles + 0.5), 1) or math.max(s.cycles, 0.001)
  local warp = 2 ^ (s.freq_skew / 50) -- exponent applied to time; keeps the number of cycles

  local function value(x, wave)
    local gain = amp_skew >= 0 and (1 - amp_skew + amp_skew * x) or (1 + amp_skew * x)
    return clamp(baseline + amplitude * gain * wave + tilt * (2 * x - 1), -1, 1)
  end

  -- Pulse width moves the middle of the cycle.
  local function warp_phase(raw)
    if raw < width then return 0.5 * raw / width end
    return 0.5 + 0.5 * (raw - width) / (1 - width)
  end
  local function unwarp_phase(q)
    if q < 0.5 then return 2 * q * width end
    return width + (q - 0.5) * 2 * (1 - width)
  end

  local function wave_at(x, from_left)
    local total = cycles * x ^ warp + s.phase
    local q = warp_phase(total - math.floor(total))
    if from_left then q = (q - 1e-9) % 1 end
    return lfo_wave(s.shape, q)
  end

  local points = { { x = 0, v = value(0, wave_at(0)) } }
  if s.shape ~= SHAPE_NONE then
    -- Straight segments only need their corners; anything that bends them needs more points.
    local straight = s.amp_skew == 0 and s.tilt == 0 and s.freq_skew == 0
      and math.abs(s.baseline) + math.abs(s.amplitude) <= 100
    local steps = s.shape == SHAPE_SINE and 32 or 16
    if straight then
      if s.shape == SHAPE_TRIANGLE then steps = 4
      elseif s.shape ~= SHAPE_SINE then steps = 2 end
    end

    local edges = WAVE_EDGES[s.shape] or {}
    local edge_x = 0.0005 / math.max(length, 0.001) -- 0.5 ms ramp, avoids clicks on vertical edges
    local first, last = s.phase, s.phase + cycles

    for k = math.floor(first), math.ceil(last) do
      for j = 0, steps - 1 do
        local q = j / steps
        local total = k + unwarp_phase(q)
        if total > first and total < last then
          local x = ((total - s.phase) / cycles) ^ (1 / warp)
          if edges[q] and x - edge_x > 0 then
            points[#points + 1] = { x = x - edge_x, v = value(x - edge_x, lfo_wave(s.shape, (q - 1e-9) % 1)) }
          end
          points[#points + 1] = { x = x, v = value(x, lfo_wave(s.shape, q)) }
        end
      end
    end
  end
  if not loop then
    points[#points + 1] = { x = 1, v = value(1, wave_at(1, true)) }
    return points
  end

  -- The wave starts its next cycle at the end: a vertical edge there gets its ramp.
  local edge_x = 0.0005 / math.max(length, 0.001)
  local end_left, end_right = wave_at(1, true), wave_at(1)
  if s.shape ~= SHAPE_NONE and math.abs(end_left - end_right) > 1e-6 then
    points[#points + 1] = { x = 1 - edge_x, v = value(1 - edge_x, end_left) }
  end
  points[#points + 1] = { x = 1, v = value(1, end_right) }
  -- Tilt and Amp skew move the end away from the start: a ramp brings it back.
  local gap = points[1].v - points[#points].v
  for _, point in ipairs(points) do point.v = clamp(point.v + gap * point.x, -1, 1) end
  points[#points].v = points[1].v
  return points
end

local function hash(text)
  local h = 5381
  for i = 1, #text do h = (h * 33 + text:byte(i)) & 0x7fffffff end
  return h
end

-- The random offset (-1..1, multiplied by Amplitude) stays on the side Direction allows.
local VOLUME_MAX_DB = 20 * math.log(2, 10) -- take volume tops out at an amplitude of 2

local function random_offset_limits(s)
  local low, high = -1, 1
  if s.direction == DIRECTION_POSITIVE then low = 0 end
  if s.direction == DIRECTION_NEGATIVE then high = 0 end
  return low, high
end

-- Turns an offset into a value around the Baseline. When Amplitude reaches past the top or
-- the bottom of the envelope, that side alone is squeezed into the room it has: the
-- Baseline stays the middle of the pattern, and points do not pile up flat at the limits.
local function random_value_mapper(s, env_name)
  local baseline, amplitude = s.baseline / 100, s.amplitude / 100
  local v_max = env_name == 'Volume' and math.min(1, VOLUME_MAX_DB / s.range_volume) or 1
  local reach = math.abs(amplitude)
  local up, down = 1, 1
  if reach > 0 then
    up = clamp((v_max - baseline) / reach, 0, 1)
    down = clamp((baseline + 1) / reach, 0, 1)
  end
  return function(offset)
    local d = amplitude * offset
    return clamp(baseline + d * (d >= 0 and up or down), -1, v_max)
  end
end

-- Shifts a pattern by `phase` (0..1) and wraps it around: what leaves the start comes back
-- at the end. A pattern that does not loop jumps back to its start through a short ramp.
local function shift_pattern(points, phase, square, edge_x)
  local count = #points
  local cycle = {}
  for i = 1, count - 1 do cycle[i] = { x = points[i].x, v = points[i].v } end
  local last, first = points[count], points[1]
  if math.abs(last.v - first.v) > 1e-9 then cycle[#cycle + 1] = { x = 1 - edge_x, v = last.v } end

  -- The value at a position of the pattern, between the points around it.
  local function value_at(t)
    for i = 1, #cycle do
      local a = cycle[i]
      local b = cycle[i + 1] or { x = 1 + cycle[1].x, v = cycle[1].v }
      if t >= a.x and t < b.x then
        if square then return a.v end
        return a.v + (b.v - a.v) * (t - a.x) / (b.x - a.x)
      end
    end
    return cycle[1].v
  end

  local start_v = value_at(phase)
  local shifted = { { x = 0, v = start_v } }
  for _, point in ipairs(cycle) do
    local x = (point.x - phase) % 1
    if x > 1e-9 and x < 1 - 1e-9 then shifted[#shifted + 1] = { x = x, v = point.v } end
  end
  table.sort(shifted, function(a, b) return a.x < b.x end)
  shifted[#shifted + 1] = { x = 1, v = start_v }
  return shifted
end

-- The pattern only depends on the seed, the take and the envelope: moving a slider
-- reshapes the same pattern, and each item and envelope gets its own.
local function generate_random(s, take, env_name, length)
  local _, guid = r.GetSetMediaItemTakeInfo_String(take, 'GUID', '', false)
  math.randomseed((hash(guid .. env_name) + math.floor(s.seed)) & 0x7fffffff)

  local to_value = random_value_mapper(s, env_name)
  local jitter = s.time_random / 100
  local count = math.max(math.floor(s.points), 2)
  local low, high = random_offset_limits(s)
  local span = high - low
  local offset -- the previous point's; the first one can land anywhere
  local points = {}
  for i = 0, count - 1 do
    -- Draw every value on every point so the pattern stays the same when a setting changes.
    local rand_x, rand_v, rand_side = math.random(), math.random(), math.random()
    local x = i / (count - 1)
    if i > 0 and i < count - 1 then x = x + (rand_x - 0.5) * jitter / (count - 1) end
    if not offset then
      offset = low + span * rand_v
    else
      -- Chaos sets the jump from the previous point: between half of it and all of it.
      -- At 100 a point is always at least half the range away from the previous one.
      local jump = span * s.chaos / 100 * (0.5 + 0.5 * rand_v)
      local room_up, room_down = high - offset, offset - low
      local go_up = rand_side < 0.5
      if jump > room_up and jump > room_down then
        go_up = room_up >= room_down
      elseif jump > room_up then
        go_up = false
      elseif jump > room_down then
        go_up = true
      end
      offset = clamp(offset + (go_up and jump or -jump), low, high)
    end
    points[#points + 1] = { x = x, v = to_value(offset) }
  end
  if s.loop ~= 0 then points[#points].v = points[1].v end
  local phase = s.phase % 1
  if phase > 0 then
    local edge_x = 0.0005 / math.max(length, 0.001)
    points = shift_pattern(points, phase, math.floor(s.point_shape) == 1, edge_x)
  end
  return points
end

---------------------------------------------------------------------------
-- Writing to the project
---------------------------------------------------------------------------

-- Each take remembers, in the project, the settings of the envelopes written on it.
local SETTING_KEYS = {}
for key in pairs(DEFAULTS) do SETTING_KEYS[#SETTING_KEYS + 1] = key end
table.sort(SETTING_KEYS)

local function serialize_settings(s)
  local parts = {}
  for _, key in ipairs(SETTING_KEYS) do parts[#parts + 1] = key .. '=' .. tostring(s[key]) end
  return table.concat(parts, ';')
end

-- Plugin envelope names can hold any character, so the key is a hash of the name.
local function take_setting_key(name)
  return 'P_EXT:DM_RandomizeEnveloppe_' .. hash(name)
end

local sync_take = nil -- the first selected take: its settings are the ones shown
local last_seen = {}  -- envelope name -> what that take held at the last look
local next_sync = 0

-- Loads the settings of the first selected item when it changes, or when its stored
-- settings change (an undo, for instance). An item without settings keeps the ones shown.
local function sync_settings_from_item(names)
  local item = r.GetSelectedMediaItem(0, 0)
  local take = item and r.GetActiveTake(item) or nil
  local now = r.time_precise()
  if take == sync_take and now < next_sync then return end
  next_sync = now + 0.25
  if take ~= sync_take then
    sync_take = take
    last_seen = {}
  end
  if not take then return end

  for _, name in ipairs(names) do
    local _, stored = r.GetSetMediaItemTakeInfo_String(take, take_setting_key(name), '', false)
    if stored ~= last_seen[name] then
      last_seen[name] = stored
      local s = settings_of(name)
      for key, value in stored:gmatch('([%w_]+)=([^;]+)') do
        if DEFAULTS[key] ~= nil then s[key] = tonumber(value) or s[key] end
      end
    end
  end
end

local function store_settings_on_take(take, name, s)
  local text = serialize_settings(s)
  remember_take_setting(take, take_setting_key(name))
  r.GetSetMediaItemTakeInfo_String(take, take_setting_key(name), text, true)
  if take == sync_take then last_seen[name] = text end
end

-- Replaces the points of an envelope, whether it was just created or already existed.
local function write_envelope(e, target, s)
  local env = target.env
  remember_envelope(e.take, env, false)
  set_envelope_enabled(env, true)

  local length = r.GetMediaItemInfo_Value(e.item, 'D_LENGTH')
  local rate = r.GetMediaItemTakeInfo_Value(e.take, 'D_PLAYRATE')
  local points, point_shape
  if s.shape == SHAPE_RANDOM then
    points, point_shape = generate_random(s, e.take, target.name, length), math.floor(s.point_shape)
  else
    points, point_shape = generate_lfo(s, length), 0
  end

  r.DeleteEnvelopePointRangeEx(env, -1, -1e9, 1e9)
  for _, point in ipairs(points) do
    -- Take envelope time is item time multiplied by the play rate.
    r.InsertEnvelopePointEx(env, -1, point.x * length * rate, target.convert(point.v),
      point_shape, 0, false, true)
  end
  r.Envelope_SortPointsEx(env, -1)
  store_settings_on_take(e.take, target.name, s)
end

-- Writes the named envelopes on the selected items, each with its own settings.
local function apply(names, undo_desc)
  local list = selected_takes()
  if #list == 0 then return end

  local missing = {}
  for _, name in ipairs(names) do
    local def = NATIVE_BY_NAME[name]
    if def and envelope_missing(list, def) then missing[#missing + 1] = def end
  end

  -- Without a block, the creation actions would each add their own undo point during a drag.
  local block = undo_desc or #missing > 0
  if block then r.Undo_BeginBlock() end
  r.PreventUIRefresh(1)

  for _, def in ipairs(missing) do create_missing_envelopes(list, def) end
  for _, e in ipairs(list) do
    for _, name in ipairs(names) do
      local s = settings_of(name)
      for _, target in ipairs(take_targets(e.take, name, s)) do
        write_envelope(e, target, s)
      end
    end
  end

  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  if block then r.Undo_EndBlock(undo_desc or (NAME .. ': create envelopes'), -1) end
  next_scan = 0
end

-- The checkbox of a native envelope: shows it (creating it when needed) or hides it.
-- Its points are kept; a hidden envelope is also inactive.
local function set_native_shown(def, shown)
  local list = selected_takes()
  r.Undo_BeginBlock()
  r.PreventUIRefresh(1)
  if shown then create_missing_envelopes(list, def) end
  for _, e in ipairs(list) do
    local env = r.GetTakeEnvelopeByName(e.take, def.name)
    if env then
      remember_envelope(e.take, env, false)
      set_envelope_enabled(env, shown)
    end
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  r.Undo_EndBlock(NAME .. (shown and ': show ' or ': hide ') .. def.name .. ' envelope', -1)
  next_scan = 0
end

local function remove_envelopes(names)
  r.Undo_BeginBlock()
  r.PreventUIRefresh(1)
  for _, e in ipairs(selected_takes()) do
    for _, name in ipairs(names) do
      for _, target in ipairs(take_targets(e.take, name, settings_of(name))) do
        remember_envelope(e.take, target.env, false)
        r.DeleteEnvelopePointRangeEx(target.env, -1, -1e9, 1e9)
        set_envelope_enabled(target.env, false)
      end
    end
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  r.Undo_EndBlock(NAME .. ': remove envelopes', -1)
  next_scan = 0
end

---------------------------------------------------------------------------
-- Theme: the look of DM-XYZ-Pad (lib/ui/theme.lua, default roles), kept in this file
-- so the script stays standalone.
---------------------------------------------------------------------------

local ctx = ImGui.CreateContext(NAME)

local RADIUS_LG, RADIUS_MD, RADIUS_SM = 10.0, 7.0, 5.0
local FONT_FAMILY, FONT_SIZE = 'Segoe UI', 12
local HOVER_STEP, PRESS_STEP, COMBO_ARROW_STEP = 0.05, -0.05, 0.15

local P = {
  bg = 0x121317FF, surface = 0x191B20FF, raised = 0x20232AFF,
  button = 0x282C34FF, field = 0x2E313EFF,
  stroke = 0x2B2F37FF, stroke_strong = 0x3A3F49FF,
  text = 0xE7E9EEFF, muted = 0x8B919CFF,
  accent = 0x5B8CFFFF, accent_soft = 0x5B8CFF29,
  clear = 0x00000000, white = 0xFFFFFFFF,
}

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
local function hover_of(c) return shade(c, HOVER_STEP) end
local function active_of(c) return shade(c, PRESS_STEP) end
local function with_alpha(c, a) return (c & 0xFFFFFF00) | a end

-- A translucent colour laid over an opaque one, made opaque.
local function over(c, under)
  local a = (c & 0xFF) / 255
  local out = 0xFF
  for shift = 8, 24, 8 do
    local f, u = (c >> shift) & 0xFF, (under >> shift) & 0xFF
    out = out | (math.floor(u + (f - u) * a + 0.5) << shift)
  end
  return out
end

-- The ImGui module raises on a name the installed build lacks.
local function sym(name)
  local ok, value = pcall(function() return ImGui[name] end)
  if ok then return value end
  return nil
end

local COLOURS = {
  { 'Col_WindowBg',          P.bg },
  { 'Col_ChildBg',           P.surface },
  { 'Col_PopupBg',           P.raised },
  { 'Col_Border',            P.stroke },
  { 'Col_Separator',         P.stroke },
  { 'Col_Text',              P.text },
  { 'Col_TextDisabled',      P.muted },
  { 'Col_FrameBg',           P.field },
  { 'Col_FrameBgHovered',    hover_of(P.field) },
  { 'Col_FrameBgActive',     active_of(P.field) },
  { 'Col_TitleBg',           P.bg },
  { 'Col_TitleBgActive',     P.surface },
  { 'Col_TitleBgCollapsed',  P.bg },
  { 'Col_Button',            P.button },
  { 'Col_ButtonHovered',     hover_of(P.button) },
  { 'Col_ButtonActive',      active_of(P.button) },
  { 'Col_Header',            P.raised },
  { 'Col_HeaderHovered',     hover_of(P.raised) },
  { 'Col_HeaderActive',      active_of(P.raised) },
  { 'Col_CheckMark',         P.accent },
  { 'Col_SliderGrab',        P.accent },
  { 'Col_SliderGrabActive',  active_of(P.accent) },
  { 'Col_Tab',               P.surface },
  { 'Col_TabHovered',        hover_of(P.surface) },
  { 'Col_TabSelected',       P.raised },
  { 'Col_ScrollbarBg',       P.clear },
  { 'Col_ScrollbarGrab',     P.stroke_strong },
  { 'Col_ScrollbarGrabHovered', hover_of(P.stroke_strong) },
  { 'Col_ScrollbarGrabActive',  active_of(P.stroke_strong) },
  { 'Col_ResizeGrip',        with_alpha(P.stroke, 0x40) },
  { 'Col_ResizeGripHovered', hover_of(with_alpha(P.stroke, 0x40)) },
  { 'Col_ResizeGripActive',  active_of(with_alpha(P.stroke, 0x40)) },
  { 'Col_SeparatorHovered',  hover_of(P.stroke) },
  { 'Col_SeparatorActive',   active_of(P.stroke) },
}

local STYLE_VARS = {
  { 'StyleVar_WindowRounding',    { RADIUS_LG } },
  { 'StyleVar_ChildRounding',     { RADIUS_LG } },
  { 'StyleVar_PopupRounding',     { RADIUS_LG } },
  { 'StyleVar_FrameRounding',     { RADIUS_MD } },
  { 'StyleVar_GrabRounding',      { RADIUS_SM } },
  { 'StyleVar_ScrollbarRounding', { RADIUS_SM } },
  { 'StyleVar_WindowPadding',     { 10.0, 10.0 } },
  { 'StyleVar_FrameBorderSize',   { 0.0 } },
}

local function push_lists(colour_list, var_list)
  local colours, vars = 0, 0
  for _, one in ipairs(colour_list) do
    local id = sym(one[1])
    if id ~= nil then
      ImGui.PushStyleColor(ctx, id, one[2])
      colours = colours + 1
    end
  end
  for _, one in ipairs(var_list) do
    local id, v = sym(one[1]), one[2]
    if id ~= nil then
      if #v == 2 then
        ImGui.PushStyleVar(ctx, id, v[1], v[2])
      else
        ImGui.PushStyleVar(ctx, id, v[1])
      end
      vars = vars + 1
    end
  end
  return colours, vars
end

local function pop_lists(colours, vars)
  if vars > 0 then ImGui.PopStyleVar(ctx, vars) end
  if colours > 0 then ImGui.PopStyleColor(ctx, colours) end
end

local function fill_colours(fill)
  return {
    { 'Col_Button',        fill },
    { 'Col_ButtonHovered', hover_of(fill) },
    { 'Col_ButtonActive',  active_of(fill) },
  }
end

-- The default button: its fill and a discreet edge.
local BUTTON_EDGE_COLOURS = { { 'Col_Border', P.stroke } }
local BUTTON_EDGE_VARS = { { 'StyleVar_FrameBorderSize', { 1.0 } } }

local function solid_button(label, w, h)
  local colours, vars = push_lists(BUTTON_EDGE_COLOURS, BUTTON_EDGE_VARS)
  local clicked = ImGui.Button(ctx, label, w, h)
  pop_lists(colours, vars)
  return clicked
end

-- The one action a panel leads with: the full accent.
local PRIMARY_COLOURS = fill_colours(P.accent)
PRIMARY_COLOURS[#PRIMARY_COLOURS + 1] = { 'Col_Text', P.white }

local function primary_button(label, w, h)
  local colours = push_lists(PRIMARY_COLOURS, {})
  local clicked = ImGui.Button(ctx, label, w, h)
  pop_lists(colours, 0)
  return clicked
end

-- A region of its own: its fill, the window's padding inside and a faint edge around it.
local function panel(id, w, h, bg, draw_content)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local colours = push_lists({ { 'Col_ChildBg', bg } }, {})
  local shown = ImGui.BeginChild(ctx, id, w, h, sym('ChildFlags_AlwaysUseWindowPadding') or 0)
  pop_lists(colours, 0)
  if shown then
    draw_content()
    ImGui.EndChild(ctx)
  end
  ImGui.DrawList_AddRect(ImGui.GetWindowDrawList(ctx), x, y, x + w, y + h,
    with_alpha(P.text, 0x30), RADIUS_LG, 0, 1.0)
end

-- A row of the list: the shown envelope in the accent's tint, the others selected a step lighter.
local function row_colours(fill)
  return {
    { 'Col_Header',        fill },
    { 'Col_HeaderHovered', fill },
    { 'Col_HeaderActive',  active_of(fill) },
  }
end
local ROW_SELECTED_COLOURS = row_colours(P.button)
local ROW_PRIMARY_COLOURS = row_colours(over(P.accent_soft, P.surface))

local function rule()
  local width = ImGui.GetContentRegionAvail(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  ImGui.DrawList_AddLine(ImGui.GetWindowDrawList(ctx), x, y, x + width, y, with_alpha(P.text, 0x30), 1.0)
  ImGui.Dummy(ctx, width, 4)
end

local function section(title)
  ImGui.TextDisabled(ctx, title:upper())
  rule()
end

local font = ImGui.CreateFont(FONT_FAMILY, 0)
ImGui.Attach(ctx, font)

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------

local LABEL_W, INPUT_W, ROW_GAP, BUTTON_H = 96, 58, 8, 26
local LIST_W, PANEL_GAP = 170, 8
local changed_keys, commit = {}, false

local SHAPE_ITEMS = { 'None', 'Sine', 'Triangle', 'Saw', 'Square', 'Random' }
local POINT_SHAPE_ITEMS = { 'Linear', 'Square', 'Slow start/end', 'Fast start', 'Fast end', 'Bezier' }
local DIRECTION_ITEMS = { 'Bidirectional', 'Positive', 'Negative' }

-- A native envelope that is off has nothing to edit until its box is ticked.
local function is_locked(name, item_count)
  return NATIVE_BY_NAME[name] ~= nil and item_count > 0 and not native_shown[name]
end

local function all_envelope_names()
  local names = {}
  for _, def in ipairs(NATIVE) do names[#names + 1] = def.name end
  for _, name in ipairs(fx_names) do names[#names + 1] = name end
  return names
end

-- The selected envelopes, in list order.
local function selected_names(names)
  local list = {}
  for _, name in ipairs(names) do
    if selection[name] then list[#list + 1] = name end
  end
  return list
end

-- The selected envelopes that can be written.
local function target_names(names, item_count)
  local list = {}
  for _, name in ipairs(selected_names(names)) do
    if not is_locked(name, item_count) then list[#list + 1] = name end
  end
  return list
end

-- A plugin envelope leaves the list when its item is no longer selected.
local function prune_selection(names)
  local kept = {}
  for _, name in ipairs(selected_names(names)) do kept[name] = true end
  selection = kept
  if not selection[primary] then
    primary = selected_names(names)[1] or NATIVE[1].name
    selection[primary] = true
  end
end

-- Click selects one, Ctrl+click adds or removes, Shift+click selects a range from the shown one.
local function click_row(name, names)
  local mods = ImGui.GetKeyMods(ctx)
  if mods & ImGui.Mod_Shift ~= 0 then
    local from, to
    for i, candidate in ipairs(names) do
      if candidate == primary then from = i end
      if candidate == name then to = i end
    end
    selection = {}
    for i = math.min(from, to), math.max(from, to) do selection[names[i]] = true end
  elseif mods & ImGui.Mod_Ctrl ~= 0 then
    if not selection[name] then
      selection[name] = true
      primary = name
    elseif #selected_names(names) > 1 then
      selection[name] = nil
      if primary == name then primary = selected_names(names)[1] end
    end
  else
    selection = { [name] = true }
    primary = name
  end
end

local function draw_row_label(name, names)
  local selected = selection[name] == true
  local colours = 0
  if selected then
    colours = push_lists(name == primary and ROW_PRIMARY_COLOURS or ROW_SELECTED_COLOURS, {})
  end
  ImGui.AlignTextToFramePadding(ctx)
  local clicked = ImGui.Selectable(ctx, name .. '##row', selected)
  pop_lists(colours, 0)
  if ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, name) end
  if clicked then click_row(name, names) end
end

local function draw_list(names, item_count)
  section('Envelopes')
  for _, def in ipairs(NATIVE) do
    if item_count == 0 then ImGui.BeginDisabled(ctx) end
    local changed, shown = ImGui.Checkbox(ctx, '##show_' .. def.name, native_shown[def.name] == true)
    if changed then set_native_shown(def, shown) end
    if item_count == 0 then ImGui.EndDisabled(ctx) end
    ImGui.SameLine(ctx)
    draw_row_label(def.name, names)
  end

  if #fx_names > 0 then
    ImGui.Spacing(ctx)
    section('Plugins')
    for _, name in ipairs(fx_names) do draw_row_label(name, names) end
  end
end

local HELP = {
  shape = 'The curve written on the envelope. Random draws its points at random.',
  range_volume = 'How many dB an Amplitude of 100 reaches around 0 dB. The envelope stops at +6 dB.',
  range_pitch = 'How many semitones an Amplitude of 100 reaches around the original pitch.',
  baseline = 'The centre of the curve. 0 is the middle of the envelope: no change for volume and pitch, centre for pan.',
  amplitude = 'How far the curve moves around the Baseline. A negative value flips it.',
  loop = 'For items played in a loop: the last point ends on the value of the first. LFO Cycles become a whole number.',
  phase = 'Where the curve starts: 0.5 starts it half way through. A Random pattern wraps around the item.',
  amp_skew = 'Fades the amplitude over the item: positive grows toward the end, negative shrinks.',
  pulse_width = 'Moves the middle of each cycle: the balance between its first and second half.',
  cycles = 'How many cycles fit in the length of the item.',
  freq_skew = 'Bends the speed over the item: positive speeds up toward the end, negative slows down.',
  tilt = 'Adds a slope over the item: positive rises toward the end, negative falls.',
  points = 'How many points are drawn over the length of the item.',
  time_random = 'How far each point can move in time from its even spacing. The first and last points stay at the item edges.',
  direction = 'Which side of the Baseline the points are drawn on: both, above only or below only.',
  chaos = 'How far each point jumps from the previous one. At 100 it is always at least half the range away; 0 is a flat line.',
  point_shape = 'The shape of the segment leaving each point.',
  seed = 'Draws a new pattern, keeping every other setting. With Live off, Apply writes it.',
}

local TOOLTIP_DELAY = 0.5
local hovered_label, hover_start, label_hovered = nil, 0, false

-- The help of the label just drawn, once the mouse has stayed on it long enough.
local function label_tooltip(key)
  local flags = sym('HoveredFlags_AllowWhenDisabled') or 0
  if not ImGui.IsItemHovered(ctx, flags) then return end
  label_hovered = true
  local now = r.time_precise()
  if hovered_label ~= key then
    hovered_label, hover_start = key, now
  elseif now - hover_start >= TOOLTIP_DELAY then
    ImGui.SetTooltip(ctx, HELP[key])
  end
end

local function row_label(label, key)
  ImGui.AlignTextToFramePadding(ctx)
  ImGui.Text(ctx, label)
  label_tooltip(key)
  ImGui.SameLine(ctx, LABEL_W)
end

-- Slider + number box, like the automation item properties window.
-- Right-click on the slider resets to the default value.
local function param(s, label, key, min, max, fmt, flags, disabled)
  if disabled then ImGui.BeginDisabled(ctx) end

  row_label(label, key)
  local avail = ImGui.GetContentRegionAvail(ctx)
  ImGui.SetNextItemWidth(ctx, avail - INPUT_W - ROW_GAP)
  local changed, value = ImGui.SliderDouble(ctx, '##slider_' .. key, s[key], min, max, '', flags or 0)
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then commit = true end
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then
    changed, value, commit = true, DEFAULTS[key], true
  end

  ImGui.SameLine(ctx)
  ImGui.SetNextItemWidth(ctx, INPUT_W)
  local typed, typed_value = ImGui.InputDouble(ctx, '##input_' .. key, s[key], 0, 0, fmt)
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then commit = true end
  if typed then changed, value = true, typed_value end

  if changed then
    if fmt == '%.0f' then value = math.floor(value + 0.5) end
    s[key] = clamp(value, min, max)
    changed_keys[key] = true
  end

  if disabled then ImGui.EndDisabled(ctx) end
end

-- A checkbox on a 0/1 setting.
local function toggle(s, label, key)
  row_label(label, key)
  local changed, value = ImGui.Checkbox(ctx, '##toggle_' .. key, s[key] ~= 0)
  if changed then
    s[key] = value and 1 or 0
    changed_keys[key], commit = true, true
  end
end

-- The combo of DM-XYZ-Pad: its arrow's box a step lighter than its body, and only
-- that box answers the mouse. `items` is 0-indexed through the stored value.
local function combo(s, label, key, items)
  row_label(label, key)
  local width = ImGui.GetContentRegionAvail(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local box = ImGui.GetFrameHeight(ctx)
  local mx, my = ImGui.GetMousePos(ctx)
  local on_arrow = mx >= x + width - box and mx < x + width and my >= y and my < y + box

  local arrow = shade(P.field, COMBO_ARROW_STEP)
  local colours = push_lists({
    { 'Col_FrameBgHovered', P.field },
    { 'Col_Button',         arrow },
    { 'Col_ButtonHovered',  on_arrow and hover_of(arrow) or arrow },
  }, {})
  ImGui.SetNextItemWidth(ctx, width)
  local current = math.floor(s[key])
  local listing = ImGui.BeginCombo(ctx, '##combo_' .. key, items[current + 1] or '')
  pop_lists(colours, 0)

  if listing then
    for i, item in ipairs(items) do
      if ImGui.Selectable(ctx, item, i - 1 == current) then
        s[key] = i - 1
        changed_keys[key], commit = true, true
      end
    end
    ImGui.EndCombo(ctx)
  end
end

local function draw_params(names, item_count)
  local s = settings_of(primary)
  local others = #selected_names(names) - 1
  section(others > 0 and ('%s +%d'):format(primary, others) or primary)

  local locked = is_locked(primary, item_count)
  if locked then
    ImGui.TextDisabled(ctx, 'Tick this envelope in the list to edit it.')
    ImGui.BeginDisabled(ctx)
  end

  combo(s, 'Shape:', 'shape', SHAPE_ITEMS)
  if primary == 'Volume' then param(s, 'Range +/- dB:', 'range_volume', 0.5, 60, '%.1f') end
  if primary == 'Pitch' then param(s, 'Range +/- st:', 'range_pitch', 0.1, 48, '%.1f') end
  param(s, 'Baseline:', 'baseline', -100, 100, '%.0f')
  param(s, 'Amplitude:', 'amplitude', -200, 200, '%.0f')
  toggle(s, 'Loop:', 'loop')
  ImGui.Spacing(ctx)
  rule()

  if s.shape == SHAPE_RANDOM then
    param(s, 'Points:', 'points', 2, 256, '%.0f', ImGui.SliderFlags_Logarithmic)
    param(s, 'Phase:', 'phase', 0, 1, '%.2f')
    param(s, 'Time random:', 'time_random', 0, 100, '%.0f')
    combo(s, 'Direction:', 'direction', DIRECTION_ITEMS)
    param(s, 'Chaos:', 'chaos', 0, 100, '%.0f')
    combo(s, 'Point shape:', 'point_shape', POINT_SHAPE_ITEMS)
    row_label('Seed:', 'seed')
    if solid_button('New seed##seed', ImGui.GetContentRegionAvail(ctx), 0) then
      s.seed = math.random(1, 0x7fffffff)
      changed_keys.seed, commit = true, true
    end
  else
    param(s, 'Phase:', 'phase', 0, 1, '%.2f')
    param(s, 'Amp skew:', 'amp_skew', -100, 100, '%.0f')
    param(s, 'Pulse width:', 'pulse_width', 1, 99, '%.0f', 0, s.shape == SHAPE_NONE)
    if s.loop ~= 0 then
      param(s, 'Cycles:', 'cycles', 1, 128, '%.0f', ImGui.SliderFlags_Logarithmic)
    else
      param(s, 'Cycles:', 'cycles', 0.1, 128, '%.2f', ImGui.SliderFlags_Logarithmic)
    end
    param(s, 'Freq skew:', 'freq_skew', -100, 100, '%.0f')
    param(s, 'Tilt:', 'tilt', -100, 100, '%.0f')
  end

  if locked then ImGui.EndDisabled(ctx) end
end

-- Copies settings from the shown envelope to the other selected ones.
local function copy_to_selection(names, keys)
  local source = settings_of(primary)
  for _, name in ipairs(selected_names(names)) do
    if name ~= primary then
      local s = settings_of(name)
      for key in pairs(keys) do s[key] = source[key] end
    end
  end
end

local function draw_footer(names, item_count)
  local changed, value = ImGui.Checkbox(ctx, 'Live', live)
  if changed then live = value end
  ImGui.SameLine(ctx)
  ImGui.TextDisabled(ctx, ('%d item(s) selected'):format(item_count))
  if pending_count > 0 then
    ImGui.SameLine(ctx)
    ImGui.TextDisabled(ctx, '- uncommitted, undone on close')
  end

  local targets = target_names(names, item_count)
  local disabled = item_count == 0 or #targets == 0
  local s = settings_of(primary)
  local is_random = s.shape == SHAPE_RANDOM
  local avail = ImGui.GetContentRegionAvail(ctx)
  local button_w = (avail - 2 * ROW_GAP) / 3

  if disabled then ImGui.BeginDisabled(ctx) end
  if primary_button(is_random and 'Randomize' or 'Apply', button_w, BUTTON_H) then
    if is_random then s.seed = math.random(1, 0x7fffffff) end
    copy_to_selection(names, DEFAULTS) -- the button applies the shown settings to the whole batch
    apply(targets, NAME .. (is_random and ': randomize' or ': apply'))
  end
  ImGui.SameLine(ctx, 0, ROW_GAP)
  if solid_button('Remove', button_w, BUTTON_H) then
    remove_envelopes(targets)
  end
  if disabled then ImGui.EndDisabled(ctx) end

  ImGui.SameLine(ctx, 0, ROW_GAP)
  local nothing_pending = pending_count == 0
  if nothing_pending then ImGui.BeginDisabled(ctx) end
  if solid_button('Commit', button_w, BUTTON_H) then commit_changes() end
  if nothing_pending then ImGui.EndDisabled(ctx) end
end

local function draw()
  local item_count = r.CountSelectedMediaItems(0)
  scan_selection()
  local names = all_envelope_names()
  prune_selection(names)
  sync_settings_from_item(names)
  label_hovered = false

  local avail_w, avail_h = ImGui.GetContentRegionAvail(ctx)
  local footer_h = ImGui.GetFrameHeight(ctx) + BUTTON_H + 3 * 4
  local panels_h = math.max(120, avail_h - footer_h)

  panel('list', LIST_W, panels_h, P.surface, function() draw_list(names, item_count) end)
  ImGui.SameLine(ctx, 0, PANEL_GAP)
  panel('params', avail_w - LIST_W - PANEL_GAP, panels_h, P.raised, function() draw_params(names, item_count) end)
  ImGui.Spacing(ctx)
  draw_footer(names, item_count)

  -- An edit reaches every selected envelope, but only for the setting that moved.
  if next(changed_keys) then
    copy_to_selection(names, changed_keys)
    if live then apply(target_names(names, item_count), nil) end
    changed_keys = {}
  end
  -- A whole drag becomes one undo step, recorded when the control is let go.
  if commit and live and item_count > 0 then r.Undo_OnStateChange(NAME .. ': edit') end
  commit = false
  if not label_hovered then hovered_label = nil end
end

local function loop()
  local colours, vars = push_lists(COLOURS, STYLE_VARS)
  ImGui.PushFont(ctx, font, FONT_SIZE)

  ImGui.SetNextWindowSize(ctx, 580, 440, ImGui.Cond_FirstUseEver)
  local visible, open = ImGui.Begin(ctx, NAME, true)
  if visible then
    draw()
    ImGui.End(ctx)
  end

  ImGui.PopFont(ctx)
  pop_lists(colours, vars)
  if open then r.defer(loop) end
end

r.atexit(function()
  save_settings()
  revert_changes()
end)
r.defer(loop)
