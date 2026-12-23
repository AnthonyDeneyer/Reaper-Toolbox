-- @noindex
-- DM_UI.lua -- the look of DM-XYZ-Pad, for every ReaImGui tool.
-- Source: the DemuteReaImGui repository. A tool holds a copy, put there by its
-- sync.ps1: change the source, never the copy.
--
-- One line in a script and its windows take the look; its drawing code does
-- not change:
--
--   local dir = debug.getinfo(1, 'S').source:match('^@?(.*[\\/])')
--   local UI = dofile(dir .. '../Lib/DM_UI.lua')
--   local ImGui = UI.imgui('0.10')          -- in place of require('imgui')('0.10')
--
-- or, for a script written with reaper.ImGui_*:
--
--   local reaper = UI.wrap_reaper(reaper)
--
-- What changes by itself: Begin / End lay the palette, the radii and Segoe UI
-- around the outermost window; Button and SmallButton get their discreet edge;
-- Combo and BeginCombo get the XYZ Pad's arrow box. Everything else is ImGui's.
-- UI.* below adds the looks a script has to ask for (primary button, section,
-- segmented control...) and UI.P, the colours to draw by hand with.
--
-- The colours are the XYZ Pad's own: <resources>/DM-XYZ-Pad/theme.txt, read
-- again while the tool runs, or the defaults when there is no such file.
-- Reference: DM-XYZ-Pad, lib/core/palette.lua, lib/ui/theme.lua, lib/ui/widgets.lua.
--
-- Scripts must target ReaImGui API 0.9 or later (End only when Begin is true).

local r = reaper
local M = {}

M.VERSION = '1.0.0'

---------------------------------------------------------------------------
-- Palette
---------------------------------------------------------------------------

local DEFAULTS = {
  hue           = 0,             -- degrees, turns every colour below
  bg            = 0x121317FF,
  surface       = 0x191B20FF,
  raised        = 0x20232AFF,
  button        = 0x282C34FF,
  field         = 0x2E313EFF,
  stroke        = 0x2B2F37FF,
  stroke_strong = 0x3A3F49FF,
  selected_row  = 0x282C34FF,
  text          = 0xE7E9EEFF,
  muted         = 0x8B919CFF,
  faint         = 0x5D636EFF,
  accent        = 0x5B8CFFFF,
  accent_soft   = 0x5B8CFF29,    -- an engaged button
  hover         = 0.05,          -- how far a hover lightens its base
  press         = -0.05,         -- how far a press darkens it
}
local OFFSETS = { hue = { 0, 360 }, hover = { 0, 1 }, press = { -1, 0 } }

-- Not part of the theme: a status reads the same whatever the colours.
local FIXED = {
  ok = 0x4CC38AFF, warn = 0xE3B341FF, error = 0xF0645AFF,
  white = 0xFFFFFFFF, clear = 0x00000000,
}

M.RADIUS_LG, M.RADIUS_MD, M.RADIUS_SM = 10.0, 7.0, 5.0
M.FONT_FAMILY, M.FONT_SIZE = 'Segoe UI', 12
M.THEME_FILE = r.GetResourcePath() .. '/DM-XYZ-Pad/theme.txt'

local COMBO_ARROW_STEP = 0.15
local HOVER, PRESS = DEFAULTS.hover, DEFAULTS.press

-- The colours of the day, 0xRRGGBBAA. Filled again in place when the theme
-- changes: read UI.P.accent when drawing rather than keeping a copy.
M.P = {}
local P = M.P

function M.with_alpha(c, a) return (c & 0xFFFFFF00) | (a & 0xFF) end

-- Toward white (k > 0) or black (k < 0); lightening also raises the alpha of
-- a translucent colour.
function M.shade(c, k)
  local out = c & 0xFF
  if k > 0 then out = math.floor(out + (255 - out) * k + 0.5) end
  for shift = 8, 24, 8 do
    local v = (c >> shift) & 0xFF
    v = k >= 0 and v + (255 - v) * k or v * (1 + k)
    out = out | (math.floor(v + 0.5) << shift)
  end
  return out
