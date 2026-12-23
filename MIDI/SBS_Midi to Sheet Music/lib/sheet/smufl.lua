-- sheet/smufl.lua -- the music font: SMuFL code points, Bravura's metrics, and
-- where the font file is.
--
-- SMuFL fonts are drawn on a 4-staff-space em: one staff space is a quarter of
-- the em, and every glyph's origin sits on the staff line or space it refers to
-- (a G clef's origin on the G line, a notehead's on its pitch). Dear ImGui
-- places a glyph's baseline at top + ascender, read from the font file itself
-- (`load_metrics`).
--
-- Measured in REAPER 7.82 / ReaImGui 0.10.0.5 (2026-11-14): the size handed to
-- DrawList_AddTextEx is the EM (a nominal size), not the line height -- with
-- the line height Bravura (ascender 2012, descender -2012 per 1000) drew 4x
-- too large. `SIZE_IS_EM = false` keeps the other reading for another build.

local M = {}

M.SIZE_IS_EM = true

M.G = {
  gClef = 0xE050, fClef = 0xE062, cClef = 0xE05C, percClef = 0xE069,
  brace = 0xE000,
  noteWhole = 0xE0A2, noteHalf = 0xE0A3, noteBlack = 0xE0A4,
  flagUp   = { [8] = 0xE240, [16] = 0xE242, [32] = 0xE244 },
  flagDown = { [8] = 0xE241, [16] = 0xE243, [32] = 0xE245 },
  rest = { [1] = 0xE4E3, [2] = 0xE4E4, [4] = 0xE4E5, [8] = 0xE4E6, [16] = 0xE4E7, [32] = 0xE4E8 },
  flat = 0xE260, natural = 0xE261, sharp = 0xE262,
  dot = 0xE1E7,
  tsDigit0 = 0xE080,
  tuplet3 = 0xE883,
}

-- Advance widths, in staff spaces (Bravura's metadata, rounded).
M.W = {
  noteBlack = 1.18, noteHalf = 1.18, noteWhole = 1.69,
  sharp = 1.0, flat = 0.9, natural = 0.67,
  gClef = 2.68, fClef = 2.76, cClef = 2.8, percClef = 1.0,
  tsDigit = 1.8, dot = 0.4, brace = 0.33,
}

-- Engraving defaults, in staff spaces (Bravura's metadata).
M.E = {
  staffLine = 0.13, stem = 0.12, beam = 0.5, beamGap = 0.25,
  ledger = 0.16, ledgerExt = 0.4, thinBar = 0.16, thickBar = 0.5,
  stemLen = 3.5,
}

local cache = {}
function M.str(cp)
  local s = cache[cp]
  if not s then s = utf8.char(cp); cache[cp] = s end
  return s
end

-- The font file: Bravura, installed for the user or for every user, or in the
-- script's own fonts/ folder.
function M.find_font(script_dir)
  local candidates = {}
  if script_dir then candidates[#candidates + 1] = script_dir .. 'fonts/Bravura.otf' end
  local lad = os.getenv('LOCALAPPDATA')
  if lad then candidates[#candidates + 1] = lad .. '/Microsoft/Windows/Fonts/Bravura.otf' end
  local windir = os.getenv('WINDIR') or 'C:/Windows'
  candidates[#candidates + 1] = windir .. '/Fonts/Bravura.otf'
  local home = os.getenv('HOME')
  if home then
    candidates[#candidates + 1] = home .. '/Library/Fonts/Bravura.otf'
    candidates[#candidates + 1] = home .. '/.local/share/fonts/Bravura.otf'
    candidates[#candidates + 1] = home .. '/.fonts/Bravura.otf'
  end
  candidates[#candidates + 1] = '/Library/Fonts/Bravura.otf'
  candidates[#candidates + 1] = '/usr/share/fonts/opentype/bravura/Bravura.otf'
  for _, p in ipairs(candidates) do
    local f = io.open(p, 'rb')
    if f then f:close(); return p end
  end
  return nil
end

-- unitsPerEm (head), ascender and descender (hhea) of an OpenType file. Nil
-- when the file cannot be read as one.
function M.load_metrics(path)
  local f = io.open(path, 'rb')
  if not f then return nil end
  local d = f:read(4096)  -- the table directory and the small tables are near the start...
  local all = nil
  local function bytes(o, n)
    if o + n > #d then
      if not all then f:seek('set', 0); all = f:read('a'); d = all end
    end
    return d:byte(o + 1, o + n)
  end
  local function u16(o) local a, b = bytes(o, 2); return a * 256 + b end
  local function s16(o) local v = u16(o); if v >= 32768 then v = v - 65536 end; return v end
  local function u32(o) local a, b, c, e = bytes(o, 4); return ((a * 256 + b) * 256 + c) * 256 + e end
  local ok, res = pcall(function()
    local n = u16(4)
    local t = {}
    for i = 0, n - 1 do
      local r = 12 + 16 * i
      t[d:sub(r + 1, r + 4)] = u32(r + 8)
    end
    if not t['head'] or not t['hhea'] then return nil end
    return { upem = u16(t['head'] + 18), asc = s16(t['hhea'] + 4), desc = s16(t['hhea'] + 6) }
  end)
  f:close()
  if ok and res and res.upem > 0 and res.asc > res.desc then return res end
  return nil
end

-- The ImGui font size that draws one staff space `sp` pixels tall, and the
-- distance from the top of a line to its baseline, as a fraction of that size.
function M.scale(metrics, sp)
  local em = 4 * sp
  if M.SIZE_IS_EM or not metrics then return em, (metrics and metrics.asc / metrics.upem or 0.5) end
  local h = (metrics.asc - metrics.desc) / metrics.upem
  return em * h, metrics.asc / (metrics.asc - metrics.desc)
end

return M
