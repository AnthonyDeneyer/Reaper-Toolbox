-- sheet/viewkeys.lua -- the user's own REAPER view bindings, so the score zooms
-- and scrolls like the arrange view.
--
-- A Lua port of ReaAnimViewer's navigation (src/reaper_view_keys.cpp and the
-- "linked to REAPER" half of src/view_nav.cpp, stories 13-7b / 13-45 / 13-60b /
-- 13-61). The rules are the same, and the comments below say where they came
-- from:
--
-- reaper-kb.ini lines used: "KEY <mod> <key> <command> <section>", Main
-- section (0) only.
--  - <mod> 255 = a special input. <key>: the high nibble is the input (0xF0 the
--    mouse wheel, 0xD0 the horizontal wheel; others ignored), the low bits the
--    modifiers: 1 Ctrl, 2 Alt, 4 Shift, and bit 8 CLEAR = the Win key held.
--  - otherwise <mod> is the Win32 accelerator flags: 1 = virtual key, 4 Shift,
--    8 Ctrl, 16 Alt, 32 Win; <key> is a virtual-key code (odd <mod>) or a
--    character (even <mod>).
-- Commands mapped (REAPER's Main action list):
--   988 / 977  View: Scroll horizontally [reversed] (MIDI CC relative/mousewheel)
--   981 / 975  View: Scroll view horizontally one page [reversed]
--   989 / 978  View: Scroll vertically [reversed]
--   976 / 982  View: Scroll view vertically one page [reversed]
--   990 / 979  View: Zoom horizontally [reversed]
--   1000 / 1001, 991 / 980  View: Zoom vertically [reversed]
--   1012 View: Zoom in horizontal, 1011 View: Zoom out horizontal (keys)
-- Over the file, what REAPER itself LISTS for those actions
-- (CountActionShortcuts / GetActionShortcutDesc) is in force: it holds
-- REAPER's built-in defaults, which reaper-kb.ini does not (13-60b).

local M = {}

M.MOD_CTRL, M.MOD_ALT, M.MOD_SHIFT = 1, 2, 4

local VK_ADD, VK_SUBTRACT, VK_OEM_PLUS, VK_OEM_MINUS, VK_UP, VK_DOWN = 0x6B, 0x6D, 0xBB, 0xBD, 0x26, 0x28

-- ---------------------------------------------------------------------------
-- What a command does on the wheel.

local WHEEL = {
  [988] = { 'ScrollH', false, false }, [977] = { 'ScrollH', true, false },
  [981] = { 'ScrollH', false, true },  [975] = { 'ScrollH', true, true },
  [989] = { 'ScrollV', false, false }, [978] = { 'ScrollV', true, false },
  [976] = { 'ScrollV', false, true },  [982] = { 'ScrollV', true, true },
  [990] = { 'ZoomH', false, false },   [979] = { 'ZoomH', true, false },
  [1000] = { 'ZoomV', false, false },  [991] = { 'ZoomV', false, false },
  [1001] = { 'ZoomV', true, false },   [980] = { 'ZoomV', true, false },
}

-- nil when the command is no view wheel command.
function M.wheel_binding_of(cmd)
  local w = WHEEL[cmd]
  if not w then return nil end
  return { action = w[1], reversed = w[2], page = w[3] }
end

local function same_binding(a, b)
  if a == nil or b == nil then return a == b end
  return a.action == b.action and a.reversed == b.reversed and a.page == b.page
end

M.VIEW_COMMANDS = { 988, 977, 981, 975, 989, 978, 976, 982, 990, 979, 1000, 1001, 991, 980, 1012, 1011 }

local function key(is_char, code, mods) return { is_char = is_char, code = code, mods = mods } end
local function same_key(a, b) return a.is_char == b.is_char and a.code == b.code and a.mods == b.mods end
local function remove_key(list, k)
  for i = #list, 1, -1 do if same_key(list[i], k) then table.remove(list, i) end end
end
local function add_key(list, k)
  for _, o in ipairs(list) do if same_key(o, k) then return end end
  list[#list + 1] = k
end

-- REAPER 7's defaults: wheel = zoom H, Ctrl+wheel = zoom V, Alt+wheel =
-- scroll H, Ctrl+Alt+wheel = scroll V, Alt+Shift+wheel = scroll V one page,
-- horizontal wheel = scroll H, Alt+horizontal wheel = zoom H; + / = / Up zoom
-- in, - / Down zoom out.
function M.default_keymap()
  local k = { wheel = {}, hwheel = {}, zoom_in = {}, zoom_out = {}, lines = {}, listed = {}, looked_up = {} }
  k.wheel[0] = M.wheel_binding_of(990)
  k.wheel[M.MOD_CTRL] = M.wheel_binding_of(1000)
  k.wheel[M.MOD_ALT] = M.wheel_binding_of(988)
  k.wheel[M.MOD_CTRL | M.MOD_ALT] = M.wheel_binding_of(989)
  k.wheel[M.MOD_ALT | M.MOD_SHIFT] = M.wheel_binding_of(976)
  k.hwheel[0] = M.wheel_binding_of(988)
  k.hwheel[M.MOD_ALT] = M.wheel_binding_of(990)
  k.zoom_in = { key(false, VK_ADD, 0), key(false, VK_OEM_PLUS, 0), key(false, VK_OEM_PLUS, M.MOD_SHIFT), key(false, VK_UP, 0) }
  k.zoom_out = { key(false, VK_SUBTRACT, 0), key(false, VK_OEM_MINUS, 0), key(false, VK_DOWN, 0) }
  return k
end

-- The default table as KEY lines (255 + the wheel code; <mod> 1 = a virtual key).
local DEFAULT_LINES = {
  { 255, 248, '990' }, { 255, 249, '1000' }, { 255, 250, '988' }, { 255, 251, '989' }, { 255, 254, '976' },
  { 255, 216, '988' }, { 255, 218, '990' },
  { 1, VK_ADD, '1012' }, { 1, VK_OEM_PLUS, '1012' }, { 5, VK_OEM_PLUS, '1012' }, { 1, VK_UP, '1012' },
  { 1, VK_SUBTRACT, '1011' }, { 1, VK_OEM_MINUS, '1011' }, { 1, VK_DOWN, '1011' },
}

local function mods_of_accel(mod)
  return ((mod & 8) ~= 0 and M.MOD_CTRL or 0) | ((mod & 16) ~= 0 and M.MOD_ALT or 0) | ((mod & 4) ~= 0 and M.MOD_SHIFT or 0)
end

-- The defaults overridden by the KEY lines of a reaper-kb.ini text.
function M.parse(text)
  local k = M.default_keymap()
  for line in (text or ''):gmatch('[^\r\n]+') do
    local mod, keyc, cmd_s, section = line:match('^KEY%s+(%-?%d+)%s+(%-?%d+)%s+(%S+)%s+(%-?%d+)')
    if mod and tonumber(section) == 0 then
      mod, keyc = tonumber(mod), tonumber(keyc)
      for i = #k.lines, 1, -1 do
        if k.lines[i].mod == mod and k.lines[i].key == keyc then table.remove(k.lines, i) end
      end
      k.lines[#k.lines + 1] = { mod = mod, key = keyc, cmd = cmd_s }
      -- A custom action ("_NAME") is none of ours, but it does take the input.
      local cmd = -1
      if cmd_s:sub(1, 1) ~= '_' then cmd = tonumber(cmd_s) or -2 end
      if cmd ~= -2 then
        if mod == 255 then
          if keyc >= 0 and keyc <= 255 and (keyc & 8) ~= 0 then
            local b = M.wheel_binding_of(cmd)
            if (keyc & 0xF0) == 0xF0 then k.wheel[keyc & 7] = b
            elseif (keyc & 0xF0) == 0xD0 then k.hwheel[keyc & 7] = b end
          end
        elseif mod >= 0 and mod <= 127 and keyc > 0 and (mod & 32) == 0 then
          local b = key((mod & 1) == 0, keyc, mods_of_accel(mod))
          remove_key(k.zoom_in, b)
          remove_key(k.zoom_out, b)
          if cmd == 1012 then add_key(k.zoom_in, b)
          elseif cmd == 1011 then add_key(k.zoom_out, b) end
        end
      end
    end
  end
  return k
end

-- The gesture of a KEY line, or nil (MIDI, the Win key, a trackpad...).
local function gesture_of_line(mod, keyc)
  if mod == 255 then
    if keyc < 0 or keyc > 255 or (keyc & 8) == 0 then return nil end
    if (keyc & 0xF0) == 0xF0 then return { input = 'Wheel', code = 0, is_char = false, mods = keyc & 7 } end
    if (keyc & 0xF0) == 0xD0 then return { input = 'HWheel', code = 0, is_char = false, mods = keyc & 7 } end
    return nil
  end
  if mod < 0 or mod > 127 or keyc <= 0 or (mod & 32) ~= 0 then return nil end
  return { input = 'Key', code = keyc, is_char = (mod & 1) == 0, mods = mods_of_accel(mod) }
end

local function same_gesture(a, b)
  return a.input == b.input and a.code == b.code and a.is_char == b.is_char and a.mods == b.mods
end

local function same_cmd(a, b) return tostring(a):lower() == tostring(b):lower() end

local function looked_up(k, cmd)
  for _, c in ipairs(k.looked_up) do if same_cmd(c, cmd) then return true end end
  return false
end

local function listed(k, cmd, g)
  for _, l in ipairs(k.listed) do
    if same_cmd(l.cmd, cmd) and same_gesture(l.g, g) then return true end
  end
  return false
end

-- What REAPER lists for its view actions over the file and the default table:
-- a listed wheel runs that view action, a listed key zooms in / out. A default
-- of the table REAPER does not list for a command it was asked about is not in
-- force (unless reaper-kb.ini binds that input itself).
function M.apply_listed(k)
  for _, d in ipairs(DEFAULT_LINES) do
    local dg = gesture_of_line(d[1], d[2])
    if dg and looked_up(k, d[3]) and not listed(k, d[3], dg) then
      local in_file = false
      for _, l in ipairs(k.lines) do if l.mod == d[1] and l.key == d[2] then in_file = true end end
      if not in_file then
        local cmd = tonumber(d[3])
        if dg.input == 'Wheel' or dg.input == 'HWheel' then
          local t = dg.input == 'Wheel' and k.wheel or k.hwheel
          if same_binding(t[dg.mods & 7], M.wheel_binding_of(cmd)) then t[dg.mods & 7] = nil end
        else
          remove_key(cmd == 1012 and k.zoom_in or k.zoom_out, key(dg.is_char, dg.code, dg.mods & 7))
        end
      end
    end
  end
  for _, l in ipairs(k.listed) do
    local cmd = tonumber(l.cmd)
    local g = l.g
    if cmd then
      if g.input == 'Wheel' or g.input == 'HWheel' then
        local b = M.wheel_binding_of(cmd)
        if b then (g.input == 'Wheel' and k.wheel or k.hwheel)[g.mods & 7] = b end
      elseif cmd == 1012 or cmd == 1011 then
        local b = key(g.is_char, g.code, g.mods & 7)
        remove_key(cmd == 1012 and k.zoom_out or k.zoom_in, b)
        add_key(cmd == 1012 and k.zoom_in or k.zoom_out, b)
      end
    end
  end
end

-- ---------------------------------------------------------------------------
-- One shortcut as REAPER words it in its Actions list: "S", "Ctrl+Shift+F5",
-- "Alt+Num +", "Shift+Mousewheel", "HorizWheel". English and French key names.

local function fold_name(s)
  local map = { ['à']='a',['â']='a',['ä']='a',['é']='e',['è']='e',['ê']='e',['ë']='e',['î']='i',['ï']='i',
                ['ô']='o',['ö']='o',['ù']='u',['û']='u',['ü']='u',['ç']='c',
                ['À']='a',['Â']='a',['Ä']='a',['É']='e',['È']='e',['Ê']='e',['Ë']='e',['Î']='i',['Ï']='i',
                ['Ô']='o',['Ö']='o',['Ù']='u',['Û']='u',['Ü']='u',['Ç']='c' }
  s = s:gsub('[\xC3][\x80-\xBF]', function(c) return map[c] or c end)
  s = s:lower():gsub('%s+', ' '):gsub('^ ', ''):gsub(' $', '')
  return s
end

local NAMED = {
  ['space']=0x20, ['spacebar']=0x20, ['espace']=0x20, ["barre d'espace"]=0x20,
  ['enter']=0x0D, ['return']=0x0D, ['entree']=0x0D,
  ['tab']=0x09, ['tabulation']=0x09,
  ['backspace']=0x08, ['back']=0x08, ['ret.arr']=0x08, ['ret. arr']=0x08, ['retour arriere']=0x08,
  ['delete']=0x2E, ['del']=0x2E, ['suppr']=0x2E, ['suppr.']=0x2E, ['supprimer']=0x2E,
  ['insert']=0x2D, ['ins']=0x2D, ['inser']=0x2D, ['inser.']=0x2D, ['inserer']=0x2D, ['insertion']=0x2D,
  ['home']=0x24, ['debut']=0x24, ['origine']=0x24, ['end']=0x23, ['fin']=0x23,
  ['pageup']=0x21, ['page up']=0x21, ['pgup']=0x21, ['pg up']=0x21, ['prior']=0x21,
  ['page precedente']=0x21, ['page prec.']=0x21, ['page prec']=0x21, ['pg.prec']=0x21, ['pg. prec']=0x21,
  ['pg prec']=0x21, ['pg.prec.']=0x21,
  ['pagedown']=0x22, ['page down']=0x22, ['pgdn']=0x22, ['pg dn']=0x22, ['page dn']=0x22, ['next']=0x22,
  ['page suivante']=0x22, ['page suiv.']=0x22, ['page suiv']=0x22, ['pg.suiv']=0x22, ['pg. suiv']=0x22,
  ['pg suiv']=0x22, ['pg.suiv.']=0x22,
  ['left']=0x25, ['gauche']=0x25, ['up']=0x26, ['haut']=0x26, ['right']=0x27, ['droite']=0x27,
  ['down']=0x28, ['bas']=0x28, ['pause']=0x13,
  ['esc']=0x1B, ['escape']=0x1B, ['echap']=0x1B, ['echappement']=0x1B,
  ['help']=0x2F, ['aide']=0x2F, ['apps']=0x5D, ['application']=0x5D,
}

local KEYPAD_MARKS = { '(pave num.)', '(pave num)', 'pave num.', 'pave num', '(pav. num.)', 'pav. num.',
                       'numpad', 'num pad', 'keypad', '(num)', 'num' }

local function keypad_key(lk)
  for _, m in ipairs(KEYPAD_MARKS) do
    local a, b = lk:find(m, 1, true)
    if a then
      local rest = (lk:sub(1, a - 1) .. lk:sub(b + 1)):gsub('^[ ()]+', ''):gsub('[ ()]+$', '')
      if rest:match('^%d$') then return 0x60 + tonumber(rest) end
      if rest == '*' then return 0x6A end
      if rest == '+' then return 0x6B end
      if rest == '-' then return 0x6D end
      if rest == '.' or rest == ',' then return 0x6E end
      if rest == '/' then return 0x6F end
      return 0
    end
  end
  return 0
end

local MODS = {
  { 'ctrl+', M.MOD_CTRL }, { 'control+', M.MOD_CTRL }, { 'strg+', M.MOD_CTRL },
  { 'alt+', M.MOD_ALT }, { 'shift+', M.MOD_SHIFT }, { 'maj+', M.MOD_SHIFT }, { 'umschalt+', M.MOD_SHIFT },
  { 'win+', -1 }, { 'logo+', -1 }, { 'super+', -1 },
}

function M.parse_shortcut_desc(desc)
  local s = (desc or ''):gsub('^%s+', ''):gsub('%s+$', '')
  local g = { input = 'Key', code = 0, is_char = false, mods = 0 }
  local p, win = 1, false
  local more = true
  while more do
    more = false
    for _, m in ipairs(MODS) do
      local w = m[1]
      if #s - p + 1 > #w and s:sub(p, p + #w - 1):lower() == w then
        if m[2] < 0 then
          if not win then win = true; p = p + #w; more = true; break end
        elseif (g.mods & m[2]) == 0 then
          g.mods = g.mods | m[2]; p = p + #w; more = true; break
        end
      end
    end
  end
  local k = s:sub(p)
  if k == '' or win then return nil end
  local n = utf8.len(k)
  if n == 1 then
    local cp = utf8.codepoint(k)
    if cp <= 32 or cp == 127 or (cp >= 0x80 and cp < 0xA0) then return nil end
    if cp < 128 and k:match('%a') then g.code = string.byte(k:upper())
    elseif cp < 128 and k:match('%d') then g.code = cp
    else
      g.is_char = true
      g.code = (cp >= 0xC0 and cp <= 0xDE and cp ~= 0xD7) and cp + 0x20 or cp
    end
    return g
  end
  local lk = fold_name(k)
  if lk == 'mousewheel' or lk == 'mouse wheel' or lk == 'wheel' or lk == 'molette' or lk == 'molette souris'
     or lk == 'mausrad' then
    g.input = 'Wheel'; return g
  end
  if lk == 'horizwheel' or lk == 'horiz wheel' or lk == 'hwheel' or lk == 'h-wheel' or lk == 'horizontal wheel'
     or lk == 'molette horizontale' or lk == 'molette horiz.' then
    g.input = 'HWheel'; return g
  end
  local fn = lk:match('^f(%d%d?)$')
  if fn then
    fn = tonumber(fn)
    if fn < 1 or fn > 24 then return nil end
    g.code = 0x70 + fn - 1; return g
  end
  if NAMED[lk] then g.code = NAMED[lk]; return g end
  if lk:find('lock', 1, true) or lk:find('verr', 1, true) then return nil end
  local pad = keypad_key(lk)
  if pad == 0 then return nil end
  g.code = pad
  return g
end

-- ---------------------------------------------------------------------------
-- The live part: reaper-kb.ini, read again once it stopped changing, and
-- REAPER's own list of the view actions' shortcuts.

local function read_file(path)
  local f = io.open(path, 'rb')
  if not f then return nil end
  local t = f:read('a')
  f:close()
  return t
end

local function file_size(path)
  local f = io.open(path, 'rb')
  if not f then return -1 end
  local n = f:seek('end')
  f:close()
  return n or -1
end

local function reaper_listed()
  local out, asked = {}, {}
  if not (reaper.CountActionShortcuts and reaper.GetActionShortcutDesc) then return out, asked end
  local section = reaper.SectionFromUniqueID and reaper.SectionFromUniqueID(0) or 0
  for _, cmd in ipairs(M.VIEW_COMMANDS) do
    local name = reaper.kbd_getTextFromCmd and reaper.kbd_getTextFromCmd(cmd, section) or 'x'
    if name and name ~= '' then
      asked[#asked + 1] = tostring(cmd)
      local n = reaper.CountActionShortcuts(section, cmd) or 0
      for i = 0, math.min(n, 64) - 1 do
        local ok, desc = reaper.GetActionShortcutDesc(section, cmd, i)
        if ok and desc and desc ~= '' then
          local g = M.parse_shortcut_desc(desc)
          if g then out[#out + 1] = { cmd = tostring(cmd), g = g } end
        end
      end
    end
  end
  return out, asked
end

-- The six rows of RAV's "View: scroll and zoom", all linked to REAPER.
-- map.wheel[mods] / map.hwheel[mods] = { row, reversed, page }; map.keys =
-- { { key, row } }.
local function resolve(k)
  local map = { wheel = {}, hwheel = {}, keys = {} }
  for i = 0, 7 do
    local w, h = k.wheel[i], k.hwheel[i]
    if w then map.wheel[i] = { row = w.action, reversed = w.reversed, page = w.page } end
    if h then map.hwheel[i] = { row = h.action, reversed = h.reversed, page = h.page } end
  end
  for _, b in ipairs(k.zoom_in) do map.keys[#map.keys + 1] = { key = b, row = 'ZoomIn' } end
  for _, b in ipairs(k.zoom_out) do map.keys[#map.keys + 1] = { key = b, row = 'ZoomOut' } end
  return map
end

local live = { size = nil, seen = nil, seen_at = 0, checked_at = -1, listed_at = -1,
               text = nil, listed = {}, asked = {}, map = nil, keymap = nil }

local function rebuild()
  local k = M.parse(live.text)
  k.listed, k.looked_up = live.listed, live.asked
  M.apply_listed(k)
  live.keymap = k
  live.map = resolve(k)
end

-- The map in force. The file's size is checked once a second; a new size is
-- read once it has not moved for a second (REAPER may be writing it).
-- REAPER's own list is asked again every two seconds.
function M.current(now)
  local path = reaper.GetResourcePath() .. '/reaper-kb.ini'
  local dirty = false
  if live.map == nil then
    live.size = file_size(path)
    live.text = read_file(path)
    live.listed, live.asked = reaper_listed()
    live.checked_at, live.listed_at = now, now
    dirty = true
  else
    if now - live.checked_at >= 1.0 then
      live.checked_at = now
      local sz = file_size(path)
      if sz ~= live.size then
        if live.seen ~= sz then live.seen, live.seen_at = sz, now
        elseif now - live.seen_at >= 1.0 then
          live.size, live.seen = sz, nil
          live.text = read_file(path)
          dirty = true
        end
      else
        live.seen = nil
      end
    end
    if now - live.listed_at >= 2.0 then
      live.listed_at = now
      local l, a = reaper_listed()
      local sig_old, sig_new = {}, {}
      for _, e in ipairs(live.listed) do sig_old[#sig_old + 1] = e.cmd .. e.g.input .. e.g.code .. e.g.mods end
      for _, e in ipairs(l) do sig_new[#sig_new + 1] = e.cmd .. e.g.input .. e.g.code .. e.g.mods end
      if table.concat(sig_old, ',') ~= table.concat(sig_new, ',') then
        live.listed, live.asked = l, a
        dirty = true
      end
    end
  end
  if dirty then rebuild() end
  return live.map
end

-- ---------------------------------------------------------------------------
-- One frame's input -> the view's moves (RAV's ViewNavStepFor, 13-61).
-- `wheel`: Dear ImGui's io.MouseWheel (> 0 up); `hwheel`: io.MouseWheelH
-- (> 0 LEFT, turned back to Windows' sign here). REAPER's signs: the wheel up
-- and the horizontal wheel right both count forward -- zoom in, scroll right
-- (later), scroll up; a reversed command the other way. A key: zoom in / out
-- by two notches.
-- Step signs: zoom > 0 = in; scroll > 0 = right (later) / down.

local function add_wheel(s, w, d)
  if not w or d == 0 then return end
  if w.reversed then d = -d end
  if w.row == 'ZoomH' then s.zoom_h = s.zoom_h + d
  elseif w.row == 'ZoomV' then s.zoom_v = s.zoom_v + d
  elseif w.row == 'ScrollH' then
    if w.page then s.scroll_h_pages = s.scroll_h_pages + d else s.scroll_h = s.scroll_h + d end
  elseif w.row == 'ScrollV' then
    if w.page then s.scroll_v_pages = s.scroll_v_pages - d else s.scroll_v = s.scroll_v - d end
  end
end

function M.step(map, mods, wheel, hwheel, key_rows)
  local s = { zoom_h = 0, scroll_h = 0, scroll_h_pages = 0, zoom_v = 0, scroll_v = 0, scroll_v_pages = 0 }
  add_wheel(s, map.wheel[mods & 7], wheel or 0)
  add_wheel(s, map.hwheel[mods & 7], -(hwheel or 0))
  for _, row in ipairs(key_rows or {}) do
    if row == 'ZoomIn' then s.zoom_h = s.zoom_h + 2
    elseif row == 'ZoomOut' then s.zoom_h = s.zoom_h - 2 end
  end
  return s
end

-- "Ctrl+Shift+Alt+" as RAV orders them.
local function mods_text(m)
  return ((m & M.MOD_CTRL) ~= 0 and 'Ctrl+' or '') .. ((m & M.MOD_SHIFT) ~= 0 and 'Shift+' or '')
      .. ((m & M.MOD_ALT) ~= 0 and 'Alt+' or '')
end

-- The first wheel gesture of a row, "Alt+Wheel", or nil.
function M.wheel_hint(map, row)
  for i = 0, 7 do
    if map.wheel[i] and map.wheel[i].row == row and not map.wheel[i].page then return mods_text(i) .. 'Wheel' end
  end
  for i = 0, 7 do
    if map.hwheel[i] and map.hwheel[i].row == row and not map.hwheel[i].page then return mods_text(i) .. 'H-wheel' end
  end
  return nil
end

return M
