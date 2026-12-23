-- sheet/theme.lua -- DM-XYZ-Pad's look (lib/ui/theme.lua and
-- lib/core/palette.lua, the designer's mock-up validated on 2026-09-30):
-- neutral greys from #121317 to #282c34, text #e7e9ee / #8b919c, one accent
-- #5b8cff, radii of 10, 7 and 5 px, Segoe UI at 12. A field, a checkbox and a
-- combo are filled with no edge; a button has the Button fill and a discreet
-- 1 px edge in `stroke`; a hover is its base 5 % lighter, a press 5 % darker.
-- The palette is the XYZ Pad's defaults, fixed here (no theme editor).

local M = {}

M.HOVER_STEP, M.ACTIVE_STEP = 0.05, -0.05

M.P = {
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
  accent_soft   = 0x5B8CFF29,
  clear         = 0x00000000,
}
local P = M.P

-- The score's own colours: ink on the window's grey.
M.SCORE = {
  ink       = 0xD9DCE3FF,
  staff     = 0x6B717CFF,
  barline   = 0x7A808BFF,
  ledger    = 0x8B919CFF,
  header_bg = 0x121317F2,
  label     = 0xE7E9EEFF,
  playhead  = 0x5B8CFFFF,
  editcur   = 0xE3B341CC,
  ruler_bg  = 0x191B20FF,
  ruler_txt = 0x8B919CFF,
  ruler_sig = 0xE7E9EEFF,
  measure_alt = 0xFFFFFF05,
}

function M.with_alpha(c, a) return (c & 0xFFFFFF00) | (a & 0xFF) end

-- r, g and b toward white (k > 0) or black (k < 0) by |k|; lightening also
-- raises a translucent colour's alpha (ui/theme's `shade`).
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
function M.hover_of(c) return M.shade(c, M.HOVER_STEP) end
function M.active_of(c) return M.shade(c, M.ACTIVE_STEP) end

M.RADIUS_LG, M.RADIUS_MD, M.RADIUS_SM = 10.0, 7.0, 5.0

local function colours()
  return {
    { 'Col_WindowBg', P.bg }, { 'Col_ChildBg', P.surface }, { 'Col_PopupBg', P.raised },
    { 'Col_Border', P.stroke }, { 'Col_Separator', P.stroke },
    { 'Col_Text', P.text }, { 'Col_TextDisabled', P.muted },
    { 'Col_FrameBg', P.field }, { 'Col_FrameBgHovered', M.hover_of(P.field) },
    { 'Col_FrameBgActive', M.active_of(P.field) },
    { 'Col_TitleBg', P.bg }, { 'Col_TitleBgActive', P.surface }, { 'Col_TitleBgCollapsed', P.bg },
    { 'Col_Button', P.button }, { 'Col_ButtonHovered', M.hover_of(P.button) },
    { 'Col_ButtonActive', M.active_of(P.button) },
    { 'Col_Header', P.raised }, { 'Col_HeaderHovered', M.hover_of(P.raised) },
    { 'Col_HeaderActive', M.active_of(P.raised) },
    { 'Col_CheckMark', P.accent }, { 'Col_SliderGrab', P.accent }, { 'Col_SliderGrabActive', M.active_of(P.accent) },
    { 'Col_Tab', P.surface }, { 'Col_TabHovered', M.hover_of(P.surface) }, { 'Col_TabSelected', P.raised },
    { 'Col_ScrollbarBg', P.clear }, { 'Col_ScrollbarGrab', P.stroke_strong },
    { 'Col_ScrollbarGrabHovered', M.hover_of(P.stroke_strong) },
    { 'Col_ScrollbarGrabActive', M.active_of(P.stroke_strong) },
    { 'Col_ResizeGrip', M.with_alpha(P.stroke, 0x40) },
    { 'Col_ResizeGripHovered', M.hover_of(M.with_alpha(P.stroke, 0x40)) },
    { 'Col_ResizeGripActive', M.active_of(M.with_alpha(P.stroke, 0x40)) },
    { 'Col_SeparatorHovered', M.hover_of(P.stroke) }, { 'Col_SeparatorActive', M.active_of(P.stroke) },
  }
end

M.STYLE_VARS = {
  { 'StyleVar_WindowRounding', { M.RADIUS_LG } },
  { 'StyleVar_ChildRounding', { M.RADIUS_LG } },
  { 'StyleVar_PopupRounding', { M.RADIUS_LG } },
  { 'StyleVar_FrameRounding', { M.RADIUS_MD } },
  { 'StyleVar_GrabRounding', { M.RADIUS_SM } },
  { 'StyleVar_ScrollbarRounding', { M.RADIUS_SM } },
  { 'StyleVar_WindowPadding', { 10.0, 10.0 } },
  { 'StyleVar_FrameBorderSize', { 0.0 } },
}

-- A name this build of ReaImGui lacks is skipped: reading a missing name off
-- the shim raises, so it is asked under pcall.
local function sym(ImGui, name)
  local ok, v = pcall(function() return ImGui[name] end)
  if ok then return v end
  return nil
end

local function push_lists(ImGui, ctx, colour_list, var_list)
  local c, v = 0, 0
  for _, one in ipairs(colour_list or {}) do
    local id = sym(ImGui, one[1])
    if id ~= nil then ImGui.PushStyleColor(ctx, id, one[2]); c = c + 1 end
  end
  for _, one in ipairs(var_list or {}) do
    local id, val = sym(ImGui, one[1]), one[2]
    if id ~= nil then
      if #val == 2 then ImGui.PushStyleVar(ctx, id, val[1], val[2]) else ImGui.PushStyleVar(ctx, id, val[1]) end
      v = v + 1
    end
  end
  return c, v
