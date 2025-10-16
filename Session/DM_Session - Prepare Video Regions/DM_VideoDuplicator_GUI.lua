-- DM_VideoDuplicator_GUI.lua
-- ReaImGui interface for item duplication configuration

local GUI = {}

-- Initialize ImGui context
function GUI.Init()
    local ctx = reaper.ImGui_CreateContext('DM Video Duplicator')

    return {
        ctx = ctx,
        isOpen = true,
        itemConfigs = {},
        globalSettings = {
            groupSpacing = 5.0,
            alignToSeconds = true
        },
        previewTimeline = nil,
        previewIssues = {},
        -- Track selection state for auto-refresh
        lastSelectionCount = 0,
        lastSelectedItems = {}
    }
end

-- Draw item configuration row
function GUI.DrawItemRow(state, index, config)
    local ctx = state.ctx
    local changed = false

    reaper.ImGui_PushID(ctx, index)

    -- Column 1: Active checkbox
    reaper.ImGui_AlignTextToFramePadding(ctx)
    local rv, newActive = reaper.ImGui_Checkbox(ctx, "##active", config.active)
    if rv then
        config.active = newActive
        changed = true
    end
    reaper.ImGui_SameLine(ctx, 50)

    -- Column 2: Item name
    reaper.ImGui_AlignTextToFramePadding(ctx)
    reaper.ImGui_Text(ctx, config.name)
    reaper.ImGui_SameLine(ctx, 300)

    -- Column 3: Copies
    reaper.ImGui_SetNextItemWidth(ctx, 60)
    local rv, newCopies = reaper.ImGui_DragInt(ctx, "##copies", config.copies, 0.1, 1, 100)
    if rv then
        config.copies = newCopies
        changed = true
    end
    reaper.ImGui_SameLine(ctx, 380)

    -- Column 4: Spacing
    reaper.ImGui_SetNextItemWidth(ctx, 80)
    local rv, newSpacing = reaper.ImGui_DragDouble(ctx, "##spacing", config.spacing, 0.01, 0, 60, "%.2f")
    if rv then
        config.spacing = newSpacing
        changed = true
    end
    reaper.ImGui_SameLine(ctx, 480)

    -- Column 5: Duration display
    reaper.ImGui_AlignTextToFramePadding(ctx)
    reaper.ImGui_TextDisabled(ctx, string.format("%.2fs", config.length))

    reaper.ImGui_PopID(ctx)

    return changed
end


-- Check if selection has changed
function GUI.CheckSelectionChanged(state)
    local currentCount = reaper.CountSelectedMediaItems(0)

    -- Quick check: if count changed, selection definitely changed
    if currentCount ~= state.lastSelectionCount then
        state.lastSelectionCount = currentCount
        return true
    end

    -- If count is same, check if actual items are different
    local currentItems = {}
    for i = 0, currentCount - 1 do
        local item = reaper.GetSelectedMediaItem(0, i)
        currentItems[i] = item
    end

    -- Compare with last selection
    for i = 0, currentCount - 1 do
        if currentItems[i] ~= state.lastSelectedItems[i] then
            state.lastSelectedItems = currentItems
            return true
        end
    end

    return false
end

-- Refresh item list from current selection, preserving settings where possible
function GUI.RefreshItemList(state, Core)
    local newConfigs = Core.GetSelectedItems()

    -- Try to preserve existing settings for items that are still selected
    for _, newConfig in ipairs(newConfigs) do
        for _, oldConfig in ipairs(state.itemConfigs) do
            if newConfig.item == oldConfig.item then
                -- Preserve user settings
                newConfig.copies = oldConfig.copies
                newConfig.spacing = oldConfig.spacing
                newConfig.active = oldConfig.active
                break
            end
        end
    end

    state.itemConfigs = newConfigs
    GUI.UpdatePreview(state, Core)
end

-- Update preview
function GUI.UpdatePreview(state, Core)
    state.previewTimeline = Core.CalculateTimeline(
        state.itemConfigs,
        state.globalSettings.groupSpacing,
        state.globalSettings.alignToSeconds
    )
    state.previewIssues = Core.ValidateTimeline(state.previewTimeline)
end

