-- @description FX Link - link several instances of the same plugin
-- @author Anthony Deneyer
-- @version 1.1
-- @provides
--   DM_FX_Link_Core.lua
--   DM_FX_Link_GUI.lua
-- @about
--   Links X instances of the same plugin: parameter changes made on one
--   instance are replicated on the others, either way or from a designated
--   master. Works on track FX, input FX and item take FX, and a single link
--   may mix them. Links are stored in the project.

if not reaper.ImGui_CreateContext then
    reaper.ShowMessageBox("This script requires ReaImGui.\nInstall it through ReaPack (ReaTeam Extensions).",
                          "DM FX Link", 0)
    return
end

local script_path = debug.getinfo(1, 'S').source:match[[^@?(.*[\/])[^\/]-$]]
local Core = dofile(script_path .. "DM_FX_Link_Core.lua")
local GUI  = dofile(script_path .. "DM_FX_Link_GUI.lua")

local ctx = reaper.ImGui_CreateContext('DM FX Link')
local ui = GUI.NewState()

local _, _, section_id, command_id = reaper.get_action_context()
local current_project = reaper.EnumProjects(-1)

Core.LoadSettings()
Core.Load()

local function onExit()
    Core.Save()
    Core.SaveSettings()
    if section_id and command_id and command_id ~= 0 then
        reaper.SetToggleCommandState(section_id, command_id, 0)
        reaper.RefreshToolbar2(section_id, command_id)
    end
end

local function loop()
    -- project tab switch: groups are stored per project
    local project = reaper.EnumProjects(-1)
    if project ~= current_project then
        current_project = project
        Core.Load()
        ui = GUI.NewState()
    end

    Core.Sync()

    local open = GUI.Draw(ctx, Core, ui)
    if open then
        reaper.defer(loop)
    end
end

if section_id and command_id and command_id ~= 0 then
    reaper.SetToggleCommandState(section_id, command_id, 1)
    reaper.RefreshToolbar2(section_id, command_id)
end

reaper.atexit(onExit)
loop()
