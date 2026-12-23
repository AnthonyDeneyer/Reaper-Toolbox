-- sheet/source.lua -- what the score is read from: the project's tracks that
-- hold MIDI notes, their notes in project quarter notes, and the measures
-- (REAPER's tempo map), plus the per-project choices kept in the .rpp
-- (ProjExtState): which tracks are hidden, each track's clef, the key.

local M = {}

M.SECTION = 'SBS_MidiSheet'

-- The notes of one take in project QN, as REAPER plays them: muted notes and
-- notes outside the item left out, a looped item's source repeated.
local function take_notes(take, item, out)
  local pos = reaper.GetMediaItemInfo_Value(item, 'D_POSITION')
  local len = reaper.GetMediaItemInfo_Value(item, 'D_LENGTH')
  local q_start = reaper.TimeMap2_timeToQN(0, pos)
  local q_end = reaper.TimeMap2_timeToQN(0, pos + len)
  local looped = reaper.GetMediaItemInfo_Value(item, 'B_LOOPSRC') == 1
  local loop_ppq, k_lo, k_hi = 0, 0, 0
  if looped then
    local src = reaper.GetMediaItemTake_Source(take)
    local src_len, is_qn = reaper.GetMediaSourceLength(src)
    if src_len and src_len > 0 then
      -- The source's length in this take's PPQ: one source QN is the PPQ distance
      -- of one project QN times the play rate.
      local rate = reaper.GetMediaItemTakeInfo_Value(take, 'D_PLAYRATE')
      local p0 = reaper.MIDI_GetPPQPosFromProjQN(take, q_start)
      local p1 = reaper.MIDI_GetPPQPosFromProjQN(take, q_start + 1)
      local ppq_per_qn = (p1 - p0) * (rate > 0 and rate or 1)
      if not is_qn then
        -- A length in seconds (should not happen for MIDI): through the tempo at the item.
        src_len = src_len * (reaper.TimeMap2_GetDividedBpmAtTime(0, pos) / 60)
      end
      loop_ppq = src_len * ppq_per_qn
      if loop_ppq > 0 then
        local item_ppq = reaper.MIDI_GetPPQPosFromProjQN(take, q_end) - reaper.MIDI_GetPPQPosFromProjQN(take, q_start)
        k_lo, k_hi = -1, math.ceil(item_ppq / loop_ppq) + 1
        if k_hi > 512 then k_hi = 512 end
      end
    end
  end
  local _, n_notes = reaper.MIDI_CountEvts(take)
  for i = 0, n_notes - 1 do
    local ok, _, muted, sp, ep, _, pitch = reaper.MIDI_GetNote(take, i)
    if ok and not muted then
      for k = k_lo, k_hi do
        local off = k * loop_ppq
        local qs = reaper.MIDI_GetProjQNFromPPQPos(take, sp + off)
        local qe = reaper.MIDI_GetProjQNFromPPQPos(take, ep + off)
        if qs >= q_start - 1e-9 and qs < q_end - 1e-9 then
          out[#out + 1] = { qs = qs, qe = math.min(qe, q_end), pitch = pitch }
        end
      end
    end
  end
end

-- Every track with at least one MIDI note: { guid, name, color, notes }.
function M.collect_tracks(proj)
  local tracks = {}
  local last_qn = 0
  for ti = 0, reaper.CountTracks(proj) - 1 do
    local tr = reaper.GetTrack(proj, ti)
    local notes = {}
    for ii = 0, reaper.CountTrackMediaItems(tr) - 1 do
      local item = reaper.GetTrackMediaItem(tr, ii)
      if reaper.GetMediaItemInfo_Value(item, 'B_MUTE') == 0 then
        local take = reaper.GetActiveTake(item)
        if take and reaper.TakeIsMIDI(take) then take_notes(take, item, notes) end
      end
    end
    if #notes > 0 then
      table.sort(notes, function(a, b) if a.qs ~= b.qs then return a.qs < b.qs end return a.pitch < b.pitch end)
      local _, name = reaper.GetTrackName(tr)
      local native = reaper.GetTrackColor(tr)
      local color = nil
      if native ~= 0 then
        local r, g, b = reaper.ColorFromNative(native & 0xFFFFFF)
        color = (r << 24) | (g << 16) | (b << 8) | 0xFF
      end
      for _, n in ipairs(notes) do if n.qe > last_qn then last_qn = n.qe end end
      tracks[#tracks + 1] = { guid = reaper.GetTrackGUID(tr), name = name, color = color, notes = notes,
                              index = ti + 1, track = tr }
    end
  end
  return tracks, last_qn
end

-- The measures from the project's start to past `end_qn`, at least `min_count`.
function M.collect_measures(proj, end_qn, min_count)
  local out = {}
  for m = 0, 9999 do
    local _, qs, qe, num, den = reaper.TimeMap_GetMeasureInfo(proj, m)
    if qe <= qs then break end
    out[#out + 1] = { qn = qs, qe = qe, num = math.floor(num), den = math.floor(den) }
    if qs >= end_qn and #out >= (min_count or 1) then break end
  end
  return out
end

-- ---------------------------------------------------------------------------
-- Per-project choices.

function M.load_choices(proj)
  local hidden, clefs = {}, {}
  local ok, s = reaper.GetProjExtState(proj, M.SECTION, 'hidden')
  if ok and s then for g in s:gmatch('%S+') do hidden[g] = true end end
  ok, s = reaper.GetProjExtState(proj, M.SECTION, 'clefs')
  if ok and s then for g, c in s:gmatch('(%S+)=(%a+)') do clefs[g] = c end end
  ok, s = reaper.GetProjExtState(proj, M.SECTION, 'key')
  local key = 'auto'
  if ok and s and s ~= '' then key = tonumber(s) or 'auto' end
  local splits = {}
  ok, s = reaper.GetProjExtState(proj, M.SECTION, 'splits')
  if ok and s then for g, v in s:gmatch('(%S+)=(%d+)') do splits[g] = tonumber(v) end end
  return hidden, clefs, key, splits
end

-- No undo point: a view setting. Marks the project dirty only when it changed.
function M.save_choices(proj, hidden, clefs, key, splits)
  local h = {}
  for g in pairs(hidden) do h[#h + 1] = g end
  table.sort(h)
  local c = {}
  for g, v in pairs(clefs) do if v ~= 'auto' then c[#c + 1] = g .. '=' .. v end end
  table.sort(c)
  local sp = {}
  for g, v in pairs(splits or {}) do if v ~= 'auto' then sp[#sp + 1] = g .. '=' .. tostring(v) end end
  table.sort(sp)
  local values = { hidden = table.concat(h, ' '), clefs = table.concat(c, ' '), key = tostring(key),
                   splits = table.concat(sp, ' ') }
  for k, v in pairs(values) do
    local _, old = reaper.GetProjExtState(proj, M.SECTION, k)
    if old ~= v then reaper.SetProjExtState(proj, M.SECTION, k, v) end
  end
end

return M
