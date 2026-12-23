-- sheet/theme.lua -- the look of the shared Lib/DM_UI (DM-XYZ-Pad's), the
-- score's own colours, and the music font. `init(UI)` runs before sheet/app.

local M = {}
local UI

-- The score: ink of its own; the rest follows the theme's roles.
local INK = {
  ink         = 0xD9DCE3FF,
  staff       = 0x6B717CFF,
  barline     = 0x7A808BFF,
  editcur     = 0xE3B341CC,
  measure_alt = 0xFFFFFF05,
}
local FROM_ROLE = {
  ledger = 'muted', label = 'text', playhead = 'accent',
  ruler_bg = 'surface', ruler_txt = 'muted', ruler_sig = 'text',
}
M.SCORE = setmetatable({}, { __index = function(_, key)
  if key == 'header_bg' then return UI.with_alpha(UI.P.bg, 0xF2) end
  return INK[key] or UI.P[FROM_ROLE[key]]
end })

function M.init(lib)
  UI = lib
  M.P = lib.P
end

-- ---------------------------------------------------------------------------
-- Widgets. `ImGui` is the themed module: Button and BeginCombo have the look.

function M.button(_, ctx, label, w, h, engaged)
  return UI.toggle_button(ctx, label, engaged, w, h)
end

function M.begin_combo(ImGui, ctx, id, preview, width)
  ImGui.SetNextItemWidth(ctx, width)
  return ImGui.BeginCombo(ctx, id, tostring(preview))
end

function M.checkbox(ImGui, ctx, label, value) return ImGui.Checkbox(ctx, label, value) end

function M.section(_, ctx, title, width) UI.section(ctx, title, width) end

function M.muted_text(ImGui, ctx, text) ImGui.TextColored(ctx, UI.P.muted, text) end

function M.tooltip(_, ctx, text) UI.help(ctx, text) end

function M.set_compact(on)
  UI.style(on and { { 'StyleVar_WindowPadding', 3.0, 3.0 } } or nil)
end

-- ---------------------------------------------------------------------------

-- The score's font, or nil. Sized at PushFont / DrawList_AddTextEx.
function M.create_music_font(ImGui, ctx, path)
  if not path then return nil end
  local music
  local ok = pcall(function()
    music = ImGui.CreateFontFromFile(path, 0, 0)
    ImGui.Attach(ctx, music)
  end)
  return ok and music or nil
end

return M
