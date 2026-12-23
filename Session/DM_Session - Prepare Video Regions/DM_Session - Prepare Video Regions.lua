-- @description Session - Prepare Video Regions
-- @author DEMUTE
-- @version 1.0.0
-- @provides
--   DM_Session - Prepare Video Regions_Core.lua
--   DM_Session - Prepare Video Regions_GUI.lua
-- @about
--   Duplicates the selected items with custom spacing, aligned to seconds,
--   with automatic region and marker creation. Requires ReaImGui.

-- Get script directory
local script_path = debug.getinfo(1, "S").source:match [[^@?(.*[\/])[^\/]-$]]

-- Load modules
package.path = script_path .. "?.lua;" .. package.path
local Core = require("DM_Session - Prepare Video Regions_Core")
local GUI = require("DM_Session - Prepare Video Regions_GUI")

-- Global state
local state = nil

-- Check if ReaImGui is available
local function CheckDependencies()
    if not reaper.ImGui_CreateContext then
        reaper.ShowMessageBox(
            "This script requires ReaImGui extension.\n\n" ..
            "Please install ReaImGui from ReaPack:\n" ..
            "Extensions > ReaPack > Browse packages\n" ..
            "Search for 'ReaImGui' and install it.",
            "Missing Dependency",
            0
        )
        return false
    end
    return true
end

-- Initialize script
local function Init()
    -- Check dependencies
    if not CheckDependencies() then
        return false
    end

    -- Initialize GUI state
    state = GUI.Init()

    -- Load selected items (can be empty)
    state.itemConfigs = Core.GetSelectedItems()

    -- Generate initial preview
    GUI.UpdatePreview(state, Core)

    return true
end

-- Main loop
local function Loop()
    if not state or not state.isOpen then
        return
    end

    -- Draw GUI
    local shouldContinue = GUI.Draw(state, Core)

    if shouldContinue then
        reaper.defer(Loop)
    else
        -- Cleanup
        GUI.Cleanup(state)
        state = nil
    end
end

-- Entry point
local function Main()
    if Init() then
        Loop()
    end
end

-- Run the script
Main()
