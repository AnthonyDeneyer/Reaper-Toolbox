-- sheet/engrave.lua -- draws staves, clefs, key and time signatures, chords,
-- rests, ties, beams and tuplets at the ImGui DrawList, in the SMuFL font
-- (sheet/smufl). Without the font, plain shapes stand in for the glyphs.
--
-- A draw context `D` carries: ImGui, dl (the draw list), font (nil = none),
-- gsize / gasc (the font size for one staff space, the baseline's fraction of
-- it), sp (one staff space in px), pad (from an onset's x to its notehead),
-- x(tick) (the x of a tick), the colours, and the clip span x_lo..x_hi.
--
-- Staff positions: 0 is the bottom line, 8 the top line, one step per line
-- or space; y(pos) = top + 4 sp - pos * sp / 2.

local smufl = require('sheet.smufl')
local notation = require('sheet.notation')

local M = {}
local G, W, E = smufl.G, smufl.W, smufl.E

local function ypos(D, top, pos) return top + 4 * D.sp - pos * D.sp / 2 end
M.ypos = ypos

-- ---------------------------------------------------------------------------
-- Glyphs.

local function fallback(D, cp, x, y, col, scale)
  local I, dl, sp = D.ImGui, D.dl, D.sp * (scale or 1)
  local function text(s, size, dx, dy)
    I.DrawList_AddTextEx(dl, nil, size, x + (dx or 0), y - size / 2 + (dy or 0), col, s)
  end
  if cp == G.noteBlack then
    I.DrawList_AddCircleFilled(dl, x + 0.59 * sp, y, 0.45 * sp, col)
  elseif cp == G.noteHalf or cp == G.noteWhole then
    I.DrawList_AddCircle(dl, x + 0.59 * sp, y, 0.42 * sp, col, 0, math.max(1, 0.16 * sp))
  elseif cp == G.gClef then text('G', 4 * sp, 0, -0.5 * sp)
  elseif cp == G.fClef then text('F', 3 * sp)
  elseif cp == G.cClef then text('C', 3.5 * sp)
  elseif cp == G.percClef then
    I.DrawList_AddRectFilled(dl, x, y - sp, x + 0.3 * sp, y + sp, col)
    I.DrawList_AddRectFilled(dl, x + 0.7 * sp, y - sp, x + sp, y + sp, col)
  elseif cp == G.sharp then text('#', 2.2 * sp)
  elseif cp == G.flat then text('b', 2.4 * sp, 0, -0.4 * sp)
  elseif cp == G.natural then text('n', 2 * sp)
  elseif cp == G.dot then I.DrawList_AddCircleFilled(dl, x + 0.2 * sp, y, 0.2 * sp, col)
  elseif cp == G.tuplet3 then text('3', 1.8 * sp)
  elseif cp >= G.tsDigit0 and cp <= G.tsDigit0 + 9 then text(tostring(cp - G.tsDigit0), 2.4 * sp)
  elseif cp == G.rest[1] then I.DrawList_AddRectFilled(dl, x, y, x + 1.1 * sp, y + 0.5 * sp, col)
  elseif cp == G.rest[2] then I.DrawList_AddRectFilled(dl, x, y - 0.5 * sp, x + 1.1 * sp, y, col)
  elseif cp == G.rest[4] then
    I.DrawList_AddLine(dl, x + 0.3 * sp, y - 1.4 * sp, x + 0.9 * sp, y - 0.4 * sp, col, 0.3 * sp)
    I.DrawList_AddLine(dl, x + 0.9 * sp, y - 0.4 * sp, x + 0.3 * sp, y + 0.5 * sp, col, 0.3 * sp)
    I.DrawList_AddLine(dl, x + 0.3 * sp, y + 0.5 * sp, x + 0.8 * sp, y + 1.3 * sp, col, 0.3 * sp)
  elseif cp == G.rest[8] or cp == G.rest[16] or cp == G.rest[32] then
    I.DrawList_AddLine(dl, x + 0.9 * sp, y - 0.6 * sp, x + 0.4 * sp, y + sp, col, 0.15 * sp)
    I.DrawList_AddCircleFilled(dl, x + 0.35 * sp, y - 0.5 * sp, 0.22 * sp, col)
    if cp ~= G.rest[8] then I.DrawList_AddCircleFilled(dl, x + 0.2 * sp, y + 0.2 * sp, 0.22 * sp, col) end
  elseif cp == G.brace then
    I.DrawList_AddLine(dl, x + 0.3 * sp, y, x + 0.3 * sp, y - 4 * sp, col, 0.25 * sp)
  else
    -- flags: a stroke from the stem's end
    local down = (cp == G.flagDown[8] or cp == G.flagDown[16] or cp == G.flagDown[32])
    local n = (cp == G.flagUp[8] or cp == G.flagDown[8]) and 1 or ((cp == G.flagUp[16] or cp == G.flagDown[16]) and 2 or 3)
    for i = 0, n - 1 do
      local yy = y + (down and -1 or 1) * i * 0.75 * sp
      I.DrawList_AddLine(dl, x, yy, x + sp, yy + (down and -1 or 1) * 1.5 * sp, col, 0.2 * sp)
    end
  end
end

-- Draws glyph `cp` with its SMuFL origin at (x, y).
function M.glyph(D, cp, x, y, col, scale)
  if not D.font then return fallback(D, cp, x, y, col, scale) end
  local size = D.gsize * (scale or 1)
  D.ImGui.DrawList_AddTextEx(D.dl, D.font, size, x, y - size * D.gasc, col, smufl.str(cp))
end

-- ---------------------------------------------------------------------------
-- Staff and header.

function M.staff_lines(D, x0, x1, top, col)
  local th = math.max(1, E.staffLine * D.sp)
  for i = 0, 4 do
    local y = math.floor(top + i * D.sp) + 0.5
    D.ImGui.DrawList_AddLine(D.dl, x0, y, x1, y, col, th)
  end
end

-- Key signature positions on a treble staff; other clefs shift them.
local SHARP_POS = { 8, 5, 9, 6, 3, 7, 4 }
local FLAT_POS = { 4, 7, 3, 6, 2, 5, 1 }
local KEY_SHIFT = { treble = 0, bass = -2, alto = -1 }

local CLEF_GLYPH = {
  treble = { G.gClef, 2, W.gClef }, bass = { G.fClef, 6, W.fClef },
  alto = { G.cClef, 4, W.cClef }, perc = { G.percClef, 4, W.percClef },
}

function M.header_width(D, fifths, num_digits)
  local sp = D.sp
  local w = 0.6 * sp + 2.8 * sp + 0.7 * sp
  w = w + math.abs(fifths) * 1.05 * sp + (fifths ~= 0 and 0.6 * sp or 0)
  w = w + (num_digits or 1) * W.tsDigit * sp + 1.2 * sp
  return w
end

local function time_digits(D, x, y, n, w, col)
  local s = tostring(n)
  local dw = W.tsDigit * D.sp
  local x0 = x + (w - #s * dw) / 2
  for i = 1, #s do
    M.glyph(D, G.tsDigit0 + tonumber(s:sub(i, i)), x0 + (i - 1) * dw, y, col)
  end
end

-- Clef, key and time signature from `x`. Returns where the notes may start.
function M.header(D, x, top, clef, fifths, num, den, col)
  local sp = D.sp
  local cg = CLEF_GLYPH[clef] or CLEF_GLYPH.treble
  x = x + 0.6 * sp
  M.glyph(D, cg[1], x, ypos(D, top, cg[2]), col)
  x = x + 2.8 * sp + 0.7 * sp
  if clef ~= 'perc' and fifths ~= 0 then
    local shift = KEY_SHIFT[clef] or 0
    local list = fifths > 0 and SHARP_POS or FLAT_POS
    local g = fifths > 0 and G.sharp or G.flat
    for i = 1, math.abs(fifths) do
      M.glyph(D, g, x, ypos(D, top, list[i] + shift), col)
      x = x + 1.05 * sp
    end
    x = x + 0.6 * sp
  end
  if num and den then
    local digits = math.max(#tostring(num), #tostring(den))
    local w = digits * W.tsDigit * sp
    time_digits(D, x, ypos(D, top, 6), num, w, col)
    time_digits(D, x, ypos(D, top, 2), den, w, col)
    x = x + w + 1.2 * sp
  end
  return x
end

function M.brace(D, x, top, bottom, col)
  local h = bottom - top
  M.glyph(D, G.brace, x, bottom, col, h / (4 * D.sp))
end

-- ---------------------------------------------------------------------------
-- Items.

local function head_glyph(value)
  if value == 1 then return G.noteWhole, W.noteWhole end
  if value == 2 then return G.noteHalf, W.noteHalf end
  return G.noteBlack, W.noteBlack
end

local function note_pos(n, bottom_step) return n.step - bottom_step end

-- The stem direction of a set of positions: away from the farthest note.
local function stem_dir(lo, hi)
  return (hi - 4 > 4 - lo) and 'down' or ((hi - 4 == 4 - lo) and 'down' or 'up')
end

-- A chord's extremes on this staff.
local function extremes(it, bottom_step)
  local lo, hi = math.huge, -math.huge
  for _, n in ipairs(it.notes) do
    local p = note_pos(n, bottom_step)
    if p < lo then lo = p end
    if p > hi then hi = p end
  end
  return lo, hi
end

-- The x of an item's notehead, its stem x for a direction, and the natural tip.
local function stem_geom(D, it, top, bottom_step, dir)
  local sp = D.sp
  local x = D.x(it.t0) + D.pad
  local _, hw = head_glyph(it.value)
  local lo, hi = extremes(it, bottom_step)
  local st = E.stem * sp
  if dir == 'up' then
    local tip = ypos(D, top, hi) - E.stemLen * sp
    tip = math.min(tip, ypos(D, top, 4))
    return x + hw * sp - st / 2, ypos(D, top, lo) - 0.17 * sp, tip
  else
    local tip = ypos(D, top, lo) + E.stemLen * sp
    tip = math.max(tip, ypos(D, top, 4))
    return x + st / 2, ypos(D, top, hi) + 0.17 * sp, tip
  end
end

-- Beams of a measure: for each item in a beam, { dir, stem_x, base_y, tip_y }.
local function layout_beams(D, m, top, bottom_step, force)
  local geo = {}
  local sp = D.sp
  for _, grp in ipairs(m.beams) do
    local lo, hi = math.huge, -math.huge
    for _, idx in ipairs(grp) do
      local l, h = extremes(m.items[idx], bottom_step)
      lo, hi = math.min(lo, l), math.max(hi, h)
    end
    local dir = force or stem_dir(lo, hi)
    local pts = {}
    for k, idx in ipairs(grp) do
      local sx, base, tip = stem_geom(D, m.items[idx], top, bottom_step, dir)
      pts[k] = { x = sx, base = base, tip = tip }
    end
    local first, last = pts[1], pts[#pts]
    local y1, y2 = first.tip, last.tip
    -- A gentle slope: never more than one staff space end to end.
    if math.abs(y2 - y1) > sp then y2 = y1 + (y2 > y1 and sp or -sp) end
    local dx = last.x - first.x
    local slope = dx > 0 and (y2 - y1) / dx or 0
    local function beam_y(x) return y1 + slope * (x - first.x) end
    -- Shift the line so no stem is shorter than its natural length.
    local shift = 0
    for _, p in ipairs(pts) do
      local d = beam_y(p.x) - p.tip
      if dir == 'up' then shift = math.min(shift, -math.max(0, d)) else shift = math.max(shift, math.max(0, -d)) end
    end
    for k, idx in ipairs(grp) do
      local p = pts[k]
      geo[idx] = { dir = dir, x = p.x, base = p.base, tip = beam_y(p.x) + shift, grp = grp, k = k }
    end
  end
  return geo
end

local function quad(D, xa, ya, xb, yb, th, dir, col)
  -- A beam segment from (xa, ya) to (xb, yb), `th` thick toward the noteheads.
  local s = dir == 'up' and th or -th
  D.ImGui.DrawList_AddQuadFilled(D.dl, xa, ya, xb, yb, xb, yb + s, xa, ya + s, col)
end

local function draw_beams(D, m, geo, col)
  local sp = D.sp
  local th, gap = E.beam * sp, (E.beam + E.beamGap) * sp
  local st = E.stem * sp
  for _, grp in ipairs(m.beams) do
    local g1, gn = geo[grp[1]], geo[grp[#grp]]
    local dir = g1.dir
    local sgn = dir == 'up' and 1 or -1
    local xa, xb = g1.x - st / 2, gn.x + st / 2
    local function y_at(x) return g1.tip + (gn.tip - g1.tip) * ((x - g1.x) / math.max(1e-6, gn.x - g1.x)) end
    quad(D, xa, y_at(xa), xb, y_at(xb), th, dir, col)
    local levels = {}
    for k, idx in ipairs(grp) do
      local v = m.items[idx].value
      levels[k] = v >= 32 and 3 or (v >= 16 and 2 or 1)
    end
    for L = 2, 3 do
      local off = (L - 1) * gap * sgn
      for k = 1, #grp do
        if levels[k] >= L then
          local gk = geo[grp[k]]
          if k < #grp and levels[k + 1] >= L then
            local gn2 = geo[grp[k + 1]]
            local x1, x2 = gk.x - st / 2, gn2.x + st / 2
            quad(D, x1, y_at(x1) + off, x2, y_at(x2) + off, th, dir, col)
          elseif not (k > 1 and levels[k - 1] >= L) then
            -- A stub toward the neighbour.
            local len = math.min(1.1 * sp, (k < #grp and geo[grp[k + 1]].x - gk.x or gk.x - geo[grp[k - 1]].x) * 0.5)
            local x1, x2
            if k < #grp then x1, x2 = gk.x - st / 2, gk.x + len else x1, x2 = gk.x - len, gk.x + st / 2 end
            quad(D, x1, y_at(x1) + off, x2, y_at(x2) + off, th, dir, col)
          end
        end
      end
    end
  end
end

local function ledgers(D, x0, x1, top, lo, hi, col)
  local th = math.max(1, E.ledger * D.sp)
  for p = -2, lo, -2 do
    local y = math.floor(ypos(D, top, p)) + 0.5
    D.ImGui.DrawList_AddLine(D.dl, x0, y, x1, y, col, th)
  end
  for p = 10, hi, 2 do
    local y = math.floor(ypos(D, top, p)) + 0.5
    D.ImGui.DrawList_AddLine(D.dl, x0, y, x1, y, col, th)
  end
end

local ACC_GLYPH = { [1] = G.sharp, [-1] = G.flat, [0] = G.natural }

local function draw_chord(D, m, it, geo, top, bottom_step, col, ties_out, force)
  local sp = D.sp
  local x = D.x(it.t0) + D.pad
  local hg, hw = head_glyph(it.value)
  local lo, hi = extremes(it, bottom_step)
  local g = geo
  local dir = g and g.dir or force or stem_dir(lo, hi)

  -- Seconds: the upper (stem up) or lower (stem down) note of a second goes
  -- to the other side of the stem.
  local disp = {}
  local any_right, any_left = false, false
  local notes = it.notes
  if dir == 'up' then
    local prev, prev_d = nil, false
    for i = 1, #notes do
      local p = note_pos(notes[i], bottom_step)
      local d = prev ~= nil and p - prev == 1 and not prev_d
      disp[i] = d and 1 or 0
      if d then any_right = true end
      prev, prev_d = p, d
    end
  else
    local prev, prev_d = nil, false
    for i = #notes, 1, -1 do
      local p = note_pos(notes[i], bottom_step)
      local d = prev ~= nil and prev - p == 1 and not prev_d
      disp[i] = d and -1 or 0
      if d then any_left = true end
      prev, prev_d = p, d
    end
  end
  if it.value == 1 then for i = 1, #notes do disp[i] = disp[i] ~= 0 and 1 or 0 end end

  -- Ledger lines.
  local lx0 = x - E.ledgerExt * sp - (any_left and hw * sp or 0)
  local lx1 = x + hw * sp + E.ledgerExt * sp + (any_right and hw * sp or 0)
  if lo < -1 or hi > 9 then ledgers(D, lx0, lx1, top, lo, hi, col) end

  -- Noteheads, dots.
  for i, n in ipairs(notes) do
    local p = note_pos(n, bottom_step)
    local hx = x + disp[i] * hw * sp
    M.glyph(D, hg, hx, ypos(D, top, p), col)
    if it.dots > 0 then
      local dp = (p % 2 == 0) and p + 1 or p
      local dx = x + hw * sp + 0.4 * sp + (any_right and hw * sp or 0)
      for k = 0, it.dots - 1 do M.glyph(D, G.dot, dx + k * 0.6 * sp, ypos(D, top, dp), col) end
    end
    if n.tie then ties_out[#ties_out + 1] = { x = hx + hw * sp, p = p, t1 = it.t0 + it.dur, dir = dir } end
  end

  -- Accidentals, in columns from the top note down.
  local cols = {}
  local acc_x0 = x - 0.25 * sp - (any_left and hw * sp or 0)
  for i = #notes, 1, -1 do
    local n = notes[i]
    if n.acc ~= nil then
      local p = note_pos(n, bottom_step)
      local c = 0
      while true do
        local clash = false
        for _, q in ipairs(cols[c] or {}) do if math.abs(q - p) < 6 then clash = true; break end end
        if not clash then break end
        c = c + 1
      end
      cols[c] = cols[c] or {}
      table.insert(cols[c], p)
      local ag = ACC_GLYPH[n.acc]
      local aw = n.acc == 1 and W.sharp or (n.acc == -1 and W.flat or W.natural)
      M.glyph(D, ag, acc_x0 - aw * sp - c * 1.15 * sp, ypos(D, top, p), col)
    end
  end

  -- Stem and flag.
  if it.value >= 2 then
    local sx, base, tip
    if g then sx, base, tip = g.x, g.base, g.tip
    else sx, base, tip = stem_geom(D, it, top, bottom_step, dir) end
    D.ImGui.DrawList_AddLine(D.dl, sx, base, sx, tip, col, math.max(1, E.stem * sp))
    if not g and it.value >= 8 then
      local fg = (dir == 'up' and G.flagUp or G.flagDown)[it.value]
      if fg then M.glyph(D, fg, sx - E.stem * sp / 2, tip, col) end
    end
  end
end

local REST_POS = { [1] = 6, [2] = 4, [4] = 4, [8] = 4, [16] = 4, [32] = 4 }

local function draw_rest(D, m, it, top, col, raise)
  local sp = D.sp
  local x
  if it.whole then
    x = (D.x(m.t0) + D.x(m.t1)) / 2 - 0.56 * sp
  else
    x = D.x(it.t0) + D.pad
  end
  local p = (REST_POS[it.value] or 4) + (raise or 0)
  M.glyph(D, G.rest[it.value] or G.rest[4], x, ypos(D, top, p), col)
  if it.dots > 0 then M.glyph(D, G.dot, x + 1.5 * sp, ypos(D, top, p + 1), col) end
end

local function draw_tie(D, t, x_end, top, col)
  local sp = D.sp
  local x1, x2 = t.x + 0.15 * sp, x_end - 0.15 * sp
  if x2 - x1 < 0.6 * sp then x2 = x1 + 0.6 * sp end
  local up = t.dir == 'down'
  local s = up and -1 or 1
  local y = ypos(D, top, t.p) + s * 0.6 * sp
  local h = s * math.min(1.2 * sp, 0.25 * (x2 - x1) + 0.4 * sp)
  local w = (x2 - x1) * 0.25
  D.ImGui.DrawList_AddBezierCubic(D.dl, x1, y, x1 + w, y + h, x2 - w, y + h, x2, y, col, math.max(1, 0.14 * sp), 0)
  D.ImGui.DrawList_AddBezierCubic(D.dl, x1, y, x1 + w, y + h * 0.75, x2 - w, y + h * 0.75, x2, y, col, math.max(1, 0.1 * sp), 0)
end

local function draw_tuplets(D, m, top, bottom_step, col)
  local sp = D.sp
  for _, tup in ipairs(m.tuplets) do
    local first, last = m.items[tup.items[1]], m.items[tup.items[#tup.items]]
    local x1 = D.x(first.t0) + D.pad
    local x2 = D.x(last.t0) + D.pad + W.noteBlack * sp
    local ytop = ypos(D, top, 8)
    for _, idx in ipairs(tup.items) do
      local it = m.items[idx]
      if it.kind == 'chord' then
        local _, hi = extremes(it, bottom_step)
        ytop = math.min(ytop, ypos(D, top, hi) - 4 * sp)
      end
    end
    M.glyph(D, G.tuplet3, (x1 + x2) / 2 - 0.45 * sp, ytop - 0.6 * sp, col, 0.8)
  end
end

-- Draws measures [m_first, m_last] of a staff (no staff lines, no barlines).
-- `voice`: nil for a staff of one voice (stems by position); 1 or 2 when the
-- staff has a second voice -- in a measure where that voice plays
-- (`poly[mi]`), voice 1's stems go up and its rests higher, voice 2's stems
-- down; voice 2's rests are never drawn.
function M.measures(D, staff, clef, top, m_first, m_last, col, voice, poly)
  local bottom_step = staff.bottom_step or notation.BOTTOM_STEP[clef] or notation.BOTTOM_STEP.treble
  local ties = {}
  for mi = m_first, m_last do
    local m = staff.measures[mi]
    if m then
      local two = voice and poly and poly[mi]
      local force = two and (voice == 1 and 'up' or 'down') or nil
      local geo = layout_beams(D, m, top, bottom_step, force)
      for idx, it in ipairs(m.items) do
        if it.kind == 'rest' then
          if voice ~= 2 then draw_rest(D, m, it, top, col, two and 3 or 0) end
        else
          draw_chord(D, m, it, geo[idx], top, bottom_step, col, ties, force)
        end
      end
      draw_beams(D, m, geo, col)
      draw_tuplets(D, m, top, bottom_step, col)
    end
  end
  for _, t in ipairs(ties) do
    draw_tie(D, t, D.x(t.t1) + D.pad, top, col)
  end
end

-- The positions of a staff's notes that stick out of it, for spacing staves:
-- the lowest and highest position over all its measures.
function M.range(staff, clef)
  local bottom_step = staff.bottom_step or notation.BOTTOM_STEP[clef] or notation.BOTTOM_STEP.treble
  local lo, hi = 0, 8
  for _, m in ipairs(staff.measures) do
    for _, it in ipairs(m.items) do
      if it.notes then
        for _, n in ipairs(it.notes) do
          local p = n.step - bottom_step
          if p < lo then lo = p end
          if p > hi then hi = p end
        end
      end
    end
  end
  return lo, hi
end

return M
