-- sheet/notation.lua -- from notes in quarter notes to a staff's measures of
-- chords and rests, spelt, tied and beamed. Pure: no REAPER, no ImGui.
--
-- Input notes are { qs, qe, pitch } in project quarter notes; measures are
-- { qn, qe, num, den } (REAPER's TimeMap_GetMeasureInfo). Times are integer
-- ticks of TPQ per quarter note, which holds every grid offered: 1/32 (12),
-- the 1/8 and 1/16 triplets (32, 16).
--
-- The engraving is a deliberate simplification -- ONE voice per staff:
--  * starts and ends are snapped to the grid; notes starting together form a
--    chord, which lasts as long as its longest note, cut at the next onset;
--  * a chord or rest crossing a barline is split and tied;
--  * inside a measure a duration is written greedily with the largest value
--    that fits and starts where that value may start (a half on beats 1 and 3
--    in 4/4, a dotted value on twice its base...), tied to the rest;
--  * in a triplet grid, what does not fill whole beats is written in triplets,
--    one "3" per beat;
--  * eighths and shorter are beamed by beat, broken by rests.

local M = {}

M.TPQ = 96

local T = M.TPQ
-- Note values: denominator -> ticks.
local VALUE_TICKS = { [1] = 4 * T, [2] = 2 * T, [4] = T, [8] = T // 2, [16] = T // 4, [32] = T // 8 }

M.GRIDS = {
  { id = '4',   label = '1/4',  ticks = T,     triplet = false },
  { id = '8',   label = '1/8',  ticks = T // 2, triplet = false },
  { id = '16',  label = '1/16', ticks = T // 4, triplet = false },
  { id = '32',  label = '1/32', ticks = T // 8, triplet = false },
  { id = '8T',  label = '1/8 triplet',  ticks = T // 3, triplet = true },
  { id = '16T', label = '1/16 triplet', ticks = T // 6, triplet = true },
}

function M.grid_by_id(id)
  for _, g in ipairs(M.GRIDS) do if g.id == id then return g end end
  return M.GRIDS[3]
end

-- ---------------------------------------------------------------------------
-- Keys and spelling.

-- Letters C D E F G A B = 0..6, their natural pitch classes.
local NAT = { [0] = 0, 2, 4, 5, 7, 9, 11 }
local SHARP_ORDER = { 3, 0, 4, 1, 5, 2, 6 }  -- F C G D A E B
local FLAT_ORDER = { 6, 2, 5, 1, 4, 0, 3 }   -- B E A D G C F

M.KEYS = {}
do
  local names_major = { [-7] = 'Cb', [-6] = 'Gb', [-5] = 'Db', [-4] = 'Ab', [-3] = 'Eb', [-2] = 'Bb', [-1] = 'F',
                        [0] = 'C', 'G', 'D', 'A', 'E', 'B', 'F#', 'C#' }
  local names_minor = { [-7] = 'Ab', [-6] = 'Eb', [-5] = 'Bb', [-4] = 'F', [-3] = 'C', [-2] = 'G', [-1] = 'D',
                        [0] = 'A', 'E', 'B', 'F#', 'C#', 'G#', 'D#', 'A#' }
  for f = -7, 7 do
    M.KEYS[#M.KEYS + 1] = { fifths = f, label = names_major[f] .. ' major / ' .. names_minor[f] .. ' minor',
                            short = names_major[f] }
  end
end

-- The alteration the key signature gives each letter.
function M.key_alters(fifths)
  local a = { [0] = 0, 0, 0, 0, 0, 0, 0 }
  if fifths > 0 then for i = 1, fifths do a[SHARP_ORDER[i]] = 1 end end
  if fifths < 0 then for i = 1, -fifths do a[FLAT_ORDER[i]] = -1 end end
  return a
end

-- Chromatic notes in C major: C# Eb F# G# Bb.
local C_MAJOR_CHROMA = { [1] = { 0, 1 }, [3] = { 2, -1 }, [6] = { 3, 1 }, [8] = { 4, 1 }, [10] = { 6, -1 } }

-- A MIDI pitch as a letter, an alteration and a diatonic step (octave * 7 +
-- letter; C4 = MIDI 60 = step 28).
function M.spell(pitch, fifths, alters)
  local pc = pitch % 12
  local letter, alter
  for l = 0, 6 do
    if (NAT[l] + alters[l]) % 12 == pc then letter, alter = l, alters[l]; break end
  end
  if not letter then
    for l = 0, 6 do
      if NAT[l] == pc then letter, alter = l, 0; break end
    end
  end
  if not letter then
    if fifths == 0 then
      letter, alter = C_MAJOR_CHROMA[pc][1], C_MAJOR_CHROMA[pc][2]
    elseif fifths > 0 then
      for l = 0, 6 do if (NAT[l] + 1) % 12 == pc then letter, alter = l, 1; break end end
    else
      for l = 0, 6 do if (NAT[l] - 1) % 12 == pc then letter, alter = l, -1; break end end
    end
  end
  local octave = (pitch - alter - NAT[letter]) // 12 - 1
  return letter, alter, octave * 7 + letter
end

-- Krumhansl-Kessler profiles: the key whose profile best matches the notes'
-- pitch classes, weighed by duration. Returns fifths (0 without notes).
local KK_MAJOR = { 6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88 }
local KK_MINOR = { 6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17 }

local function corr(x, y)
  local n, mx, my = 12, 0, 0
  for i = 1, n do mx, my = mx + x[i], my + y[i] end
  mx, my = mx / n, my / n
  local sxy, sxx, syy = 0, 0, 0
  for i = 1, n do
    local dx, dy = x[i] - mx, y[i] - my
    sxy, sxx, syy = sxy + dx * dy, sxx + dx * dx, syy + dy * dy
  end
  if sxx == 0 or syy == 0 then return -2 end
  return sxy / math.sqrt(sxx * syy)
end

function M.detect_key(notes)
  local h = {}
  for i = 1, 12 do h[i] = 0 end
  local any = false
  for _, n in ipairs(notes) do
    local d = math.max(0.05, n.qe - n.qs)
    h[n.pitch % 12 + 1] = h[n.pitch % 12 + 1] + d
    any = true
  end
  if not any then return 0 end
  local best, best_r = 0, -3
  for tonic = 0, 11 do
    local rot = {}
    for i = 0, 11 do rot[i + 1] = h[(tonic + i) % 12 + 1] end
    local rmaj, rmin = corr(rot, KK_MAJOR), corr(rot, KK_MINOR)
    -- The major key with this signature: the tonic itself, or the relative major of the minor.
    local function fifths_of_major(pc)
      local f = (pc * 7) % 12  -- C=0 G=1 D=2 ... F=11
      if f > 6 then f = f - 12 end  -- prefer flats past F#
      return f
    end
    if rmaj > best_r then best_r, best = rmaj, fifths_of_major(tonic) end
    if rmin > best_r then best_r, best = rmin, fifths_of_major((tonic + 3) % 12) end
  end
  return best
end

-- ---------------------------------------------------------------------------
-- Clefs.

M.CLEFS = {
  { id = 'auto',   label = 'Auto' },
  { id = 'treble', label = 'Treble' },
  { id = 'bass',   label = 'Bass' },
  { id = 'alto',   label = 'Alto' },
  { id = 'grand',  label = 'Piano (treble + bass)' },
  { id = 'perc',   label = 'Percussion' },
}

-- The diatonic step of each clef's bottom line (E4, G2, F3; percussion as treble).
M.BOTTOM_STEP = { treble = 30, bass = 18, alto = 24, perc = 30 }

local PERC_WORDS = { 'drum', 'perc', 'taiko', 'daiko', 'snare', 'kick', 'tom', 'cymbal', 'hat', 'kit', 'timpani' }
local TREBLE_WORDS = { 'violin', 'violon', 'flute', 'flûte', 'piccolo', 'oboe', 'hautbois', 'clarinet', 'clarinette',
                       'horn', 'cor ', 'trumpet', 'trompette', 'sax', 'glock', 'celesta', 'xylo', 'vibra', 'soprano' }
local ALTO_WORDS = { 'viola', 'alto ' }
local BASS_WORDS = { 'cello', 'violoncelle', 'contrabass', 'contrebasse', 'double bass', 'bassoon', 'basson',
                     'tuba', 'trombone', 'bass' }

-- The clef a track gets on Auto: percussion by its name, else by its notes'
-- range -- a wide range across middle C is a piano staff, a low one bass.
function M.auto_clef(notes, track_name)
  local lname = (track_name or ''):lower()
  for _, w in ipairs(PERC_WORDS) do
    if lname:find(w, 1, true) then return 'perc' end
  end
  -- The instrument's own clef, when its name says it. Treble words first, so
  -- "Bass Flute" or "Bass Clarinet" read as treble.
  for _, w in ipairs(TREBLE_WORDS) do if lname:find(w, 1, true) then return 'treble' end end
  for _, w in ipairs(ALTO_WORDS) do if lname:find(w, 1, true) then return 'alto' end end
  for _, w in ipairs(BASS_WORDS) do if lname:find(w, 1, true) then return 'bass' end end
  if #notes == 0 then return 'treble' end
  local pitches = {}
  for i, n in ipairs(notes) do pitches[i] = n.pitch end
  table.sort(pitches)
  local lo, hi = pitches[1], pitches[#pitches]
  local median = pitches[(#pitches + 1) // 2]
  local below, above = 0, 0
  for _, p in ipairs(pitches) do if p < 60 then below = below + 1 else above = above + 1 end end
  local n = #pitches
  if hi - lo >= 24 and below >= 0.15 * n and above >= 0.15 * n and lo < 53 and hi > 67 then return 'grand' end
  -- Treble or bass: the one that needs fewer ledger lines over all the notes
  -- (a cello going down to A2 reads in bass even if most notes are high).
  local alters = M.key_alters(0)
  local function ledgers(bottom)
    local total = 0
    for _, p in ipairs(pitches) do
      local _, _, step = M.spell(p, 0, alters)
      local pos = step - bottom
      if pos < -1 then total = total + (-pos) // 2 elseif pos > 9 then total = total + (pos - 8) // 2 end
    end
    return total
  end
  local lt, lb = ledgers(M.BOTTOM_STEP.treble), ledgers(M.BOTTOM_STEP.bass)
  if lb < lt or (lb == lt and median < 60) then return 'bass' end
  return 'treble'
end

-- ---------------------------------------------------------------------------
-- Rhythm.

-- Candidate values, longest first: { ticks, value, dots }.
local CANDIDATES = {
  { 6 * T, 1, 1 }, { 4 * T, 1, 0 }, { 3 * T, 2, 1 }, { 2 * T, 2, 0 }, { 3 * T // 2, 4, 1 }, { T, 4, 0 },
  { 3 * T // 4, 8, 1 }, { T // 2, 8, 0 }, { 3 * T // 8, 16, 1 }, { T // 4, 16, 0 }, { T // 8, 32, 0 },
}

-- The beat of a measure in ticks, and whether it is compound (6/8, 9/8...).
function M.beat_of(num, den)
  local unit = 4 * T // den
  if den >= 8 and num % 3 == 0 and num > 3 then return 3 * unit, true end
  return (den >= 8 and T or unit), false
end

-- Writes [a, b) of a measure (a, b relative to the measure start, `mlen` its
-- length) as pieces { at, len, value, dots, triplet }.
function M.split_duration(a, b, mlen, num, den, triplet_grid, is_rest)
  local out = {}
  local beat, compound = M.beat_of(num, den)
  local guard = 0
  while a < b and guard < 256 do
    guard = guard + 1
    local remaining = b - a
    local piece
    if triplet_grid and not (a % T == 0 and remaining >= T) then
      -- A triplet value inside the current beat (the beat is a quarter here).
      local r = a % T
      for _, c in ipairs({ { 2 * T // 3, 4 }, { T // 3, 8 }, { T // 6, 16 } }) do
        local len = c[1]
        if len <= remaining and r + len <= T and r % (T // 3 >= len and len or T // 3) == 0 then
          piece = { at = a, len = len, value = c[2], dots = 0, triplet = true }
          break
        end
      end
      if not piece then
        -- Off the triplet grid (a straight remainder): fall back on straight values.
        triplet_grid = false
      end
    end
    if not piece then
      for _, c in ipairs(CANDIDATES) do
        local len, value, dots = c[1], c[2], c[3]
        local ok = len <= remaining and len <= mlen
        if ok and triplet_grid and (len % T ~= 0) then ok = false end
        if ok and dots > 0 and is_rest and not compound then ok = false end
        if ok then
          local base = VALUE_TICKS[value]
          if dots > 0 then
            ok = (a % (2 * base) == 0)
            if not ok and compound and len >= beat then ok = (a % beat == 0) end
          else
            ok = (a % base == 0)
            if not ok and compound and base < beat then
              local r = a % beat
              ok = (r % base == 0) and (r + base <= beat)
            end
          end
        end
        if ok then piece = { at = a, len = len, value = value, dots = dots, triplet = false }; break end
      end
    end
    if not piece then
      -- Shorter than a 32nd or off every grid: one 32nd, so it is still seen.
      piece = { at = a, len = math.min(remaining, T // 8), value = 32, dots = 0, triplet = false }
    end
    out[#out + 1] = piece
    a = a + piece.len
  end
  return out
end

-- ---------------------------------------------------------------------------
-- A staff.

local function round(x) return math.floor(x + 0.5) end

-- measures: { { qn, qe, num, den } ... } covering the score. Returns staff =
-- { measures = { { t0, t1, num, den, items = {...}, beams = {...}, tuplets = {...} } } }.
-- An item: { kind = 'chord' | 'rest', t0, dur, value, dots, triplet, whole,
-- notes = { { pitch, step, alter, acc, tie } } } (acc: nil or -1/0/1 shown;
-- tie: tied to the same pitch in the next chord).
function M.build_staff(notes, measures, opts)
  local g = opts.grid
  local gt = g.ticks
  local fifths = opts.fifths or 0
  local alters = M.key_alters(fifths)

  -- 1. Snap to the grid and group onsets.
  local onsets, by_t = {}, {}
  for _, n in ipairs(notes) do
    local s = round(n.qs * T / gt) * gt
    local e = round(n.qe * T / gt) * gt
    if e <= s then e = s + gt end
    local c = by_t[s]
    if not c then c = { t = s, e = e, pitches = {} }; by_t[s] = c; onsets[#onsets + 1] = c end
    if e > c.e then c.e = e end
    c.pitches[n.pitch] = true
  end
  table.sort(onsets, function(x, y) return x.t < y.t end)
  for i, c in ipairs(onsets) do
    local nxt = onsets[i + 1]
    if nxt and c.e > nxt.t then c.e = nxt.t end
    local ps = {}
    for p in pairs(c.pitches) do ps[#ps + 1] = p end
    table.sort(ps)
    c.list = ps
  end

  -- 2. Measures in ticks.
  local ms = {}
  for i, m in ipairs(measures) do
    ms[i] = { t0 = round(m.qn * T), t1 = round(m.qe * T), num = m.num, den = m.den,
              items = {}, beams = {}, tuplets = {} }
  end
  local staff = { measures = ms, bottom_step = opts.bottom_step }
  if #ms == 0 then return staff end

  -- 3. Events (chords and the rests between them) laid over the measures.
  local events = {}
  local cursor = ms[1].t0
  for _, c in ipairs(onsets) do
    if c.t >= ms[#ms].t1 then break end
    if c.t >= cursor then
      if c.t > cursor then events[#events + 1] = { kind = 'rest', t0 = cursor, t1 = c.t } end
      events[#events + 1] = { kind = 'chord', t0 = c.t, t1 = math.min(c.e, ms[#ms].t1), pitches = c.list }
      cursor = math.min(c.e, ms[#ms].t1)
    end
  end
  if cursor < ms[#ms].t1 then events[#events + 1] = { kind = 'rest', t0 = cursor, t1 = ms[#ms].t1 } end

  -- 4. Split at the barlines and into note values.
  local mi = 1
  for _, ev in ipairs(events) do
    local a = ev.t0
    while a < ev.t1 do
      while mi < #ms and ms[mi].t1 <= a do mi = mi + 1 end
      local m = ms[mi]
      local b = math.min(ev.t1, m.t1)
      if b <= a then break end
      local mlen = m.t1 - m.t0
      if ev.kind == 'rest' and a == m.t0 and b == m.t1 then
        m.items[#m.items + 1] = { kind = 'rest', t0 = a, dur = mlen, value = 1, dots = 0, whole = true }
      else
        local pieces = M.split_duration(a - m.t0, b - m.t0, mlen, m.num, m.den, g.triplet, ev.kind == 'rest')
        for _, p in ipairs(pieces) do
          local it = { kind = ev.kind, t0 = m.t0 + p.at, dur = p.len, value = p.value, dots = p.dots,
                       triplet = p.triplet }
          if ev.kind == 'chord' then
            it.pitches = ev.pitches
            it.first = (m.t0 + p.at == ev.t0)
            it.tie = (m.t0 + p.at + p.len < ev.t1)
          end
          m.items[#m.items + 1] = it
        end
      end
      a = b
    end
  end

  -- 5. Spelling and accidentals, measure by measure.
  for _, m in ipairs(ms) do
    local state = {}  -- step -> alteration in force
    for _, it in ipairs(m.items) do
      if it.kind == 'chord' then
        it.notes = {}
        for _, p in ipairs(it.pitches) do
          local letter, alter, step = M.spell(p, fifths, alters)
          local cur = state[step]
          if cur == nil then cur = alters[letter] end
          local acc = nil
          -- A tied note carried on shows no accidental, and sets none.
          if it.first and alter ~= cur and not opts.perc then acc = alter; state[step] = alter end
          it.notes[#it.notes + 1] = { pitch = p, step = step, alter = alter, acc = acc, tie = it.tie }
        end
        table.sort(it.notes, function(x, y) return x.step < y.step end)
        it.pitches = nil
      end
    end
  end

  -- 6. Beams (by beat, broken by rests and longer values) and triplet groups.
  for _, m in ipairs(ms) do
    local beat = M.beat_of(m.num, m.den)
    local cur, cur_beat = nil, nil
    local function close()
      if cur and #cur >= 2 then m.beams[#m.beams + 1] = cur end
      cur = nil
    end
    for idx, it in ipairs(m.items) do
      local bidx = (it.t0 - m.t0) // (it.triplet and T or beat)
      if it.kind == 'chord' and it.value >= 8 then
        if cur and cur_beat == bidx and m.items[cur[#cur]].triplet == it.triplet then
          cur[#cur + 1] = idx
        else
          close(); cur = { idx }; cur_beat = bidx
        end
      else
        close()
      end
    end
    close()
    for _, grp in ipairs(m.beams) do
      for _, idx in ipairs(grp) do m.items[idx].beam = grp end
    end
    local tup = nil
    for idx, it in ipairs(m.items) do
      if it.triplet then
        local bidx = (it.t0 - m.t0) // T
        if tup and tup.beat == bidx then tup.items[#tup.items + 1] = idx
        else tup = { beat = bidx, items = { idx } }; m.tuplets[#m.tuplets + 1] = tup end
      else
        tup = nil
      end
    end
  end

  return staff
end

-- Two voices on one staff. A note still sounding when another starts is
-- polyphony: the two go to different voices, the higher line in voice 1
-- (stems up), the lower in voice 2 (stems down) -- a held melody note over a
-- moving figure, a long bass under a left-hand pattern. Notes starting
-- together stay one chord, in one voice. When both voices are busy, the one
-- nearer in pitch takes the new notes and its held note is cut. An overlap of
-- at most one grid step is legato playing, not polyphony: the held note is
-- cut. Returns voice 1, voice 2 (often empty), as notes { qs, qe, pitch }.
function M.separate_voices(notes, grid_ticks)
  local gt = grid_ticks
  local items = {}
  for _, n in ipairs(notes) do
    local s = round(n.qs * T / gt) * gt
    local e = round(n.qe * T / gt) * gt
    if e <= s then e = s + gt end
    items[#items + 1] = { s = s, e = e, n = n, voice = 1 }
  end
  table.sort(items, function(a, b)
    if a.s ~= b.s then return a.s < b.s end
    return a.n.pitch > b.n.pitch
  end)

  local V = { { cur = {}, e = -1 }, { cur = {}, e = -1 } }
  local function lo_of(list) local m = math.huge for _, it in ipairs(list) do m = math.min(m, it.n.pitch) end return m end
  local function hi_of(list) local m = -math.huge for _, it in ipairs(list) do m = math.max(m, it.n.pitch) end return m end
  local function mean_of(list) local s = 0 for _, it in ipairs(list) do s = s + it.n.pitch end return s / #list end
  local function cut(v, t)
    for _, it in ipairs(V[v].cur) do if it.e > t then it.e = t end end
    V[v].e = math.min(V[v].e, t)
  end
  -- A held note may change voice only if the other voice has nothing struck at
  -- the same time (they would merge back into one chord there).
  local function same_start(a, b)
    if #a == 0 or #b == 0 then return false end
    return a[1].s == b[1].s
  end
  local function move(from, to)
    V[to].cur, V[to].e = V[from].cur, V[from].e
    for _, it in ipairs(V[to].cur) do it.voice = to end
    V[from].cur, V[from].e = {}, -1
  end

  local i = 1
  while i <= #items do
    local t = items[i].s
    local g = {}
    while i <= #items and items[i].s == t do g[#g + 1] = items[i]; i = i + 1 end
    -- Legato: a held note ending within one grid step of t is simply cut.
    for v = 1, 2 do
      if V[v].e > t and V[v].e - t <= gt then cut(v, t) end
    end
    local busy1, busy2 = V[1].e > t, V[2].e > t
    local dest
    -- A chord whose notes end apart (a held note struck with a short one):
    -- the long notes and the short ones are two voices, the higher in voice 1.
    local long, short = {}, {}
    if not busy1 and not busy2 and #g > 1 then
      local e_min, e_max = math.huge, -math.huge
      for _, it in ipairs(g) do e_min, e_max = math.min(e_min, it.e), math.max(e_max, it.e) end
      if e_max - e_min > gt then
        for _, it in ipairs(g) do
          if it.e - e_min > gt then long[#long + 1] = it else short[#short + 1] = it end
        end
      end
    end
    if #long > 0 and #short > 0 then
      local up, down = long, short
      if mean_of(short) > mean_of(long) then up, down = short, long end
      for v, list in ipairs({ up, down }) do
        local e = -1
        for _, it in ipairs(list) do it.voice = v; e = math.max(e, it.e) end
        V[v].cur, V[v].e = list, e
      end
      goto continue
    end
    if not busy1 and not busy2 then
      dest = 1
    elseif busy1 and not busy2 then
      if lo_of(g) > hi_of(V[1].cur) and not same_start(V[1].cur, V[2].cur) then move(1, 2); dest = 1 else dest = 2 end
    elseif busy2 and not busy1 then
      if hi_of(g) < lo_of(V[2].cur) and not same_start(V[2].cur, V[1].cur) then move(2, 1); dest = 2 else dest = 1 end
    else
      local mg = mean_of(g)
      dest = math.abs(mg - mean_of(V[1].cur)) <= math.abs(mg - mean_of(V[2].cur)) and 1 or 2
      cut(dest, t)
    end
    do
      local e = -1
      for _, it in ipairs(g) do it.voice = dest; e = math.max(e, it.e) end
      V[dest].cur, V[dest].e = g, e
    end
    ::continue::
  end

  local v1, v2 = {}, {}
  for _, it in ipairs(items) do
    local n = { qs = it.s / T, qe = it.e / T, pitch = it.n.pitch }
    if it.voice == 1 then v1[#v1 + 1] = n else v2[#v2 + 1] = n end
  end
  return v1, v2
end

-- A percussion staff has no pitch: its notes are laid around the middle line,
-- the track's median note on it. The diatonic step of the bottom line.
function M.perc_bottom_step(notes)
  if #notes == 0 then return M.BOTTOM_STEP.perc end
  local steps = {}
  for i, n in ipairs(notes) do
    local _, _, step = M.spell(n.pitch, 0, M.key_alters(0))
    steps[i] = step
  end
  table.sort(steps)
  return steps[(#steps + 1) // 2] - 4
end

-- The choices of a piano staff's split: by hand (the default), or at a fixed note.
M.SPLITS = {
  { id = 'auto', label = 'By hand (smart)' },
  { id = 64, label = 'Fixed at E4' },
  { id = 62, label = 'Fixed at D4' },
  { id = 60, label = 'Fixed at C4 (middle C)' },
  { id = 59, label = 'Fixed at B3' },
  { id = 57, label = 'Fixed at A3' },
  { id = 55, label = 'Fixed at G3' },
}

-- Smart split's thresholds: a lone group clearly above HI_EDGE goes up, clearly
-- below LO_EDGE goes down; in between it stays where the previous one went.
local CENTER, HI_EDGE, LO_EDGE = 60, 64, 56
local HAND_SPAN = 12   -- wider than this, a beat holds both hands
local MIN_GAP = 3      -- the gap between the hands, at least a minor third
local CUT_LO, CUT_HI = 55, 64   -- where a cut between the hands may fall (G3..E4)

-- Splits notes between the two staves of a piano staff. Returns treble, bass.
--  * split = a MIDI pitch: every note from it up goes to the treble staff.
--  * split = 'auto' (by hand): the notes are taken beat by beat (the beat the
--    beams use), so an arpeggio or a beamed figure stays whole on one staff. A
--    beat spanning more than an octave holds both hands: it is cut at its
--    widest gap between pitches. Each group then goes up or down by its mean
--    pitch, with some hysteresis around middle C so a line hovering there does
--    not jump from staff to staff. A beat holding both hands is cut at a real
--    gap between pitches nearest middle C (G3..E4), else at middle C.
-- `measures`: { qn, qe, num, den }, notes sorted by start.
function M.split_grand(notes, measures, split)
  local hi, lo = {}, {}
  if split ~= 'auto' then
    local at = tonumber(split) or CENTER
    for _, n in ipairs(notes) do
      if n.pitch >= at then hi[#hi + 1] = n else lo[#lo + 1] = n end
    end
    return hi, lo
  end

  -- Beat windows.
  local wins, order = {}, {}
  local mi = 1
  for _, n in ipairs(notes) do
    while measures[mi + 1] and measures[mi + 1].qn <= n.qs + 1e-6 do mi = mi + 1 end
    local m = measures[mi]
    local key
    if m and n.qs >= m.qn - 1e-6 then
      local beat = M.beat_of(m.num, m.den) / T
      key = mi * 4096 + math.floor((n.qs - m.qn) / beat + 0.02)
    else
      key = -1 - math.floor(n.qs)
    end
    local w = wins[key]
    if not w then w = {}; wins[key] = w; order[#order + 1] = key end
    w[#w + 1] = n
  end

  local last = nil  -- where the last lone group went: hi or lo
  local function mean(list)
    local s = 0
    for _, n in ipairs(list) do s = s + n.pitch end
    return s / #list
  end
  local function side_of(m, prev)
    if m >= HI_EDGE then return hi end
    if m < LO_EDGE then return lo end
    if prev then return prev end
    return m >= CENTER and hi or lo
  end
  local function put(list, dest) for _, n in ipairs(list) do dest[#dest + 1] = n end end

  for _, key in ipairs(order) do
    local w = wins[key]
    local seen, ps = {}, {}
    for _, n in ipairs(w) do
      if not seen[n.pitch] then seen[n.pitch] = true; ps[#ps + 1] = n.pitch end
    end
    table.sort(ps)
    local cut = nil
    if ps[#ps] - ps[1] > HAND_SPAN then
      -- Both hands: cut at the gap nearest middle C (between G3 and E4), so a
      -- bass doubled an octave down does not take the left hand's figure with
      -- it; with no such gap, at middle C itself.
      local best_d = math.huge
      for i = 1, #ps - 1 do
        local c = (ps[i] + ps[i + 1]) / 2
        local d = math.abs(c - CENTER)
        if ps[i + 1] - ps[i] >= MIN_GAP and c >= CUT_LO and c <= CUT_HI and d < best_d then
          best_d, cut = d, c
        end
      end
      cut = cut or (CENTER - 0.5)
    end
    if cut then
      local up, down = {}, {}
      for _, n in ipairs(w) do
        if n.pitch > cut then up[#up + 1] = n else down[#down + 1] = n end
      end
      -- Two hands: the upper to the treble and the lower to the bass, unless
      -- both are clearly on one side (two hands high, or both low).
      local mu, md = mean(up), mean(down)
      put(up, mu < LO_EDGE and lo or hi)
      put(down, md >= HI_EDGE and hi or lo)
    else
      local dest = side_of(mean(w), last)
      put(w, dest)
      last = dest
    end
  end
  -- build_staff wants them in order.
  local function by_start(a, b) if a.qs ~= b.qs then return a.qs < b.qs end return a.pitch < b.pitch end
  table.sort(hi, by_start)
  table.sort(lo, by_start)
  return hi, lo
end

return M
