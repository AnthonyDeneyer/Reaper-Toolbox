-- @noindex
-- DM_Session - Prepare Video Regions_GUI.lua
-- ReaImGui interface for item duplication configuration

local GUI = {}

local script_path = debug.getinfo(1, "S").source:match("^@?(.*[\\/])")
local reaper = dofile(script_path .. "../../Lib/DM_UI.lua").wrap_reaper(reaper)

-- Drag-drop constants
local DROP_LINE_COLOR = 0xFFFFFFFF  -- White insertion line
local PAYLOAD_TYPE = "PREPARE_REGIONS_ITEM"

-- Initialize ImGui context
function GUI.Init()
    local ctx = reaper.ImGui_CreateContext('DM Session - Prepare Video Regions')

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
        lastSelectedItems = {},
        -- Multi-selection state
        selectedIndices = {}
    }
end

-- Draw item configuration row
function GUI.DrawItemRow(state, index, config)
    local ctx = state.ctx
    local changed = false
    local isSelected = state.selectedIndices[index] or false

    reaper.ImGui_PushID(ctx, index)

    -- Column 1: Active checkbox
    reaper.ImGui_AlignTextToFramePadding(ctx)
    local rv, newActive = reaper.ImGui_Checkbox(ctx, "##active", config.active)
    if rv then
        config.active = newActive
        changed = true
    end
    reaper.ImGui_SameLine(ctx, 50)

    -- Column 2: Item name (with selection)
    reaper.ImGui_SetNextItemWidth(ctx, 240)
    if reaper.ImGui_Selectable(ctx, config.name, isSelected, 0, 240, 0) then
        -- Handle selection
        if reaper.ImGui_IsKeyDown(ctx, reaper.ImGui_Mod_Ctrl()) then
            state.selectedIndices[index] = not state.selectedIndices[index]
        elseif reaper.ImGui_IsKeyDown(ctx, reaper.ImGui_Mod_Shift()) and state.lastClickedIndex then
            local startIdx = math.min(state.lastClickedIndex, index)
            local endIdx = math.max(state.lastClickedIndex, index)
            for i = startIdx, endIdx do
                state.selectedIndices[i] = true
            end
        else
            state.selectedIndices = {}
            state.selectedIndices[index] = true
        end
        state.lastClickedIndex = index
    end

    -- Drag source
    if reaper.ImGui_BeginDragDropSource(ctx) then
        local selectedCount = 0
        for _ in pairs(state.selectedIndices) do
            selectedCount = selectedCount + 1
        end

        if isSelected and selectedCount > 1 then
            reaper.ImGui_SetDragDropPayload(ctx, PAYLOAD_TYPE, tostring(index))
            reaper.ImGui_Text(ctx, string.format("%d items", selectedCount))
        else
            reaper.ImGui_SetDragDropPayload(ctx, PAYLOAD_TYPE, tostring(index))
            reaper.ImGui_Text(ctx, config.name)
        end
        reaper.ImGui_EndDragDropSource(ctx)
    end

    -- Drop target
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_DragDropTarget(), 0x00000000)
    if reaper.ImGui_BeginDragDropTarget(ctx) then
        local minX, minY = reaper.ImGui_GetItemRectMin(ctx)
        local maxX, maxY = reaper.ImGui_GetItemRectMax(ctx)
        maxX = minX + 600 -- Extend line across
        local _, mouseY = reaper.ImGui_GetMousePos(ctx)
        local drawList = reaper.ImGui_GetWindowDrawList(ctx)

        local itemHeight = maxY - minY
        local relativeY = (mouseY - minY) / itemHeight
        local dropBefore = relativeY < 0.5

        if dropBefore then
            reaper.ImGui_DrawList_AddLine(drawList, minX, minY, maxX, minY, DROP_LINE_COLOR, 2)
        else
            reaper.ImGui_DrawList_AddLine(drawList, minX, maxY, maxX, maxY, DROP_LINE_COLOR, 2)
        end

        local ret, payload = reaper.ImGui_AcceptDragDropPayload(ctx, PAYLOAD_TYPE)
        if ret then
            local draggedIndex = tonumber(payload)
            local selectedCount = 0
            local selectedItems = {}
            for idx in pairs(state.selectedIndices) do
                selectedCount = selectedCount + 1
                table.insert(selectedItems, idx)
            end
            table.sort(selectedItems)

            if state.selectedIndices[draggedIndex] and selectedCount > 1 then
                local itemsToMove = {}
                for i = #selectedItems, 1, -1 do
                    local idx = selectedItems[i]
                    table.insert(itemsToMove, 1, table.remove(state.itemConfigs, idx))
                end

                local targetIndex = dropBefore and index or (index + 1)
                local removedBefore = 0
                for _, idx in ipairs(selectedItems) do
                    if idx < targetIndex then
                        removedBefore = removedBefore + 1
                    end
                end
                targetIndex = targetIndex - removedBefore

                for i, item in ipairs(itemsToMove) do
                    table.insert(state.itemConfigs, targetIndex + i - 1, item)
                end

                local newSelection = {}
                for i = 0, #itemsToMove - 1 do
                    newSelection[targetIndex + i] = true
                end
                state.selectedIndices = newSelection
                changed = true
            else
                local targetIndex = dropBefore and index or (index + 1)
                if draggedIndex < targetIndex then
                    targetIndex = targetIndex - 1
                end

                if draggedIndex ~= targetIndex then
                    local item = table.remove(state.itemConfigs, draggedIndex)
                    table.insert(state.itemConfigs, targetIndex, item)
                    state.selectedIndices = {}
                    state.selectedIndices[targetIndex] = true
                    changed = true
                end
            end
        end

        reaper.ImGui_EndDragDropTarget(ctx)
    end
    reaper.ImGui_PopStyleColor(ctx, 1)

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

    local visible, open = reaper.ImGui_Begin(ctx, 'DM Session - Prepare Video Regions', true)

    if visible then
        -- Header
        reaper.ImGui_Text(ctx, "Configure duplication for selected items:")
        reaper.ImGui_Separator(ctx)

        -- Global settings section
        reaper.ImGui_SetNextItemOpen(ctx, true, reaper.ImGui_Cond_Once())
        if reaper.ImGui_CollapsingHeader(ctx, "Global Settings") then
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
        reaper.ImGui_SetNextItemOpen(ctx, true, reaper.ImGui_Cond_Once())
        if reaper.ImGui_CollapsingHeader(ctx, "Items Configuration") then
            if #state.itemConfigs == 0 then
                reaper.ImGui_TextDisabled(ctx, "No items selected. Please select items in the timeline.")
            else

                -- Batch controls for selected items
                local selectedCount = 0
                for _ in pairs(state.selectedIndices) do
                    selectedCount = selectedCount + 1
                end

                if selectedCount > 1 then
                    reaper.ImGui_Text(ctx, string.format("Batch Edit (%d items selected):", selectedCount))
                    reaper.ImGui_SameLine(ctx)

                    -- Batch: Toggle Active
                    if reaper.ImGui_Button(ctx, "Toggle Active") then
                        for idx in pairs(state.selectedIndices) do
                            if state.itemConfigs[idx] then
                                state.itemConfigs[idx].active = not state.itemConfigs[idx].active
                                changed = true
                            end
                        end
                    end
                    reaper.ImGui_SameLine(ctx)

                    -- Batch: Set Copies
                    reaper.ImGui_Text(ctx, "Copies:")
                    reaper.ImGui_SameLine(ctx)
                    reaper.ImGui_SetNextItemWidth(ctx, 60)
                    state.batchCopies = state.batchCopies or 3
                    local rv, newBatchCopies = reaper.ImGui_DragInt(ctx, "##batchCopies", state.batchCopies, 0.1, 1, 100)
                    if rv then
                        state.batchCopies = newBatchCopies
                        for idx in pairs(state.selectedIndices) do
                            if state.itemConfigs[idx] then
                                state.itemConfigs[idx].copies = newBatchCopies
                                changed = true
                            end
                        end
                    end
                    reaper.ImGui_SameLine(ctx)

                    -- Batch: Set Spacing
                    reaper.ImGui_Text(ctx, "Spacing:")
                    reaper.ImGui_SameLine(ctx)
                    reaper.ImGui_SetNextItemWidth(ctx, 80)
                    state.batchSpacing = state.batchSpacing or 1.0
                    local rv, newBatchSpacing = reaper.ImGui_DragDouble(ctx, "##batchSpacing", state.batchSpacing, 0.01, 0, 60, "%.2f")
                    if rv then
                        state.batchSpacing = newBatchSpacing
                        for idx in pairs(state.selectedIndices) do
                            if state.itemConfigs[idx] then
                                state.itemConfigs[idx].spacing = newBatchSpacing
                                changed = true
                            end
                        end
                    end

                    if changed then
                        GUI.UpdatePreview(state, Core)
                    end

                    reaper.ImGui_Separator(ctx)
                end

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
                local itemsHeight = availHeight - 80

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
                Core.ApplyTimeline(state.previewTimeline)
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

        reaper.ImGui_End(ctx)
    end

    -- Keep the false set by Apply / Cancel: `open` only reflects the window close button
    state.isOpen = state.isOpen and open

    return state.isOpen
end

-- Cleanup (no explicit context destruction needed)
function GUI.Cleanup(state)
    -- Context cleanup is handled automatically by Reaper
    -- No explicit destruction needed
end

return GUI
