-- @description MIDI to Sheet Music
-- @author SBS
-- @version 0.1.0
-- @about
--   Shows the project's tracks that hold MIDI as a score, one staff per track
--   (a piano staff for wide ranges), with a list to show / hide each track.
--   Zooms and scrolls on your own REAPER view shortcuts (reaper-kb.ini).
--   Needs ReaImGui 0.10; uses the Bravura music font when installed.

local function script_dir()
  local src = debug.getinfo(1, 'S').source:match('^@?(.*)$')
  return src:match('^(.*[\\/])') or ''
end

if not reaper.ImGui_GetBuiltinPath then
  reaper.MB('This script needs ReaImGui (0.10 or later). Install it with ReaPack (ReaTeam Extensions).',
            'MIDI to Sheet Music', 0)
  return
end

local dir = script_dir()
package.path = dir .. 'lib/?.lua;' .. reaper.ImGui_GetBuiltinPath() .. '/?.lua;' .. package.path
local ImGui = require('imgui')('0.10')

require('sheet.app').run(ImGui, dir)
