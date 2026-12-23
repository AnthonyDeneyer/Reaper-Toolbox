-- @noindex
-- DM_Session - Prepare Video Regions_Core.lua
-- Core logic for item duplication, timeline calculation, and region/marker creation

local Core = {}

-- Get item name without extension
function Core.GetItemNameWithoutExtension(item)
    local take = reaper.GetActiveTake(item)
    if not take then return "Empty Item" end

    local _, name = reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", "", false)

    -- Remove file extension
    local nameWithoutExt = name:match("(.+)%..+$") or name
    return nameWithoutExt
end

-- Get all selected items with their properties
function Core.GetSelectedItems()
    local items = {}
    local count = reaper.CountSelectedMediaItems(0)

    for i = 0, count - 1 do
        local item = reaper.GetSelectedMediaItem(0, i)
        local track = reaper.GetMediaItem_Track(item)
        local position = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
        local length = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
        local name = Core.GetItemNameWithoutExtension(item)

        table.insert(items, {
            item = item,
            track = track,
            position = position,
            length = length,
            name = name,
            copies = 3,  -- Default values
            spacing = 1.0,
            active = true
        })
    end

    return items
end

-- Round position to next whole second
function Core.RoundToNextSecond(position)
    return math.ceil(position)
end

-- Calculate timeline for all items based on configuration
function Core.CalculateTimeline(itemConfigs, groupSpacing, alignToSeconds)
    local timeline = {}
    -- Start at edit cursor position
    local currentPosition = reaper.GetCursorPosition()

    for i, config in ipairs(itemConfigs) do
        if config.active then
            local group = {
                name = config.name,
                items = {},
                startPos = 0,
                endPos = 0
            }

            -- Start position for this group
            if i > 1 then
                currentPosition = currentPosition + groupSpacing
            end

            if alignToSeconds then
                currentPosition = Core.RoundToNextSecond(currentPosition)
            end

            group.startPos = currentPosition

            -- Calculate positions for all copies
            for copy = 1, config.copies do
                local itemPos = currentPosition

                table.insert(group.items, {
                    position = itemPos,
                    length = config.length,
                    name = config.name
                })

                -- Move to next position
                currentPosition = currentPosition + config.length + config.spacing

                -- Only align to seconds if spacing > 0
                -- If spacing = 0, items are back-to-back regardless of alignment setting
                if alignToSeconds and config.spacing > 0 then
                    currentPosition = Core.RoundToNextSecond(currentPosition)
                end
            end

            -- Set group end position (last item end, minus the last spacing)
            group.endPos = group.items[#group.items].position + config.length

            table.insert(timeline, {
                config = config,
                group = group
            })
        end
    end

    return timeline
end

-- Apply the timeline: create duplicates, regions, and markers
function Core.ApplyTimeline(timeline)
    reaper.Undo_BeginBlock()

    -- Clear current selection
    reaper.SelectAllMediaItems(0, false)

    local newItems = {}

    for _, entry in ipairs(timeline) do
        local config = entry.config
        local group = entry.group
        local originalItem = config.item
        local track = config.track

        -- Create all copies for this group
        for copyIdx, itemData in ipairs(group.items) do
            local newItem

            if copyIdx == 1 then
                -- Use original item for first copy, just move it
                newItem = originalItem
                reaper.SetMediaItemInfo_Value(newItem, "D_POSITION", itemData.position)
            else
                -- Duplicate for other copies
                newItem = reaper.AddMediaItemToTrack(track)

                -- Copy all takes from original
                local takeCount = reaper.CountTakes(originalItem)
                for t = 0, takeCount - 1 do
                    local srcTake = reaper.GetTake(originalItem, t)
                    local newTake = reaper.AddTakeToMediaItem(newItem)

                    -- Copy take properties
                    local source = reaper.GetMediaItemTake_Source(srcTake)
                    reaper.SetMediaItemTake_Source(newTake, source)

                    local _, takeName = reaper.GetSetMediaItemTakeInfo_String(srcTake, "P_NAME", "", false)
                    reaper.GetSetMediaItemTakeInfo_String(newTake, "P_NAME", takeName, true)

                    -- Copy other take properties
                    reaper.SetMediaItemTakeInfo_Value(newTake, "D_STARTOFFS",
                        reaper.GetMediaItemTakeInfo_Value(srcTake, "D_STARTOFFS"))
                    reaper.SetMediaItemTakeInfo_Value(newTake, "D_VOL",
                        reaper.GetMediaItemTakeInfo_Value(srcTake, "D_VOL"))
                    reaper.SetMediaItemTakeInfo_Value(newTake, "D_PAN",
                        reaper.GetMediaItemTakeInfo_Value(srcTake, "D_PAN"))
                    reaper.SetMediaItemTakeInfo_Value(newTake, "D_PLAYRATE",
                        reaper.GetMediaItemTakeInfo_Value(srcTake, "D_PLAYRATE"))
                    reaper.SetMediaItemTakeInfo_Value(newTake, "D_PITCH",
                        reaper.GetMediaItemTakeInfo_Value(srcTake, "D_PITCH"))
                    reaper.SetMediaItemTakeInfo_Value(newTake, "B_PPITCH",
                        reaper.GetMediaItemTakeInfo_Value(srcTake, "B_PPITCH"))

                    -- Set active take
                    if reaper.GetActiveTake(originalItem) == srcTake then
                        reaper.SetActiveTake(newTake)
                    end
                end

                -- Set item properties
                reaper.SetMediaItemInfo_Value(newItem, "D_POSITION", itemData.position)
                reaper.SetMediaItemInfo_Value(newItem, "D_LENGTH", itemData.length)

                -- Copy item properties from original
                reaper.SetMediaItemInfo_Value(newItem, "D_VOL",
                    reaper.GetMediaItemInfo_Value(originalItem, "D_VOL"))
                reaper.SetMediaItemInfo_Value(newItem, "D_FADEINLEN",
                    reaper.GetMediaItemInfo_Value(originalItem, "D_FADEINLEN"))
                reaper.SetMediaItemInfo_Value(newItem, "D_FADEOUTLEN",
                    reaper.GetMediaItemInfo_Value(originalItem, "D_FADEOUTLEN"))
                reaper.SetMediaItemInfo_Value(newItem, "C_FADEINSHAPE",
                    reaper.GetMediaItemInfo_Value(originalItem, "C_FADEINSHAPE"))
                reaper.SetMediaItemInfo_Value(newItem, "C_FADEOUTSHAPE",
                    reaper.GetMediaItemInfo_Value(originalItem, "C_FADEOUTSHAPE"))
                reaper.SetMediaItemInfo_Value(newItem, "I_CUSTOMCOLOR",
                    reaper.GetMediaItemInfo_Value(originalItem, "I_CUSTOMCOLOR"))
            end

            -- Add markers at start and end of item
            reaper.AddProjectMarker2(0, false, itemData.position, 0, "", -1, 0)
            reaper.AddProjectMarker2(0, false, itemData.position + itemData.length, 0, "", -1, 0)

            table.insert(newItems, newItem)
        end

        -- Create region for the entire group
        local regionColor = 0  -- Default color
        reaper.AddProjectMarker2(0, true, group.startPos, group.endPos, group.name, -1, regionColor)
    end

    -- Select all new items
    for _, item in ipairs(newItems) do
        reaper.SetMediaItemSelected(item, true)
    end

    reaper.UpdateArrange()
    reaper.Undo_EndBlock("DM Session - Prepare Video Regions", -1)

    return #newItems
end

-- Validate timeline (check for overlaps, etc.)
function Core.ValidateTimeline(timeline)
    local issues = {}

    -- Check for overlapping items
    local allPositions = {}
    for _, entry in ipairs(timeline) do
        for _, itemData in ipairs(entry.group.items) do
            table.insert(allPositions, {
                start = itemData.position,
                endPos = itemData.position + itemData.length,
                name = itemData.name
            })
        end
    end

    -- Sort by start position
    table.sort(allPositions, function(a, b) return a.start < b.start end)

    -- Check for overlaps
    for i = 1, #allPositions - 1 do
        if allPositions[i].endPos > allPositions[i + 1].start then
            table.insert(issues, string.format("Overlap detected: '%s' ends at %.2f but next item starts at %.2f",
                allPositions[i].name, allPositions[i].endPos, allPositions[i + 1].start))
        end
    end

    return issues
end

-- Get total duration of the timeline
function Core.GetTimelineDuration(timeline)
    if #timeline == 0 then return 0 end

    local lastEntry = timeline[#timeline]
    return lastEntry.group.endPos
end

return Core