end

function M.hover_of(c) return M.shade(c, HOVER) end
function M.active_of(c) return M.shade(c, PRESS) end

-- A translucent colour laid over an opaque one, made opaque.
function M.over(c, under)
  local a = (c & 0xFF) / 255
  local out = 0xFF
  for shift = 8, 24, 8 do
    local f, u = (c >> shift) & 0xFF, (under >> shift) & 0xFF
    out = out | (math.floor(u + (f - u) * a + 0.5) << shift)
  end
  return out
end

-- `c` with its hue turned by `deg`: saturation, value and alpha kept.
local function rotate(c, deg)
  local red, g, b = (c >> 24) & 0xFF, (c >> 16) & 0xFF, (c >> 8) & 0xFF
  local max, min = math.max(red, g, b), math.min(red, g, b)
  if deg % 360 == 0 or max == min then return c end
  local d, h = max - min, nil
  if max == red then h = 60 * (((g - b) / d) % 6)
  elseif max == g then h = 60 * ((b - red) / d + 2)
  else h = 60 * ((red - g) / d + 4) end
  h = (h + deg) % 360
  local x = math.floor(min + d * (1 - math.abs((h / 60) % 2 - 1)) + 0.5)
  if h < 60 then red, g, b = max, x, min
  elseif h < 120 then red, g, b = x, max, min
  elseif h < 180 then red, g, b = min, max, x
  elseif h < 240 then red, g, b = min, x, max
  elseif h < 300 then red, g, b = x, min, max
  else red, g, b = max, min, x end
  return (red << 24) | (g << 16) | (b << 8) | (c & 0xFF)
end

-- The text of theme.txt as a full set of roles: `token=RRGGBBAA`, or a decimal
-- for the offsets. What cannot be read keeps its default.
local function decode(text)
  local roles = {}
  for k, v in pairs(DEFAULTS) do roles[k] = v end
  text = (text or ''):gsub('^\239\187\191', ''):gsub('\r\n?', '\n')
  for line in text:gmatch('[^\n]+') do
    local k, v = line:match('^%s*([%w_]+)%s*=%s*(%S+)%s*$')
    local range = k and OFFSETS[k]
    if range then
      local n = tonumber((v:gsub(',', '.')))
      if n and n == n then
        roles[k] = k == 'hue' and n % 360 or math.max(range[1], math.min(range[2], n))
      end
    elseif k and DEFAULTS[k] and v:match('^%x%x%x%x%x%x%x%x$') then
      roles[k] = tonumber(v, 16)
    end
  end
  return roles
end

local COLOURS, BUTTON_EDGE, FLAT, ENGAGED, PRIMARY, SEGMENT, SEGMENT_ON
local COMBO_ARROW, PANEL

local function fill(c, text)
  return {
    { 'Col_Button',        c },
    { 'Col_ButtonHovered', M.hover_of(c) },
    { 'Col_ButtonActive',  M.active_of(c) },
    text and { 'Col_Text', text } or nil,
  }
end

