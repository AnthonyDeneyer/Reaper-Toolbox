-- @noindex
-- DM_FX_Link_GUI.lua
-- ReaImGui interface: a menu bar for global settings, one tab to create links
-- and one to manage them. Secondary actions live in per-item menus so the main
-- view stays readable.

local GUI = {}

local COL_ACCENT = 0x66AAFFFF   -- master instance
local COL_OK     = 0x66DD88FF
local COL_ERR    = 0xFF6666FF
local COL_DIM    = 0x8C8C8CFF

local SCAN_FLOOR    = 0.25   -- shortest delay between two scans
local SCAN_FALLBACK = 1.0    -- scan anyway, even when the project looks unchanged

local CHECK_W     = 26       -- width of the tick column with no indent
local ROW_INDENT  = 30       -- how far a row sits inside its track folder

local MODES = {
    { id = "bidirectional", label = "Bidirectional" },
    { id = "master",        label = "Master only" },
}

local MODE_HELP =
    "Bidirectional: editing any instance updates the others.\n" ..
    "Master only: the master drives; edits made on any other instance are " ..
    "pulled back to the master's value."

function GUI.NewState()
    return {
        scan = {},
        last_scan = -1,
        last_change_count = -1,
        selected_plugin_key = nil,
        checked = {},
        master_key = nil,
        align_on_create = true,
        force_tab = nil,        -- "links" | "new"
        pending_delete = nil,
        status = nil,
    }
end

--------------------------------------------------------------------------------
-- Small helpers
--------------------------------------------------------------------------------

-- Identifies a scanned instance across frames; take FX carry no track_guid
local function instKey(inst)
    if inst.kind == "take" then
        return "take/" .. inst.item_guid .. "/" .. inst.fx_guid
    end
    return "track/" .. inst.track_guid .. "/" .. inst.fx_guid
end

local function setStatus(ui, text, is_error)
    ui.status = { text = text, time = reaper.time_precise(), error = is_error or false }
end

-- `display` is a fallback for links saved before the entry key became
-- identity-based, whose stored key no longer matches anything
local function findPlugin(ui, key, display)
    for _, entry in ipairs(ui.scan) do
        if entry.key == key then return entry end
    end
    if display then
        for _, entry in ipairs(ui.scan) do
            if entry.display == display then return entry end
        end
    end
    return nil
end

-- Tooltip attached to the widget that was just drawn
local function tip(ctx, text)
    if reaper.ImGui_IsItemHovered(ctx) then
        reaper.ImGui_BeginTooltip(ctx)
        reaper.ImGui_PushTextWrapPos(ctx, 340)
        reaper.ImGui_Text(ctx, text)
        reaper.ImGui_PopTextWrapPos(ctx)
        reaper.ImGui_EndTooltip(ctx)
    end
end

local function spacing(ctx, height)
    reaper.ImGui_Dummy(ctx, 0, height or 4)
end

local function modeLabel(mode)
    for _, m in ipairs(MODES) do
        if m.id == mode then return m.label end
    end
    return MODES[1].label
end

-- One instance row of the creation table, shared by the flat and grouped views.
-- "Where it lives" and "which slot it is" get a column each, so a row reads as
-- an FX instance rather than as a track or an item.
local function drawInstanceRow(ctx, Core, ui, inst, location, indent)
    local key = instKey(inst)
    reaper.ImGui_PushID(ctx, key)
    reaper.ImGui_TableNextRow(ctx)

    -- the tick and the name both step in, so the nesting reads from the left
    -- edge of the table and not only from the name column
    reaper.ImGui_TableNextColumn(ctx)
    if indent > 0 then
        reaper.ImGui_SetCursorPosX(ctx, reaper.ImGui_GetCursorPosX(ctx) + indent)
    end
    local ch, on = reaper.ImGui_Checkbox(ctx, "##use", ui.checked[key] == true)
    if ch then
        ui.checked[key] = on or nil
        if not on and ui.master_key == key then ui.master_key = nil end
        if on and not ui.master_key then ui.master_key = key end
    end

    reaper.ImGui_TableNextColumn(ctx)
    if reaper.ImGui_RadioButton(ctx, "##master", ui.master_key == key) then
        ui.master_key = key
        ui.checked[key] = true
    end

    reaper.ImGui_TableNextColumn(ctx)
    if indent > 0 then
        reaper.ImGui_SetCursorPosX(ctx, reaper.ImGui_GetCursorPosX(ctx) + indent)
    end
    reaper.ImGui_AlignTextToFramePadding(ctx)
    if location == Core.TRACK_CHAIN then
        -- not a real location: the FX sits in the track's own chain
        reaper.ImGui_TextColored(ctx, COL_DIM, location)
    elseif inst.selected then
        reaper.ImGui_TextColored(ctx, COL_OK, location)
    else
        reaper.ImGui_Text(ctx, location)
    end

    reaper.ImGui_TableNextColumn(ctx)
    reaper.ImGui_AlignTextToFramePadding(ctx)
    reaper.ImGui_Text(ctx, inst.slot_label or "?")

    reaper.ImGui_TableNextColumn(ctx)
    if reaper.ImGui_SmallButton(ctx, "Show") then
        Core.RevealInstance(inst)
    end

    reaper.ImGui_PopID(ctx)
