-- DM_Session - Prepare Video Regions.lua
-- Main entry point for DM Session - Prepare Video Regions script
--
-- Description: Duplicate selected items with custom spacing, aligned to seconds,
--              with automatic region and marker creation
-- Author: DEMUTE
-- Version: 1.0.0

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

    -- Check if there are selected items
    local itemCount = reaper.CountSelectedMediaItems(0)
    if itemCount == 0 then
        reaper.ShowMessageBox(
            "Please select at least one item in the timeline before running this script.",
            "No Items Selected",
            0
        )
        return false
    end

    -- Initialize GUI state
    state = GUI.Init()

    -- Load selected items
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