local function apply(roles)
  HOVER, PRESS = roles.hover, roles.press
  for k, v in pairs(roles) do
    if not OFFSETS[k] then P[k] = rotate(v, roles.hue) end
  end
  for k, v in pairs(FIXED) do P[k] = v end

  local hover, active = M.hover_of, M.active_of
  local grip = M.with_alpha(P.stroke, 0x40)
  COLOURS = {
    { 'Col_WindowBg',             P.bg },
    { 'Col_ChildBg',              P.surface },
    { 'Col_PopupBg',              P.raised },
    { 'Col_MenuBarBg',            P.surface },
    { 'Col_Border',               P.stroke },
    { 'Col_Text',                 P.text },
    { 'Col_TextDisabled',         P.muted },
    { 'Col_FrameBg',              P.field },
    { 'Col_FrameBgHovered',       hover(P.field) },
    { 'Col_FrameBgActive',        active(P.field) },
    { 'Col_TitleBg',              P.bg },
    { 'Col_TitleBgActive',        P.surface },
    { 'Col_TitleBgCollapsed',     P.bg },
    { 'Col_Button',               P.button },
    { 'Col_ButtonHovered',        hover(P.button) },
    { 'Col_ButtonActive',         active(P.button) },
    { 'Col_Header',               P.raised },
    { 'Col_HeaderHovered',        hover(P.raised) },
    { 'Col_HeaderActive',         active(P.raised) },
    { 'Col_CheckMark',            P.accent },
    { 'Col_SliderGrab',           P.accent },
    { 'Col_SliderGrabActive',     active(P.accent) },
    { 'Col_Tab',                  P.surface },
    { 'Col_TabHovered',           hover(P.surface) },
    { 'Col_TabSelected',          P.raised },
    { 'Col_Separator',            P.stroke },
    { 'Col_SeparatorHovered',     hover(P.stroke) },
    { 'Col_SeparatorActive',      active(P.stroke) },
    { 'Col_ScrollbarBg',          P.clear },
    { 'Col_ScrollbarGrab',        P.stroke_strong },
    { 'Col_ScrollbarGrabHovered', hover(P.stroke_strong) },
    { 'Col_ScrollbarGrabActive',  active(P.stroke_strong) },
    { 'Col_ResizeGrip',           grip },
    { 'Col_ResizeGripHovered',    hover(grip) },
    { 'Col_ResizeGripActive',     active(grip) },
    -- What the XYZ Pad does not use and would stay ImGui's blue or grey.
    { 'Col_TabSelectedOverline',  P.accent },
    { 'Col_TextSelectedBg',       M.with_alpha(P.accent, 0x59) },
    { 'Col_DragDropTarget',       P.accent },
    { 'Col_NavCursor',            P.accent },
    { 'Col_PlotHistogram',        P.accent },
    { 'Col_PlotLines',            P.accent },
    { 'Col_TableHeaderBg',        P.raised },
    { 'Col_TableBorderStrong',    P.stroke_strong },
    { 'Col_TableBorderLight',     P.stroke },
    { 'Col_TableRowBgAlt',        0xFFFFFF05 },
  }
  BUTTON_EDGE = { { 'Col_Border', P.stroke } }
  ENGAGED = fill(P.accent_soft)
  PRIMARY = fill(P.accent, P.white)
  -- No fill at rest; an overlay as strong as the offsets under the mouse.
  FLAT = {
    { 'Col_Button',        P.clear },
    { 'Col_ButtonHovered', 0xFFFFFF00 | math.floor(HOVER * 255 + 0.5) },
    { 'Col_ButtonActive',  math.floor(-PRESS * 255 + 0.5) },
  }
  SEGMENT = fill(P.bg)
  SEGMENT_ON = fill(M.over(P.accent_soft, P.bg))
  COMBO_ARROW = M.shade(P.field, COMBO_ARROW_STEP)
  PANEL = { { 'Col_ChildBg', P.raised } }
end

local STYLE_VARS = {
  { 'StyleVar_WindowRounding',    M.RADIUS_LG },
  { 'StyleVar_ChildRounding',     M.RADIUS_LG },
  { 'StyleVar_PopupRounding',     M.RADIUS_LG },
  { 'StyleVar_FrameRounding',     M.RADIUS_MD },
  { 'StyleVar_GrabRounding',      M.RADIUS_SM },
  { 'StyleVar_TabRounding',       M.RADIUS_SM },
  { 'StyleVar_ScrollbarRounding', M.RADIUS_SM },
  { 'StyleVar_WindowPadding',     10.0, 10.0 },
  { 'StyleVar_FrameBorderSize',   0.0 },
}
local EDGE    = { { 'StyleVar_FrameBorderSize', 1.0 } }
local NO_EDGE = { { 'StyleVar_FrameBorderSize', 0.0 } }