end

-- Buckets instances per track, ordered by track number (master first)
local function groupByTrack(instances)
    local groups, index = {}, {}

    for _, inst in ipairs(instances) do
        local key = inst.group_key or "?"
        local group = index[key]
        if not group then
            group = {
                key = key,
                label = inst.group_label or "?",
                order = inst.group_order or 0,
                instances = {},
            }
            index[key] = group
            groups[#groups + 1] = group
        end
        group.instances[#group.instances + 1] = inst
    end

    table.sort(groups, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.label < b.label
    end)

    return groups
end

-- REAPER has no "FX added/removed" event, but GetProjectStateChangeCount moves
-- on any project modification, which covers adding, removing and reordering a
-- plugin. That drives the rescan; SCAN_FLOOR keeps a burst of edits from
-- rescanning every frame, and SCAN_FALLBACK still catches whatever the counter
-- does not report (track/item selection, mostly).
local function refreshScan(ui, Core, force)
    local now = reaper.time_precise()
    local count = reaper.GetProjectStateChangeCount(0)
    local elapsed = now - ui.last_scan

    local due
    if force then
        due = true
    elseif count ~= ui.last_change_count then
        due = elapsed >= SCAN_FLOOR
    else
        due = elapsed >= SCAN_FALLBACK
    end
    if not due then return end

    ui.last_change_count = count
    ui.last_scan = now
    ui.scan = Core.ScanProject()
end

--------------------------------------------------------------------------------
-- Menu bar
--------------------------------------------------------------------------------

local function drawMenuBar(ctx, Core, ui)
    if not reaper.ImGui_BeginMenuBar(ctx) then return end

    if reaper.ImGui_BeginMenu(ctx, "Sync") then
        local changed, active = reaper.ImGui_MenuItem(ctx, "Enabled", nil, Core.settings.active)
        if changed then
            Core.settings.active = active
            if active then
                for _, g in ipairs(Core.groups) do Core.ResetBaseline(g) end
            end
            Core.SaveSettings()
        end

        local ochanged, only_open = reaper.ImGui_MenuItem(ctx, "Detect on open windows only", nil,
                                                          Core.settings.only_when_open)
        if ochanged then
            Core.settings.only_when_open = only_open
            for _, g in ipairs(Core.groups) do Core.ResetBaseline(g) end
            Core.SaveSettings()
        end
        tip(ctx, "Only reads parameters from instances whose UI is open. Cheaper on very " ..
                 "large plugins, but changes made from the TCP, a MIDI controller or an " ..
                 "automation lane are no longer propagated.")

        local tchanged, take_fx = reaper.ImGui_MenuItem(ctx, "Scan take FX", nil,
                                                        Core.settings.include_take_fx)
        if tchanged then
            Core.settings.include_take_fx = take_fx
            refreshScan(ui, Core, true)
            Core.SaveSettings()
        end
        tip(ctx, "Look for linkable plugins on item takes as well as on tracks. " ..
                 "Turn it off on very large projects to keep the scan cheap; existing " ..
                 "take FX links keep working either way.")

        reaper.ImGui_Separator(ctx)

        reaper.ImGui_SetNextItemWidth(ctx, 150)
        local hchanged, hz = reaper.ImGui_SliderInt(ctx, "Detection rate", Core.settings.poll_hz, 5, 60, "%d Hz")
        if hchanged then
            Core.settings.poll_hz = hz
            Core.SaveSettings()
        end
        tip(ctx, "How often parameters are polled. 30 Hz feels instant. Lower it if a very " ..
                 "heavy plugin hurts performance.")

        reaper.ImGui_EndMenu(ctx)
    end

    if reaper.ImGui_BeginMenu(ctx, "View") then
        local gchanged, grouped = reaper.ImGui_MenuItem(ctx, "Group by track", nil,
                                                        Core.settings.group_by_track)
        if gchanged then
            Core.settings.group_by_track = grouped
            Core.SaveSettings()
        end
        tip(ctx, "One collapsible folder per track, with the track name written once and " ..
                 "the rows shortened accordingly. Worth it when many items on a few tracks " ..
                 "carry take FX; the flat list is shorter when the plugin sits once per track.")

        local schanged, sel_only = reaper.ImGui_MenuItem(ctx, "Selection only", nil,
                                                         Core.settings.selection_only)
        if schanged then
            Core.settings.selection_only = sel_only
            Core.SaveSettings()
        end
        tip(ctx, "List nothing but the instances on selected tracks and selected items. " ..
                 "The tick-all buttons, the instance count and what Create link builds all " ..
                 "follow this filter.")

        reaper.ImGui_EndMenu(ctx)
    end

    if reaper.ImGui_MenuItem(ctx, "Rescan") then
        refreshScan(ui, Core, true)
        setStatus(ui, ("Project rescanned: %d plugin(s) found."):format(#ui.scan))
    end
    tip(ctx, "The instance list already refreshes on its own whenever the project changes. " ..
             "Use this if something looks out of date.")

    local status = Core.settings.active and "Listening" or "Paused"
    local width = reaper.ImGui_CalcTextSize(ctx, status)
    reaper.ImGui_SetCursorPosX(ctx, reaper.ImGui_GetWindowWidth(ctx) - width - 14)
    reaper.ImGui_TextColored(ctx, Core.settings.active and COL_OK or COL_DIM, status)

    reaper.ImGui_EndMenuBar(ctx)
end

--------------------------------------------------------------------------------
-- "New link" tab
--------------------------------------------------------------------------------

local function drawNewTab(ctx, Core, ui)
    refreshScan(ui, Core)

    local linkable = {}
    for _, entry in ipairs(ui.scan) do
        if #entry.instances >= 2 then linkable[#linkable + 1] = entry end
    end

    spacing(ctx, 2)

    if #linkable == 0 then
        reaper.ImGui_TextColored(ctx, COL_DIM, "No plugin is present more than once in this project.")
        return
    end

    local selected = findPlugin(ui, ui.selected_plugin_key)
    if selected and #selected.instances < 2 then selected = nil end
    if not selected then
        selected = linkable[1]
        ui.selected_plugin_key = selected.key
        ui.checked, ui.master_key = {}, nil
    end

    reaper.ImGui_SetNextItemWidth(ctx, -1)
    if reaper.ImGui_BeginCombo(ctx, "##plugin", selected.display) then
        for _, entry in ipairs(linkable) do
            local label = ("%s   (%d instances)"):format(entry.display, #entry.instances)
            if reaper.ImGui_Selectable(ctx, label, entry.key == ui.selected_plugin_key) then
                ui.selected_plugin_key = entry.key
                ui.checked, ui.master_key = {}, nil
                selected = entry
            end
        end
        reaper.ImGui_EndCombo(ctx)
    end

    -- Everything below works off `shown`, never off the full instance list, so
    -- what the buttons tick and what "Create link" builds always match what is
    -- on screen.
    local shown = selected.instances
    if Core.settings.selection_only then
        shown = {}
        for _, inst in ipairs(selected.instances) do
            if inst.selected then shown[#shown + 1] = inst end
        end
    end

    -- Names what the table below actually holds. Without it the folder rows
    -- read like a project tree rather than like one plugin's instances.
    local caption
    if Core.settings.selection_only then
        caption = ("%d of %d instances - selection only"):format(#shown, #selected.instances)
    else
        caption = ("%d instances in this project"):format(#shown)
    end
    if Core.settings.group_by_track then
        caption = caption .. " - grouped by track"
    end
    reaper.ImGui_TextColored(ctx, COL_DIM, caption)

    spacing(ctx, 2)

    if reaper.ImGui_SmallButton(ctx, "All") then
        for _, inst in ipairs(shown) do ui.checked[instKey(inst)] = true end
        if not ui.master_key and shown[1] then ui.master_key = instKey(shown[1]) end
    end
    reaper.ImGui_SameLine(ctx)
    if reaper.ImGui_SmallButton(ctx, "None") then
        ui.checked, ui.master_key = {}, nil
    end

    -- redundant while the list is already filtered down to the selection
    if not Core.settings.selection_only then
        reaper.ImGui_SameLine(ctx)
        if reaper.ImGui_SmallButton(ctx, "Selected") then
            ui.checked, ui.master_key = {}, nil
            for _, inst in ipairs(shown) do
                if inst.selected then
                    ui.checked[instKey(inst)] = true
                    ui.master_key = ui.master_key or instKey(inst)
                end
            end
        end
        tip(ctx, "Tick the instances living on selected tracks, or on selected items for take FX.")
    end

    spacing(ctx, 2)

    -- The table absorbs whatever height the footer below does not need, so
    -- resizing the window grows the list instead of opening a dead band.
    local CREATE_H = 30
    local frame_h  = reaper.ImGui_GetFrameHeight(ctx)
    local text_h   = reaper.ImGui_GetTextLineHeight(ctx)
    local _, sp_y  = reaper.ImGui_GetStyleVar(ctx, reaper.ImGui_StyleVar_ItemSpacing())
    -- checkbox + create button + hint line, plus the spacing between each
    local footer_h = frame_h + CREATE_H + text_h + sp_y * 3

    local _, avail_y = reaper.ImGui_GetContentRegionAvail(ctx)
    local table_h = math.max(90, avail_y - footer_h)

    local table_flags = reaper.ImGui_TableFlags_RowBg()
                      | reaper.ImGui_TableFlags_ScrollY()
                      | reaper.ImGui_TableFlags_SizingFixedFit()

    if reaper.ImGui_BeginTable(ctx, "instances", 5, table_flags, 0, table_h) then
        -- the tick column carries the indent of the nested rows, so it has to
        -- be wide enough for it; otherwise the checkbox gets clipped away
        local check_w = CHECK_W + (Core.settings.group_by_track and ROW_INDENT or 0)
        reaper.ImGui_TableSetupColumn(ctx, "##use", reaper.ImGui_TableColumnFlags_WidthFixed(), check_w)
        reaper.ImGui_TableSetupColumn(ctx, "Master", reaper.ImGui_TableColumnFlags_WidthFixed(), 52)
        reaper.ImGui_TableSetupColumn(ctx, "Lives on", reaper.ImGui_TableColumnFlags_WidthStretch())
        reaper.ImGui_TableSetupColumn(ctx, "FX slot", reaper.ImGui_TableColumnFlags_WidthFixed(), 120)
        reaper.ImGui_TableSetupColumn(ctx, "##show", reaper.ImGui_TableColumnFlags_WidthFixed(), 48)
        reaper.ImGui_TableSetupScrollFreeze(ctx, 0, 1)
        reaper.ImGui_TableHeadersRow(ctx)

        if Core.settings.group_by_track then
            for _, group in ipairs(groupByTrack(shown)) do
                reaper.ImGui_PushID(ctx, group.key)
                reaper.ImGui_TableNextRow(ctx)

                -- the folder checkbox reflects "every instance below is ticked"
                -- and applies its new state to all of them
                reaper.ImGui_TableNextColumn(ctx)
                local all = true
                for _, inst in ipairs(group.instances) do
                    if not ui.checked[instKey(inst)] then all = false break end
                end
                local gch, gon = reaper.ImGui_Checkbox(ctx, "##all", all)
                if gch then
                    for _, inst in ipairs(group.instances) do
                        local key = instKey(inst)
                        ui.checked[key] = gon or nil
                        if not gon and ui.master_key == key then ui.master_key = nil end
                        if gon and not ui.master_key then ui.master_key = key end
                    end
                end
                tip(ctx, "Tick every instance on this track")

                reaper.ImGui_TableNextColumn(ctx)

                reaper.ImGui_TableNextColumn(ctx)
                -- NoTreePushOnOpen: a normal tree node indents every column of
                -- the following rows, which pushes the checkbox and the master
                -- radio out of their cells. The child rows are indented by hand
                -- in the name column instead.
                local node_flags = reaper.ImGui_TreeNodeFlags_DefaultOpen()
                                 | reaper.ImGui_TreeNodeFlags_SpanAvailWidth()
                                 | reaper.ImGui_TreeNodeFlags_NoTreePushOnOpen()
                local open = reaper.ImGui_TreeNodeEx(ctx, "track",
                    ("%s   (%d)"):format(group.label, #group.instances), node_flags)

                reaper.ImGui_TableNextColumn(ctx)
                reaper.ImGui_TableNextColumn(ctx)

                if open then
                    for _, inst in ipairs(group.instances) do
                        -- the folder already names the track, so the row only
                        -- carries what is left of the location
                        drawInstanceRow(ctx, Core, ui, inst,
                                        inst.location_short or inst.location, ROW_INDENT)
                    end
                end

                reaper.ImGui_PopID(ctx)
            end
        else
            for _, inst in ipairs(shown) do
                drawInstanceRow(ctx, Core, ui, inst, inst.location, 0)
            end
        end

        reaper.ImGui_EndTable(ctx)
    end

    -- footer: heights here must match footer_h above
    local achanged, align = reaper.ImGui_Checkbox(ctx, "Align instances to the master on creation",
                                                   ui.align_on_create)
    if achanged then ui.align_on_create = align end
    tip(ctx, "Copies every parameter of the master onto the other instances right away, " ..
             "so the link starts from a matching state.")

    -- counted over `shown`, not over ui.checked: an instance ticked earlier and
    -- since filtered out of the list must not silently join the link
    local count, master_visible = 0, false
    for _, inst in ipairs(shown) do
        local key = instKey(inst)
        if ui.checked[key] then
            count = count + 1
            if key == ui.master_key then master_visible = true end
        end
    end

    local ready = count >= 2 and master_visible
    if not ready then reaper.ImGui_BeginDisabled(ctx) end
    if reaper.ImGui_Button(ctx, ("Create link (%d instances)"):format(count), -1, CREATE_H) then
        local chosen, master_index = {}, 1
        for _, inst in ipairs(shown) do
            local key = instKey(inst)
            if ui.checked[key] then
                chosen[#chosen + 1] = inst
                if key == ui.master_key then master_index = #chosen end
            end
        end

        local group, err = Core.CreateGroup(selected, chosen, {
            master_index = master_index,
            align_on_create = ui.align_on_create,
        })

        if group then
            setStatus(ui, ("Link \"%s\" created with %d instances."):format(group.name, #group.members))
            ui.checked, ui.master_key = {}, nil
            ui.force_tab = "links"
        else
            setStatus(ui, err or "Could not create the link.", true)
        end
    end
    if not ready then reaper.ImGui_EndDisabled(ctx) end

    -- always drawn, even empty: keeps the footer height constant so the table
    -- above does not jump by one line when the selection becomes valid
    local hint = ""
    if #shown == 0 then
        hint = "Nothing on the current selection - select tracks or items, " ..
               "or switch back to Whole project."
    elseif not ready then
        hint = "Tick at least 2 instances and pick a master."
    end
    reaper.ImGui_TextColored(ctx, COL_DIM, hint)
end

--------------------------------------------------------------------------------
-- "Links" tab
--------------------------------------------------------------------------------

local function drawGroupSettings(ctx, Core, group)
    local flags = reaper.ImGui_TableFlags_SizingFixedFit()
    if not reaper.ImGui_BeginTable(ctx, "settings", 2, flags) then return end

    reaper.ImGui_TableSetupColumn(ctx, "label", reaper.ImGui_TableColumnFlags_WidthFixed(), 54)
    reaper.ImGui_TableSetupColumn(ctx, "value", reaper.ImGui_TableColumnFlags_WidthStretch())

    reaper.ImGui_TableNextRow(ctx)
    reaper.ImGui_TableNextColumn(ctx)
    reaper.ImGui_AlignTextToFramePadding(ctx)
    reaper.ImGui_TextColored(ctx, COL_DIM, "Name")
    reaper.ImGui_TableNextColumn(ctx)
    reaper.ImGui_SetNextItemWidth(ctx, -1)
    local nchanged, nbuf = reaper.ImGui_InputText(ctx, "##name", group.name)
    if nchanged then
        group.name = nbuf
        Core.Save()
    end

    reaper.ImGui_TableNextRow(ctx)
    reaper.ImGui_TableNextColumn(ctx)
    reaper.ImGui_AlignTextToFramePadding(ctx)
    reaper.ImGui_TextColored(ctx, COL_DIM, "Mode")
    reaper.ImGui_TableNextColumn(ctx)
    reaper.ImGui_SetNextItemWidth(ctx, 180)
    if reaper.ImGui_BeginCombo(ctx, "##mode", modeLabel(group.mode)) then
        for _, m in ipairs(MODES) do
            if reaper.ImGui_Selectable(ctx, m.label, group.mode == m.id) and group.mode ~= m.id then
                group.mode = m.id
                Core.ResetBaseline(group)
                Core.Save()
            end
        end
        reaper.ImGui_EndCombo(ctx)
    end
    tip(ctx, MODE_HELP)

    reaper.ImGui_TableNextRow(ctx)
    reaper.ImGui_TableNextColumn(ctx)
    reaper.ImGui_AlignTextToFramePadding(ctx)
    reaper.ImGui_TextColored(ctx, COL_DIM, "Also")
    reaper.ImGui_TableNextColumn(ctx)
    local bchanged, sync_bypass = reaper.ImGui_Checkbox(ctx, "Bypass", group.sync_bypass)
    if bchanged then
        group.sync_bypass = sync_bypass
        Core.ResetBaseline(group)
        Core.Save()
    end
    tip(ctx, "Enabling or bypassing one instance does the same on the others.")

    reaper.ImGui_SameLine(ctx, 0, 16)
    local schanged, sync_specials = reaper.ImGui_Checkbox(ctx, "Wet / Delta", group.sync_specials)
    if schanged then
        group.sync_specials = sync_specials
        Core.ResetBaseline(group)
        Core.Save()
    end
    tip(ctx, "REAPER appends Bypass, Wet and Delta to every plugin's parameter list. " ..
             "They stay out of the link by default, so each instance can keep its own " ..
             "dry/wet balance.")

    reaper.ImGui_EndTable(ctx)
end

local function drawGroupMembers(ctx, Core, group)
    local flags = reaper.ImGui_TableFlags_RowBg() | reaper.ImGui_TableFlags_SizingFixedFit()
    if not reaper.ImGui_BeginTable(ctx, "members", 4, flags) then return end

    reaper.ImGui_TableSetupColumn(ctx, "Master", reaper.ImGui_TableColumnFlags_WidthFixed(), 52)
    reaper.ImGui_TableSetupColumn(ctx, "Instance", reaper.ImGui_TableColumnFlags_WidthStretch())
    reaper.ImGui_TableSetupColumn(ctx, "##show", reaper.ImGui_TableColumnFlags_WidthFixed(), 48)
    reaper.ImGui_TableSetupColumn(ctx, "##del", reaper.ImGui_TableColumnFlags_WidthFixed(), 26)
    reaper.ImGui_TableHeadersRow(ctx)

    local remove_index
    for i, m in ipairs(group.members) do
        local label, resolved = Core.GetMemberLabel(m)
        reaper.ImGui_PushID(ctx, i)
        reaper.ImGui_TableNextRow(ctx)

        reaper.ImGui_TableNextColumn(ctx)
        if reaper.ImGui_RadioButton(ctx, "##master", group.master_index == i) then
            group.master_index = i
            Core.Save()
        end

        reaper.ImGui_TableNextColumn(ctx)
        reaper.ImGui_AlignTextToFramePadding(ctx)
        if not resolved then
            reaper.ImGui_TextColored(ctx, COL_ERR, label)
        elseif group.master_index == i then
            reaper.ImGui_TextColored(ctx, COL_ACCENT, label)
        else
            reaper.ImGui_Text(ctx, label)
        end

        reaper.ImGui_TableNextColumn(ctx)
        if resolved then
            if reaper.ImGui_SmallButton(ctx, "Show") then
                Core.RevealMember(m)
            end
        end

        reaper.ImGui_TableNextColumn(ctx)
        if reaper.ImGui_SmallButton(ctx, "x") then remove_index = i end
        tip(ctx, "Remove this instance from the link")

        reaper.ImGui_PopID(ctx)
    end

    reaper.ImGui_EndTable(ctx)

    if remove_index then Core.RemoveMember(group, remove_index) end
end

local function drawGroup(ctx, Core, ui, group)
    reaper.ImGui_PushID(ctx, group.id)

    local echanged, enabled = reaper.ImGui_Checkbox(ctx, "##enabled", group.enabled)
    if echanged then
        group.enabled = enabled
        if enabled then Core.ResetBaseline(group) end
        Core.Save()
    end
    tip(ctx, "Enable or pause this link")

    reaper.ImGui_SameLine(ctx)

    local missing = 0
    for _, m in ipairs(group.members) do
        if not Core.IsMemberResolved(m) then missing = missing + 1 end
    end

    local header = ("%s   -   %d instances"):format(group.name, #group.members)
    if group.mode == "master" then header = header .. "   (master only)" end
    if missing > 0 then header = header .. ("   (%d missing)"):format(missing) end

    if reaper.ImGui_CollapsingHeader(ctx, header) then
        reaper.ImGui_Indent(ctx, 10)
        spacing(ctx, 2)

        drawGroupSettings(ctx, Core, group)
        spacing(ctx, 6)
        drawGroupMembers(ctx, Core, group)
        spacing(ctx, 4)

        if reaper.ImGui_Button(ctx, "Align to master") then
            local ok, msg = Core.ApplyMasterToAll(group)
            setStatus(ui, msg or "Failed.", not ok)
        end
        tip(ctx, "Copy every parameter of the master onto the other instances now.")

        reaper.ImGui_SameLine(ctx)
        if reaper.ImGui_Button(ctx, "Copy full state") then
            local ok, msg = Core.PushFullState(group)
            setStatus(ui, msg or "Failed.", not ok)
        end
        tip(ctx, "Copies the master's native plugin state: current preset, loaded impulse, " ..
                 "active band count, anything not exposed as a parameter. Not available " ..
                 "for JSFX, which have no state chunk.")

        reaper.ImGui_SameLine(ctx)
        if reaper.ImGui_Button(ctx, "More") then
            -- the candidate list below is the only thing this tab needs a scan
            -- for, so it is refreshed on demand rather than on a timer
            refreshScan(ui, Core, true)
            reaper.ImGui_OpenPopup(ctx, "groupmenu")
        end

        if reaper.ImGui_BeginPopup(ctx, "groupmenu") then
            local candidates = {}
            local plugin = findPlugin(ui, group.plugin_key, group.plugin)
            if plugin then
                for _, inst in ipairs(plugin.instances) do
                    if not Core.IsMember(group, inst) then candidates[#candidates + 1] = inst end
                end
            end

            if reaper.ImGui_BeginMenu(ctx, "Add instance", #candidates > 0) then
                for _, inst in ipairs(candidates) do
                    if reaper.ImGui_MenuItem(ctx, inst.label) then
                        Core.AddMembers(group, { inst })
                        setStatus(ui, ("Added %s to \"%s\"."):format(inst.label, group.name))
                    end
                end
                reaper.ImGui_EndMenu(ctx)
            end

            reaper.ImGui_Separator(ctx)
            if reaper.ImGui_MenuItem(ctx, "Delete link") then
                ui.pending_delete = group
            end
            reaper.ImGui_EndPopup(ctx)
        end

        spacing(ctx, 4)
        reaper.ImGui_Unindent(ctx, 10)
    end

    reaper.ImGui_PopID(ctx)
end

local function drawLinksTab(ctx, Core, ui)
    spacing(ctx, 2)

    if #Core.groups == 0 then
        reaper.ImGui_TextColored(ctx, COL_DIM, "No link yet. Create one from the \"New link\" tab.")
        return
    end

    -- iterate over a copy: a group can be deleted while rendering
    local snapshot = {}
    for i, g in ipairs(Core.groups) do snapshot[i] = g end
    for _, g in ipairs(snapshot) do drawGroup(ctx, Core, ui, g) end

    if ui.pending_delete then
        local name = ui.pending_delete.name
        Core.RemoveGroup(ui.pending_delete)
        ui.pending_delete = nil
        setStatus(ui, ("Link \"%s\" deleted."):format(name))
    end
end

--------------------------------------------------------------------------------
-- Footer
--------------------------------------------------------------------------------

local function drawFooter(ctx, Core, ui)
    local now = reaper.time_precise()

    if ui.status and now - ui.status.time < 6.0 then
        reaper.ImGui_TextColored(ctx, ui.status.error and COL_ERR or COL_DIM, ui.status.text)
    elseif Core.last_event and now - Core.last_event.time < 2.0 then
        reaper.ImGui_TextColored(ctx, COL_OK,
            ("%s  ->  %s"):format(Core.last_event.group, Core.last_event.param))
    else
        reaper.ImGui_TextColored(ctx, COL_DIM, ("%d active link(s)"):format(#Core.groups))
    end
end

--------------------------------------------------------------------------------
-- Main window
--------------------------------------------------------------------------------

function GUI.Draw(ctx, Core, ui)
    -- take FX labels carry track, take name and position, hence the width
    reaper.ImGui_SetNextWindowSize(ctx, 620, 640, reaper.ImGui_Cond_FirstUseEver())

    reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_WindowPadding(), 14, 12)
    reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_FramePadding(), 7, 5)
    reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_ItemSpacing(), 8, 8)
    reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_CellPadding(), 6, 5)
    reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_FrameRounding(), 4)

    local visible, open = reaper.ImGui_Begin(ctx, "DM FX Link", true,
                                             reaper.ImGui_WindowFlags_MenuBar())
    if visible then
        if not ui.initialized then
            ui.initialized = true
            ui.force_tab = (#Core.groups == 0) and "new" or "links"
        end

        drawMenuBar(ctx, Core, ui)

        -- The body is a child bottom-aligned to leave exactly the footer's
        -- height free, which pins the status line to the bottom of the window
        -- whatever the tab content does.
        local text_h = reaper.ImGui_GetTextLineHeight(ctx)
        local _, sp_y = reaper.ImGui_GetStyleVar(ctx, reaper.ImGui_StyleVar_ItemSpacing())
        local footer_h = text_h + sp_y * 2 + 2   -- status line + separator

        -- a child inherits WindowPadding, which would double the window inset
        reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_WindowPadding(), 0, 0)
        local body = reaper.ImGui_BeginChild(ctx, "body", 0, -footer_h)
        reaper.ImGui_PopStyleVar(ctx)

        if body then
            if reaper.ImGui_BeginTabBar(ctx, "tabs") then
                local links_flags, new_flags = 0, 0
                if ui.force_tab == "links" then
                    links_flags = reaper.ImGui_TabItemFlags_SetSelected()
                    ui.force_tab = nil
                elseif ui.force_tab == "new" then
                    new_flags = reaper.ImGui_TabItemFlags_SetSelected()
                    ui.force_tab = nil
                end

                if reaper.ImGui_BeginTabItem(ctx, ("Links (%d)"):format(#Core.groups), nil, links_flags) then
                    drawLinksTab(ctx, Core, ui)
                    reaper.ImGui_EndTabItem(ctx)
                end

                if reaper.ImGui_BeginTabItem(ctx, "New link", nil, new_flags) then
                    drawNewTab(ctx, Core, ui)
                    reaper.ImGui_EndTabItem(ctx)
                end

                reaper.ImGui_EndTabBar(ctx)
            end
            reaper.ImGui_EndChild(ctx)
        end

        reaper.ImGui_Separator(ctx)
        drawFooter(ctx, Core, ui)
        reaper.ImGui_End(ctx)
    end

    reaper.ImGui_PopStyleVar(ctx, 5)

    return open
end

return GUI