end

function M.pop(ImGui, ctx, c, v)
  if (v or 0) > 0 then ImGui.PopStyleVar(ctx, v) end
  if (c or 0) > 0 then ImGui.PopStyleColor(ctx, c) end
end

function M.push(ImGui, ctx) return push_lists(ImGui, ctx, colours(), M.STYLE_VARS) end

local ENGAGED = {
  { 'Col_Button', P.accent_soft }, { 'Col_ButtonHovered', M.hover_of(P.accent_soft) },
  { 'Col_ButtonActive', M.active_of(P.accent_soft) },
}
local FLAT = {
  { 'Col_Button', P.clear },
  { 'Col_ButtonHovered', 0xFFFFFF00 | math.floor(M.HOVER_STEP * 255 + 0.5) },
  { 'Col_ButtonActive', 0x00000000 | math.floor(-M.ACTIVE_STEP * 255 + 0.5) },
}

-- ---------------------------------------------------------------------------
-- Widgets (ui/widgets): every button, checkbox and combo goes through here.

-- A button with its edge; `engaged` gives the accent's tint.
function M.button(ImGui, ctx, label, w, h, engaged)
  local c, v = push_lists(ImGui, ctx, { { 'Col_Border', P.stroke } }, { { 'StyleVar_FrameBorderSize', { 1.0 } } })
  if engaged then c = c + push_lists(ImGui, ctx, ENGAGED, {}) end
  local clicked = ImGui.Button(ctx, label, w or 0, h or 0)
  M.pop(ImGui, ctx, c, v)
  return clicked
end

-- A flat button: no fill until hovered (an icon, a list's tool).
function M.flat_button(ImGui, ctx, label, w, h, engaged)
  local c, v = push_lists(ImGui, ctx, engaged and ENGAGED or FLAT, { { 'StyleVar_FrameBorderSize', { 0.0 } } })
  local clicked = ImGui.Button(ctx, label, w or 0, h or 0)
  M.pop(ImGui, ctx, c, v)
  return clicked
end

function M.button_w(ImGui, ctx, label)
  local pad = ImGui.GetStyleVar(ctx, ImGui.StyleVar_FramePadding)
  return ImGui.CalcTextSize(ctx, label) + 2 * pad
end

M.COMBO_ARROW_STEP = 0.15

-- The XYZ Pad's combo: the body keeps its fill when hovered; the arrow's box a
-- fixed step lighter, and the hover step more only under the mouse.
function M.begin_combo(ImGui, ctx, id, preview, width)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local _, pad_y = ImGui.GetStyleVar(ctx, ImGui.StyleVar_FramePadding)
  local box = ImGui.GetTextLineHeight(ctx) + 2 * (tonumber(pad_y) or 0)
  local mx, my = ImGui.GetMousePos(ctx)
  local on_arrow = mx >= x + width - box and mx < x + width and my >= y and my < y + box
  local arrow = M.shade(P.field, M.COMBO_ARROW_STEP)
  local c = push_lists(ImGui, ctx, {
    { 'Col_FrameBgHovered', P.field }, { 'Col_Button', arrow },
    { 'Col_ButtonHovered', on_arrow and M.hover_of(arrow) or arrow },
  }, {})
  ImGui.SetNextItemWidth(ctx, width)
  local open = ImGui.BeginCombo(ctx, id, tostring(preview))
  M.pop(ImGui, ctx, c, 0)
  return open
end

function M.checkbox(ImGui, ctx, label, value)
  return ImGui.Checkbox(ctx, label, value)
end

-- A section heading: the title in capitals, muted, over a rule.
function M.section(ImGui, ctx, title, width)
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, P.muted)
  ImGui.Text(ctx, title:upper())
  ImGui.PopStyleColor(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  ImGui.DrawList_AddLine(ImGui.GetWindowDrawList(ctx), x, y, x + width, y, M.with_alpha(P.stroke_strong, 0xC0), 1.0)
  ImGui.Dummy(ctx, width, 4)
end

function M.muted_text(ImGui, ctx, text)
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, P.muted)
  ImGui.Text(ctx, text)
  ImGui.PopStyleColor(ctx)
end

function M.tooltip(ImGui, ctx, text)
  if ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_DelayNormal) then
    ImGui.SetTooltip(ctx, text)
  end
end

-- ---------------------------------------------------------------------------
-- Fonts: Segoe UI for the text (the ReaAnimViewer's), the music font for the
-- score. Under Dear ImGui 1.92 a font has no size of its own: created once,
-- sized at PushFont / DrawList_AddTextEx.

M.FONT_FAMILY, M.FONT_SIZE = 'Segoe UI', 12

function M.create_fonts(ImGui, ctx, music_path)
  local ui, music
  local ok = pcall(function()
    ui = ImGui.CreateFont(M.FONT_FAMILY, 0)
    ImGui.Attach(ctx, ui)
  end)
  if not ok then ui = nil end
  if music_path then
    ok = pcall(function()
      music = ImGui.CreateFontFromFile(music_path, 0, 0)
      ImGui.Attach(ctx, music)
    end)
    if not ok then music = nil end
  end
  return ui, music
end

return M