-- Reads the theme's file, at most once a second, and lays it when it changed.
local theme_text, next_read
local function follow_theme()
  local now = r.time_precise()
  if next_read and now < next_read then return end
  next_read = now + 1
  local f = io.open(M.THEME_FILE, 'r')
  local text = f and f:read('a') or ''
  if f then f:close() end
  if text ~= theme_text then
    theme_text = text
    apply(decode(text))
  end
end
follow_theme()

---------------------------------------------------------------------------
-- The library's own ImGui: always the 0.10 API, whichever the script uses.
---------------------------------------------------------------------------

local API = '0.10'
local G -- also UI.raw: the module without the look, for a widget drawn its own way

local function load_imgui(version)
  local path = r.ImGui_GetBuiltinPath() .. '/?.lua'
  if not package.path:find(path, 1, true) then package.path = path .. ';' .. package.path end
  return require('imgui')(version)
end

-- The value of a name, or nil: ReaImGui's module raises on a name it lacks.
local symbols = {}
local function sym(name)
  local v = symbols[name]
  if v == nil then
    local ok, value = pcall(function() return G[name] end)
    v = ok and value or false
    symbols[name] = v
  end
  return v or nil
end

local function push(ctx, colours, vars)
  local nc, nv = 0, 0
  for _, one in ipairs(colours or {}) do
    local id = sym(one[1])
    if id then G.PushStyleColor(ctx, id, one[2]); nc = nc + 1 end
  end
  for _, one in ipairs(vars or {}) do
    local id = sym(one[1])
    if id then
      if one[3] then G.PushStyleVar(ctx, id, one[2], one[3])
      else G.PushStyleVar(ctx, id, one[2]) end
      nv = nv + 1
    end
  end
  return nc, nv
end

local function pop(ctx, nc, nv)
  if nv > 0 then G.PopStyleVar(ctx, nv) end
  if nc > 0 then G.PopStyleColor(ctx, nc) end
end

-- Calls fn(ctx, ...) under a look, and returns what it returns.
local function styled(colours, vars, fn, ctx, ...)
  local nc, nv = push(ctx, colours, vars)
  local out = table.pack(fn(ctx, ...))
  pop(ctx, nc, nv)
  return table.unpack(out, 1, out.n)
end

-- Colours { { 'Col_X', colour } } and variables { { 'StyleVar_X', a, b } } of a
-- tool's own. `push` returns the two counts `pop` takes back.
M.push, M.pop, M.sym = push, pop, sym

-- A tool's own spacings, laid over the theme's at every Begin: a variable the
-- tool pushes itself before Begin would be hidden by the theme's.
local tool_vars = {}
function M.style(vars) tool_vars = vars or {} end

-- Per context: its font, and how many windows are open around the cursor.
local contexts = {}
local function state_of(ctx)
  local st = contexts[ctx]
  if not st then
    st = { depth = 0, nc = 0, nv = 0, font = G.CreateFont(M.FONT_FAMILY) }
    G.Attach(ctx, st.font)
    contexts[ctx] = st
  end
  return st
end

local function push_theme(ctx, st)
  follow_theme()
  st.nc, st.nv = push(ctx, COLOURS, STYLE_VARS)
  local _, own = push(ctx, nil, tool_vars)
  st.nv = st.nv + own
  G.PushFont(ctx, st.font, M.FONT_SIZE)
end

local function pop_theme(ctx, st)
  G.PopFont(ctx)
  pop(ctx, st.nc, st.nv)
end

---------------------------------------------------------------------------
-- The functions that take the look by themselves
---------------------------------------------------------------------------

-- The combo's body keeps its fill when hovered; its arrow's box is a step
-- lighter, and lights only under the mouse.
local function combo_colours(ctx)
  local x, y = G.GetCursorScreenPos(ctx)
  local w, h = G.CalcItemWidth(ctx), G.GetFrameHeight(ctx)
  local mx, my = G.GetMousePos(ctx)
  local on_arrow = mx >= x + w - h and mx < x + w and my >= y and my < y + h
  return {
    { 'Col_FrameBgHovered', P.field },
    { 'Col_Button',         COMBO_ARROW },
    { 'Col_ButtonHovered',  on_arrow and M.hover_of(COMBO_ARROW) or COMBO_ARROW },
  }