-- Main GUI loop
function GUI.Draw(state, Core)
    local ctx = state.ctx

    -- Auto-refresh list if selection changed
    if GUI.CheckSelectionChanged(state) then
        GUI.RefreshItemList(state, Core)
    end

    reaper.ImGui_SetNextWindowSize(ctx, 800, 600, reaper.ImGui_Cond_FirstUseEver())

    local visible, open = reaper.ImGui_Begin(ctx, 'DM Video Duplicator', true)

    if visible then
        -- Header
        reaper.ImGui_Text(ctx, "Configure duplication for selected items:")
        reaper.ImGui_Separator(ctx)

        -- Global settings section
        if reaper.ImGui_CollapsingHeader(ctx, "Global Settings", reaper.ImGui_TreeNodeFlags_DefaultOpen()) then
            -- Group spacing
            reaper.ImGui_Text(ctx, "Spacing between groups (seconds):")
            reaper.ImGui_SameLine(ctx)
            reaper.ImGui_SetNextItemWidth(ctx, 100)
            local rv, newSpacing = reaper.ImGui_InputDouble(ctx, "##groupSpacing", state.globalSettings.groupSpacing, 0.5, 1.0, "%.2f")
            if rv and newSpacing >= 0 and newSpacing <= 60 then
                state.globalSettings.groupSpacing = newSpacing
                GUI.UpdatePreview(state, Core)
            end

            -- Align to seconds
            local rv, newAlign = reaper.ImGui_Checkbox(ctx, "Align items to whole seconds", state.globalSettings.alignToSeconds)
            if rv then
                state.globalSettings.alignToSeconds = newAlign
                GUI.UpdatePreview(state, Core)
            end

            reaper.ImGui_Separator(ctx)
        end

        -- Items list section
        if reaper.ImGui_CollapsingHeader(ctx, "Items Configuration", reaper.ImGui_TreeNodeFlags_DefaultOpen()) then
            if #state.itemConfigs == 0 then
                reaper.ImGui_TextDisabled(ctx, "No items selected. Please select items in the timeline.")
            else
                -- Header row
                reaper.ImGui_AlignTextToFramePadding(ctx)
                reaper.ImGui_Text(ctx, "Active")
                reaper.ImGui_SameLine(ctx, 50)
                reaper.ImGui_Text(ctx, "Item Name")
                reaper.ImGui_SameLine(ctx, 300)
                reaper.ImGui_Text(ctx, "Copies")
                reaper.ImGui_SameLine(ctx, 380)
                reaper.ImGui_Text(ctx, "Spacing")
                reaper.ImGui_SameLine(ctx, 480)
                reaper.ImGui_Text(ctx, "Duration")
                reaper.ImGui_Separator(ctx)

                -- Scrollable region for items
                local availWidth, availHeight = reaper.ImGui_GetContentRegionAvail(ctx)
                local itemsHeight = math.min(availHeight - 250, 300)

                if reaper.ImGui_BeginChild(ctx, "ItemsList", availWidth, itemsHeight, 1) then
                    for i, config in ipairs(state.itemConfigs) do
                        if GUI.DrawItemRow(state, i, config) then
                            GUI.UpdatePreview(state, Core)
                        end
                    end
                    reaper.ImGui_EndChild(ctx)
                end

                reaper.ImGui_Separator(ctx)

                -- Bulk actions
                if reaper.ImGui_Button(ctx, "Select All") then
                    for _, config in ipairs(state.itemConfigs) do
                        config.active = true
                    end
                    GUI.UpdatePreview(state, Core)
                end

                reaper.ImGui_SameLine(ctx)

                if reaper.ImGui_Button(ctx, "Deselect All") then
                    for _, config in ipairs(state.itemConfigs) do
                        config.active = false
                    end
                    GUI.UpdatePreview(state, Core)
                end

                reaper.ImGui_SameLine(ctx)

                if reaper.ImGui_Button(ctx, "Reset All Settings") then
                    for _, config in ipairs(state.itemConfigs) do
                        config.copies = 3
                        config.spacing = 1.0
                        config.active = true
                    end
                    GUI.UpdatePreview(state, Core)
                end
            end
        end

        -- Action buttons
        reaper.ImGui_Separator(ctx)

        local canApply = #state.itemConfigs > 0 and #state.previewIssues == 0

        if not canApply then
            reaper.ImGui_BeginDisabled(ctx)
        end

        if reaper.ImGui_Button(ctx, "Apply", 120, 30) then
            if state.previewTimeline then
                local itemCount = Core.ApplyTimeline(state.previewTimeline)
                reaper.ShowConsoleMsg(string.format("DM Video Duplicator: Created %d items\n", itemCount))
                state.isOpen = false
            end
        end

        if not canApply then
            reaper.ImGui_EndDisabled(ctx)
        end

        reaper.ImGui_SameLine(ctx)

        if reaper.ImGui_Button(ctx, "Cancel", 120, 30) then
            state.isOpen = false
        end

        -- Help text
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_TextDisabled(ctx, "Tip: Select items in timeline, configure settings, then click Apply")

        reaper.ImGui_End(ctx)
    end

    state.isOpen = open

    return state.isOpen
end

-- Cleanup (no explicit context destruction needed)
function GUI.Cleanup(state)
    -- Context cleanup is handled automatically by Reaper
    -- No explicit destruction needed
end

return GUI