end

-- `get(name)` gives the script's own version of an ImGui function.
local function overrides(get)
  local raw = {}
  for _, name in ipairs({ 'CreateContext', 'Begin', 'End', 'Button', 'SmallButton',
                          'Combo', 'BeginCombo' }) do
    raw[name] = get(name)
  end
  local O = {}

  function O.CreateContext(...)
    local ctx = raw.CreateContext(...)
    state_of(ctx)
    return ctx
  end

  -- The theme goes around the outermost window; a window opened inside another
  -- one already has it, along with what the script pushed there.
  function O.Begin(ctx, ...)
    local st = state_of(ctx)
    if st.depth == 0 then push_theme(ctx, st) end
    local visible, open = raw.Begin(ctx, ...)
    if visible then
      st.depth = st.depth + 1
    elseif st.depth == 0 then
      pop_theme(ctx, st)
    end
    return visible, open
  end

  function O.End(ctx)
    local st = state_of(ctx)
    raw.End(ctx)
    st.depth = st.depth - 1
    if st.depth == 0 then pop_theme(ctx, st) end
  end

  function O.Button(ctx, ...) return styled(BUTTON_EDGE, EDGE, raw.Button, ctx, ...) end
  function O.SmallButton(ctx, ...) return styled(BUTTON_EDGE, EDGE, raw.SmallButton, ctx, ...) end
  function O.Combo(ctx, ...) return styled(combo_colours(ctx), nil, raw.Combo, ctx, ...) end
  function O.BeginCombo(ctx, ...) return styled(combo_colours(ctx), nil, raw.BeginCombo, ctx, ...) end
  return O
end

-- The ImGui module of `version`, themed. Raises as require('imgui') does when
-- ReaImGui is too old.
function M.imgui(version)
  G = G or load_imgui(API)
  M.raw = G
  local ImGui = load_imgui(version or API)
  return setmetatable(overrides(function(name) return ImGui[name] end), { __index = ImGui })
end

-- The `reaper` table with its ImGui_* functions themed. Without ReaImGui, the
-- table as it is: the script's own check still runs.
function M.wrap_reaper(rpr)
  if not rpr.ImGui_GetBuiltinPath then return rpr end
  G = G or load_imgui(API)
  M.raw = G
  local out = {}
  for name, fn in pairs(overrides(function(name) return rpr['ImGui_' .. name] end)) do
    out['ImGui_' .. name] = fn
  end
  return setmetatable(out, { __index = rpr })
end

---------------------------------------------------------------------------
-- The looks to ask for. All take the ImGui context first.
---------------------------------------------------------------------------

-- The one action a window leads with: the full accent.
function M.primary_button(ctx, label, w, h)
  return styled(PRIMARY, NO_EDGE, G.Button, ctx, label, w or 0, h or 0)
end

-- A button that stays lit while what it names is on.
function M.toggle_button(ctx, label, engaged, w, h)
  local nc, nv = push(ctx, BUTTON_EDGE, EDGE)
  if engaged then nc = nc + push(ctx, ENGAGED) end
  local clicked = G.Button(ctx, label, w or 0, h or 0)
  pop(ctx, nc, nv)
  return clicked
end

-- No fill until hovered: an icon, a close.
function M.flat_button(ctx, label, w, h, engaged)
  return styled(engaged and ENGAGED or FLAT, NO_EDGE, G.Button, ctx, label, w or 0, h or 0)
end

-- What a widget with no fill lights with: its hover, its press.
function M.overlays() return FLAT[2][2], FLAT[3][2] end

-- One choice among a few, side by side in a well. `options` is a list of
-- labels, `current` an index. Returns changed, index.
function M.segmented(ctx, id, options, current)
  local cell = 0
  for _, label in ipairs(options) do cell = math.max(cell, (G.CalcTextSize(ctx, label)) + 22) end
  local x, y = G.GetCursorScreenPos(ctx)
  local w, h = cell * #options + 4, G.GetFrameHeight(ctx)
  local dl = G.GetWindowDrawList(ctx)
  G.DrawList_AddRectFilled(dl, x, y, x + w, y + h, P.bg, M.RADIUS_MD)
  G.DrawList_AddRect(dl, x, y, x + w, y + h, P.stroke, M.RADIUS_MD)
  local picked = current
  G.BeginGroup(ctx)
  G.PushID(ctx, id)
  for i, label in ipairs(options) do
    G.SetCursorScreenPos(ctx, x + 2 + (i - 1) * cell, y + 2)
    if styled(i == current and SEGMENT_ON or SEGMENT, NO_EDGE, G.Button, ctx,
              label .. '##' .. i, cell, h - 4) then
      picked = i
    end
  end
  G.PopID(ctx)
  -- The group ends on the well's own box, so the next item lines up with it.
  G.SetCursorScreenPos(ctx, x, y)
  G.Dummy(ctx, w, h)
  G.EndGroup(ctx)
  return picked ~= current, picked
end

function M.rule(ctx, width)
  width = width or (G.GetContentRegionAvail(ctx))
  local x, y = G.GetCursorScreenPos(ctx)
  G.DrawList_AddLine(G.GetWindowDrawList(ctx), x, y, x + width, y, M.with_alpha(P.text, 0x30), 1.0)
  G.Dummy(ctx, width, 4)
end

-- A heading: the title in capitals, muted, over a rule.
function M.section(ctx, title, width)
  G.TextDisabled(ctx, title:upper())
  M.rule(ctx, width)
end

-- A region a step lighter, padded, with a faint edge. `h` 0 fits its content.
-- `fn(inner_width)` draws in it.
function M.panel(ctx, id, w, h, fn)
  if not w or w <= 0 then w = G.GetContentRegionAvail(ctx) end
  h = h or 0
  local flags = G.ChildFlags_AlwaysUseWindowPadding
  if h == 0 then flags = flags | G.ChildFlags_AutoResizeY end
  local x, y = G.GetCursorScreenPos(ctx)
  if styled(PANEL, nil, G.BeginChild, ctx, id, w, h, flags) then
    fn((G.GetContentRegionAvail(ctx)))
    G.EndChild(ctx)
  end
  local _, real_h = G.GetItemRectSize(ctx)
  G.DrawList_AddRect(G.GetWindowDrawList(ctx), x, y, x + w, y + real_h,
                     M.with_alpha(P.text, 0x30), M.RADIUS_LG)
end

-- The tooltip of the item just drawn, even when it is disabled.
function M.help(ctx, text)
  if text and G.IsItemHovered(ctx, G.HoveredFlags_AllowWhenDisabled | G.HoveredFlags_DelayNormal) then
    G.SetTooltip(ctx, text)
  end
end

-- The width of a button sized to its label.
function M.button_w(ctx, label)
  local pad = G.GetStyleVar(ctx, G.StyleVar_FramePadding)
  return G.CalcTextSize(ctx, label) + 2 * pad
end

-- The XYZ Pad's twelve curve colours, by a 1-based index that wraps.
M.CURVES = {
  0xDD5F5FFF, 0x5FDDDDFF, 0xDDDD5FFF, 0x5F5FDDFF, 0x5FDD5FFF, 0xDD5FDDFF,
  0xDD9E5FFF, 0x5F9EDDFF, 0x9EDD5FFF, 0x9E5FDDFF, 0x5FDD9EFF, 0xDD5F9EFF,
}
function M.curve_colour(i) return M.CURVES[(i - 1) % #M.CURVES + 1] end

return M
-- DemuteReaImGui copy: 1.0.0 84f54ddc79ef6b31
