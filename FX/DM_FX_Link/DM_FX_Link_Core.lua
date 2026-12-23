-- @noindex
-- DM_FX_Link_Core.lua
-- Linking engine for multiple instances of the same plugin.
-- REAPER exposes no callback for FX parameter changes, so detection is done by
-- comparative polling (current value vs last value observed on that instance),
-- which is what makes bidirectional propagation possible.
--
-- Track FX and take FX are reached through the API dispatch table below, so the
-- sync engine only ever deals with a "host" (a MediaTrack or a MediaItem_Take)
-- and never needs to know which kind it is. A single link may mix both.

local Core = {}

local EPS = 1e-6
local FX_REC_OFFSET = 0x1000000
local SPECIAL_NAMES = { bypass = true, wet = true, delta = true }

local API = {
    track = {
        GetNumParams       = reaper.TrackFX_GetNumParams,
        GetParamName       = reaper.TrackFX_GetParamName,
        GetParamNormalized = reaper.TrackFX_GetParamNormalized,
        SetParamNormalized = reaper.TrackFX_SetParamNormalized,
        GetEnabled         = reaper.TrackFX_GetEnabled,
        SetEnabled         = reaper.TrackFX_SetEnabled,
        GetOpen            = reaper.TrackFX_GetOpen,
        GetNamedConfigParm = reaper.TrackFX_GetNamedConfigParm,
        SetNamedConfigParm = reaper.TrackFX_SetNamedConfigParm,
    },
    take = {
        GetNumParams       = reaper.TakeFX_GetNumParams,
        GetParamName       = reaper.TakeFX_GetParamName,
        GetParamNormalized = reaper.TakeFX_GetParamNormalized,
        SetParamNormalized = reaper.TakeFX_SetParamNormalized,
        GetEnabled         = reaper.TakeFX_GetEnabled,
        SetEnabled         = reaper.TakeFX_SetEnabled,
        GetOpen            = reaper.TakeFX_GetOpen,
        GetNamedConfigParm = reaper.TakeFX_GetNamedConfigParm,
        SetNamedConfigParm = reaper.TakeFX_SetNamedConfigParm,
    },
}

Core.settings = {
    active = true,
    poll_hz = 30,
    only_when_open = false,   -- only detect on instances whose UI is open
    include_take_fx = true,   -- scan item take FX as well as track FX
    group_by_track = true,    -- show the instance list as one folder per track
    selection_only = false,   -- only list instances on selected tracks / items
}

Core.groups = {}
Core.last_event = nil

local last_poll = 0

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------

local function esc(s)
    return (tostring(s or ""):gsub("[|\n\r\\]", function(c)
        return string.format("\\%02X", c:byte())
    end))
end

local function unesc(s)
    return (tostring(s or ""):gsub("\\(%x%x)", function(h)
        return string.char(tonumber(h, 16))
    end))
end

function Core.NewID()
    return reaper.genGuid("")
end

local function kindOf(x)
    return x.kind or "track"
end

function Core.GetTrackLabel(track)
    if not track then return "?" end
    local num = reaper.GetMediaTrackInfo_Value(track, "IP_TRACKNUMBER")
    if num == -1 then return "Master" end
    local _, name = reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "", false)
    num = math.floor(num)
    if name == "" then return "Track " .. num end
    return num .. ": " .. name
end

-- Readable plugin name (strips path and extension)
function Core.CleanFXName(full_name)
    local name = full_name:match("([^/\\]+)$") or full_name
    name = name:gsub("%.dll$", ""):gsub("%.vst3$", ""):gsub("%.vst$", ""):gsub("%.clap$", "")
    return name
end

local function itemGUID(item)
    local _, guid = reaper.GetSetMediaItemInfo_String(item, "GUID", "", false)
    return guid
end

local function takeGUID(take)
    local _, guid = reaper.GetSetMediaItemTakeInfo_String(take, "GUID", "", false)
    return guid
end

-- Canonical plugin identity. GetFXName returns the *renamed* label, so keying
-- on it scatters the instances of one plugin across several entries as soon as
-- a slot is renamed in REAPER.
local function fxIdentity(api, host, fx)
    local ok, ident = api.GetNamedConfigParm(host, fx, "fx_ident")
    if ok and ident and ident ~= "" then return ident end
    return nil
end

-- The name the user gave the slot, or nil when it was never renamed
local function fxCustomName(api, host, fx)
    local ok, name = api.GetNamedConfigParm(host, fx, "renamed_name")
    if ok and name and name ~= "" then return name end
    return nil
end

-- Every instance is described by two independent things, and the UI keeps them
-- in separate columns so a row cannot be mistaken for a track or an item:
--   * where it lives  -> `location` (flat) / `location_short` (inside a track
--     folder, where the track is already named by the folder itself)
--   * which slot it is -> `slot_label`
-- `label` glues both back together for the places that only have one column.
-- A renamed slot always shows under the name REAPER displays for it.
Core.TRACK_CHAIN = "track chain"

local function trackSlotLabel(fx, custom)
    if custom then return custom end
    if fx >= FX_REC_OFFSET then
        return ("Input FX %d"):format(fx - FX_REC_OFFSET + 1)
    end
    return ("Track FX %d"):format(fx + 1)
end

local function takeSlotLabel(fx, custom)
    return custom or ("Take FX %d"):format(fx + 1)
end

-- Take name and item position, so several items sharing the same source name
-- stay distinguishable.
local function takeLocation(item, take)
    local name = reaper.GetTakeName(take)
    if not name or name == "" then
        name = "take " .. math.floor(reaper.GetMediaItemTakeInfo_Value(take, "IP_TAKENUMBER") + 1)
    end
    local pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
    return ("%s @ %s"):format(name, reaper.format_timestr_pos(pos, "", 0))
end

-- Single-column form. The track name is right there, so "Track FX 1" would
-- stutter: it reads "Track 3 - FX 1".
local function trackInstanceLabel(track, fx, custom)
    local slot = custom or (trackSlotLabel(fx):gsub("^Track ", ""))
    return Core.GetTrackLabel(track) .. " - " .. slot
end

local function takeInstanceLabel(item, take, fx, custom)
    return ("%s | %s - %s"):format(
        Core.GetTrackLabel(reaper.GetMediaItem_Track(item)),
        takeLocation(item, take),
        takeSlotLabel(fx, custom))
end

--------------------------------------------------------------------------------
-- Reference resolution (GUIDs -> live pointers)
-- FX indexes shift as soon as a plugin is added or removed, so identity is
-- stored by GUID and any index is only kept as a lookup hint.
--------------------------------------------------------------------------------

local function resolveTrack(m)
    if m.track and reaper.ValidatePtr2(0, m.track, "MediaTrack*")
       and reaper.GetTrackGUID(m.track) == m.track_guid then
        return m.track
    end

    local master = reaper.GetMasterTrack(0)
    if master and reaper.GetTrackGUID(master) == m.track_guid then
        m.track = master
        return master
    end

    for i = 0, reaper.CountTracks(0) - 1 do
        local tr = reaper.GetTrack(0, i)
        if reaper.GetTrackGUID(tr) == m.track_guid then
            m.track = tr
            return tr
        end
    end

    m.track = nil
    return nil
end

-- There is no GetItemByGUID, so a cache miss costs a full project sweep. That
-- only happens when the item was deleted or replaced (split, glue, re-record).
local function resolveItem(m)
    if m.item and reaper.ValidatePtr2(0, m.item, "MediaItem*")
       and itemGUID(m.item) == m.item_guid then
        return m.item
    end

    for i = 0, reaper.CountMediaItems(0) - 1 do
        local item = reaper.GetMediaItem(0, i)
        if itemGUID(item) == m.item_guid then
            m.item = item
            return item
        end
    end

    m.item = nil
    return nil
end

local function resolveTake(m)
    local item = resolveItem(m)
    if not item then return nil end

    local hint = m.take_number and reaper.GetMediaItemTake(item, m.take_number)
    if hint and reaper.ValidatePtr2(0, hint, "MediaItem_Take*") and takeGUID(hint) == m.take_guid then
        return hint
    end

    for t = 0, reaper.CountTakes(item) - 1 do
        local take = reaper.GetMediaItemTake(item, t)
        if take and takeGUID(take) == m.take_guid then
            m.take_number = t
            return take
        end
    end

    return nil
end

-- Returns host, fx, api  (host is a MediaTrack or a MediaItem_Take)
function Core.ResolveMember(m)
    if kindOf(m) == "take" then
        local take = resolveTake(m)
        if not take then
            m.fx = nil
            return nil
        end

        if m.fx and reaper.TakeFX_GetFXGUID(take, m.fx) == m.fx_guid then
            return take, m.fx, API.take
        end

        for i = 0, reaper.TakeFX_GetCount(take) - 1 do
            if reaper.TakeFX_GetFXGUID(take, i) == m.fx_guid then
                m.fx = i
                return take, i, API.take
            end
        end

        m.fx = nil
        return nil
    end

    local track = resolveTrack(m)
    if not track then return nil end

    if m.fx and reaper.TrackFX_GetFXGUID(track, m.fx) == m.fx_guid then
        return track, m.fx, API.track
    end

    for i = 0, reaper.TrackFX_GetCount(track) - 1 do
        if reaper.TrackFX_GetFXGUID(track, i) == m.fx_guid then
            m.fx = i
            return track, i, API.track
        end
    end

    for i = 0, reaper.TrackFX_GetRecCount(track) - 1 do
        local fx = FX_REC_OFFSET + i
        if reaper.TrackFX_GetFXGUID(track, fx) == m.fx_guid then
            m.fx = fx
            return track, fx, API.track
        end
    end

    m.fx = nil
    return nil
end

function Core.GetMemberLabel(m)
    local host, fx, api = Core.ResolveMember(m)
    if not host then
        return (m.cached_label or "unknown instance") .. "  (missing)", false
    end

    local custom = fxCustomName(api, host, fx)
    if kindOf(m) == "take" then
        m.cached_label = takeInstanceLabel(m.item, host, fx, custom)
    else
        m.cached_label = trackInstanceLabel(host, fx, custom)
    end
    return m.cached_label, true
end

function Core.IsMemberResolved(m)
    return Core.ResolveMember(m) ~= nil
end

--------------------------------------------------------------------------------
-- Selecting and showing an instance
--------------------------------------------------------------------------------

local function reveal(kind, host, fx, item)
    if kind == "take" then
        reaper.SelectAllMediaItems(0, false)
        if item then
            reaper.SetMediaItemSelected(item, true)
            local track = reaper.GetMediaItem_Track(item)
            if track then reaper.SetOnlyTrackSelected(track) end
        end
        reaper.UpdateArrange()
        reaper.TakeFX_Show(host, fx, 3)
    else
        reaper.SetOnlyTrackSelected(host)
        reaper.TrackFX_Show(host, fx, 3)
    end
end

function Core.RevealInstance(inst)
    reveal(kindOf(inst), inst.kind == "take" and inst.take or inst.track, inst.fx, inst.item)
end

function Core.RevealMember(m)
    local host, fx = Core.ResolveMember(m)
    if not host then return false end
    reveal(kindOf(m), host, fx, m.item)
    return true
end

--------------------------------------------------------------------------------
-- Project scan: lists every plugin present and its instances
--------------------------------------------------------------------------------

function Core.ScanProject()
    local by_key, order = {}, {}

    local function addInstance(ident, full_name, custom, param_count, inst)
        -- no binary separator: this key is persisted through ProjExtState
        local key = (ident or full_name) .. "##" .. param_count

        local entry = by_key[key]
        if not entry then
            entry = {
                key = key,
                display = Core.CleanFXName(full_name),
                display_is_original = (custom == nil),
                param_count = param_count,
                instances = {},
            }
            by_key[key] = entry
            order[#order + 1] = entry
        elseif custom == nil and not entry.display_is_original then
            -- one renamed slot must not end up retitling the whole entry
            entry.display = Core.CleanFXName(full_name)
            entry.display_is_original = true
        end

        entry.instances[#entry.instances + 1] = inst
    end

    local function scanTrack(track)
        if not track then return end
        local track_guid = reaper.GetTrackGUID(track)
        local selected = reaper.IsTrackSelected(track)
        local group_label = Core.GetTrackLabel(track)
        local group_order = reaper.GetMediaTrackInfo_Value(track, "IP_TRACKNUMBER")

        local chains = {
            { count = reaper.TrackFX_GetCount(track), base = 0 },
            { count = reaper.TrackFX_GetRecCount(track), base = FX_REC_OFFSET },
        }

        for _, chain in ipairs(chains) do
            for i = 0, chain.count - 1 do
                local fx = chain.base + i
                local _, full_name = reaper.TrackFX_GetFXName(track, fx, "")
                local custom = fxCustomName(API.track, track, fx)
                addInstance(fxIdentity(API.track, track, fx), full_name, custom,
                            reaper.TrackFX_GetNumParams(track, fx), {
                    kind = "track",
                    track = track,
                    fx = fx,
                    track_guid = track_guid,
                    fx_guid = reaper.TrackFX_GetFXGUID(track, fx),
                    label = trackInstanceLabel(track, fx, custom),
                    location = group_label,
                    location_short = Core.TRACK_CHAIN,
                    slot_label = trackSlotLabel(fx, custom),
                    group_key = track_guid,
                    group_label = group_label,
                    group_order = group_order,
                    selected = selected,
                })
            end
        end
    end

    local function scanItem(item)
        local selected = reaper.IsMediaItemSelected(item)
        local guid  -- resolved lazily: most items carry no take FX at all
        local track = reaper.GetMediaItem_Track(item)
        local group_key = track and reaper.GetTrackGUID(track) or "?"
        local group_label = track and Core.GetTrackLabel(track) or "?"
        local group_order = track and reaper.GetMediaTrackInfo_Value(track, "IP_TRACKNUMBER") or 0

        for t = 0, reaper.CountTakes(item) - 1 do
            local take = reaper.GetMediaItemTake(item, t)
            if take then
                for fx = 0, reaper.TakeFX_GetCount(take) - 1 do
                    guid = guid or itemGUID(item)
                    local _, full_name = reaper.TakeFX_GetFXName(take, fx, "")
                    local custom = fxCustomName(API.take, take, fx)
                    addInstance(fxIdentity(API.take, take, fx), full_name, custom,
                                reaper.TakeFX_GetNumParams(take, fx), {
                        kind = "take",
                        item = item,
                        take = take,
                        fx = fx,
                        item_guid = guid,
                        take_guid = takeGUID(take),
                        take_number = t,
                        fx_guid = reaper.TakeFX_GetFXGUID(take, fx),
                        label = takeInstanceLabel(item, take, fx, custom),
                        location = ("%s | %s"):format(group_label, takeLocation(item, take)),
                        location_short = takeLocation(item, take),
                        slot_label = takeSlotLabel(fx, custom),
                        group_key = group_key,
                        group_label = group_label,
                        group_order = group_order,
                        selected = selected,
                    })
                end
            end
        end
    end

    scanTrack(reaper.GetMasterTrack(0))
    for i = 0, reaper.CountTracks(0) - 1 do
        scanTrack(reaper.GetTrack(0, i))
    end

    if Core.settings.include_take_fx then
        for i = 0, reaper.CountMediaItems(0) - 1 do
            scanItem(reaper.GetMediaItem(0, i))
        end
    end

    table.sort(order, function(a, b)
        if #a.instances ~= #b.instances then return #a.instances > #b.instances end
        return a.display:lower() < b.display:lower()
    end)

    return order
end

--------------------------------------------------------------------------------
-- Parameter metadata (names + REAPER's trailing special parameters)
--------------------------------------------------------------------------------

function Core.EnsureParamMeta(group, host, fx, api)
    if group.meta then return group.meta end

    local count = api.GetNumParams(host, fx)
    local meta = { count = count, names = {}, special = {} }

    for p = 0, count - 1 do
        local _, name = api.GetParamName(host, fx, p, "")
        meta.names[p] = (name ~= "" and name) or ("Param " .. p)
        -- REAPER appends Bypass / Wet / Delta at the end of every parameter
        -- list. Only treat them as special when they sit in the last 3 slots,
        -- so a plugin's own "Wet" parameter is not mistaken for REAPER's.
        if p >= count - 3 and SPECIAL_NAMES[meta.names[p]:lower()] then
            meta.special[p] = true
        end
    end

    group.meta = meta
    return meta
end

--------------------------------------------------------------------------------
-- Groups
--------------------------------------------------------------------------------

local function memberFromInstance(inst)
    if kindOf(inst) == "take" then
        return {
            kind = "take",
            item_guid = inst.item_guid,
            take_guid = inst.take_guid,
            take_number = inst.take_number,
            fx_guid = inst.fx_guid,
            item = inst.item,
            fx = inst.fx,
            cached_label = inst.label,
            last = {},
        }
    end

    return {
        kind = "track",
        track_guid = inst.track_guid,
        fx_guid = inst.fx_guid,
        track = inst.track,
        fx = inst.fx,
        cached_label = inst.label,
        last = {},
    }
end

local function sameTarget(m, inst)
    if kindOf(m) ~= kindOf(inst) then return false end
    if m.fx_guid ~= inst.fx_guid then return false end
    if kindOf(m) == "take" then return m.item_guid == inst.item_guid end
    return m.track_guid == inst.track_guid
end

function Core.CreateGroup(plugin, instances, opts)
    opts = opts or {}
    if #instances < 2 then return nil, "At least 2 instances are required." end

    local group = {
        id = Core.NewID(),
        name = opts.name and opts.name ~= "" and opts.name or plugin.display,
        plugin = plugin.display,
        plugin_key = plugin.key,
        param_count = plugin.param_count,
        enabled = true,
        mode = opts.mode or "bidirectional",  -- "bidirectional" | "master"
        master_index = opts.master_index or 1,
        sync_bypass = opts.sync_bypass ~= false,
        sync_specials = opts.sync_specials or false,
        members = {},
    }

    for _, inst in ipairs(instances) do
        group.members[#group.members + 1] = memberFromInstance(inst)
    end

    Core.groups[#Core.groups + 1] = group

    if opts.align_on_create ~= false then
        Core.ApplyMasterToAll(group)
    else
        Core.ResetBaseline(group)
    end

    Core.Save()
    return group
end

function Core.RemoveGroup(group)
    for i, g in ipairs(Core.groups) do
        if g == group then
            table.remove(Core.groups, i)
            Core.Save()
            return true
        end
    end
    return false
end

function Core.RemoveMember(group, index)
    if not group.members[index] then return false end
    table.remove(group.members, index)

    -- following indexes shift down: keep pointing at the same master
    if index == group.master_index then
        group.master_index = 1
    elseif index < group.master_index then
        group.master_index = group.master_index - 1
    end
    if group.master_index > #group.members then group.master_index = 1 end

    if #group.members < 2 then group.enabled = false end
    Core.ResetBaseline(group)
    Core.Save()
    return true
end

-- Adds scanned instances to a group (same plugin only)
function Core.AddMembers(group, instances)
    local added, skipped = 0, 0

    for _, inst in ipairs(instances) do
        local duplicate = false
        for _, m in ipairs(group.members) do
            if sameTarget(m, inst) then
                duplicate = true
                break
            end
        end

        if duplicate then
            skipped = skipped + 1
        else
            group.members[#group.members + 1] = memberFromInstance(inst)
            added = added + 1
        end
    end

    if added > 0 then
        Core.ResetBaseline(group)
        Core.Save()
    end
    return added, skipped
end

function Core.IsMember(group, inst)
    for _, m in ipairs(group.members) do
        if sameTarget(m, inst) then return true end
    end
    return false
end

-- Currently resolvable members
local function liveMembers(group)
    local live = {}
    for i, m in ipairs(group.members) do
        local host, fx, api = Core.ResolveMember(m)
        if host and fx and api then
            live[#live + 1] = { m = m, host = host, fx = fx, api = api, member_index = i }
        end
    end
    return live
end

local function findMaster(group, live)
    for _, l in ipairs(live) do
        if l.member_index == group.master_index then return l end
    end
    return nil
end

-- Refreshes reference values without writing anything into the plugins
function Core.ResetBaseline(group)
    local live = liveMembers(group)
    if #live == 0 then return end

    local meta = Core.EnsureParamMeta(group, live[1].host, live[1].fx, live[1].api)
    for _, l in ipairs(live) do
        l.m.last = {}
        for p = 0, meta.count - 1 do
            l.m.last[p] = l.api.GetParamNormalized(l.host, l.fx, p)
        end
        l.m.last_enabled = l.api.GetEnabled(l.host, l.fx)
    end
end

-- Forces every instance onto the master's values
function Core.ApplyMasterToAll(group)
    local live = liveMembers(group)
    if #live < 2 then return false, "Fewer than 2 valid instances." end

    local master = findMaster(group, live)
    if not master then return false, "Master instance not found." end

    local meta = Core.EnsureParamMeta(group, master.host, master.fx, master.api)

    reaper.Undo_BeginBlock()
    for p = 0, meta.count - 1 do
        if group.sync_specials or not meta.special[p] then
            local v = master.api.GetParamNormalized(master.host, master.fx, p)
            for _, l in ipairs(live) do
                if l ~= master then
                    l.api.SetParamNormalized(l.host, l.fx, p, v)
                end
            end
        end
    end

    if group.sync_bypass then
        local en = master.api.GetEnabled(master.host, master.fx)
        for _, l in ipairs(live) do
            if l ~= master then l.api.SetEnabled(l.host, l.fx, en) end
        end
    end
    reaper.Undo_EndBlock("DM FX Link: align to master (" .. group.name .. ")", -1)

    Core.ResetBaseline(group)
    return true, ("Aligned %d instance(s) to the master."):format(#live - 1)
end

--------------------------------------------------------------------------------
-- Full state copy (presets, loaded IRs: everything not exposed as a parameter).
-- Goes through the plugin's native chunk when it has one.
--------------------------------------------------------------------------------

local CHUNK_KEYS = { "vst_chunk", "clap_chunk" }

local function getStateChunk(api, host, fx)
    for _, key in ipairs(CHUNK_KEYS) do
        local ok, data = api.GetNamedConfigParm(host, fx, key)
        if ok and data and data ~= "" then return key, data end
    end
    return nil
end

function Core.PushFullState(group)
    local live = liveMembers(group)
    if #live < 2 then return false, "Fewer than 2 valid instances." end

    local master = findMaster(group, live)
    if not master then return false, "Master instance not found." end

    local key, data = getStateChunk(master.api, master.host, master.fx)
    if not key then
        return false, "This plugin type exposes no copyable state (JSFX for instance). " ..
                      "Parameters are still synced normally."
    end

    reaper.Undo_BeginBlock()
    local count = 0
    for _, l in ipairs(live) do
        if l ~= master then
            if l.api.SetNamedConfigParm(l.host, l.fx, key, data) then
                count = count + 1
            end
        end
    end
    reaper.Undo_EndBlock("DM FX Link: copy full state (" .. group.name .. ")", -1)

    Core.ResetBaseline(group)
    return true, ("State copied to %d instance(s)."):format(count)
end

--------------------------------------------------------------------------------
-- Sync engine
--------------------------------------------------------------------------------

local function syncMasterMode(group, live, meta)
    local master = findMaster(group, live)
    if not master then return end

    for p = 0, meta.count - 1 do
        if group.sync_specials or not meta.special[p] then
            local mv = master.api.GetParamNormalized(master.host, master.fx, p)
            for _, l in ipairs(live) do
                if l ~= master then
                    local v = l.api.GetParamNormalized(l.host, l.fx, p)
                    if math.abs(v - mv) > EPS then
                        l.api.SetParamNormalized(l.host, l.fx, p, mv)
                        Core.last_event = {
                            group = group.name,
                            param = meta.names[p],
                            time = reaper.time_precise(),
                        }
                    end
                end
            end
        end
    end

    if group.sync_bypass then
        local en = master.api.GetEnabled(master.host, master.fx)
        for _, l in ipairs(live) do
            if l ~= master and l.api.GetEnabled(l.host, l.fx) ~= en then
                l.api.SetEnabled(l.host, l.fx, en)
            end
        end
    end
end

local function syncBidirectional(group, live, meta)
    -- An instance is a source only if its value moved since our last read. All
    -- references are then refreshed with the values actually applied: when a
    -- plugin quantizes an incoming value, the correction propagates on the next
    -- pass instead of oscillating.
    local detect, any_detect = {}, false
    for i, l in ipairs(live) do
        l.m.last = l.m.last or {}
        detect[i] = (not Core.settings.only_when_open) or l.api.GetOpen(l.host, l.fx)
        if detect[i] then any_detect = true end
    end
    if not any_detect then return end

    local cur = {}
    for p = 0, meta.count - 1 do
        if group.sync_specials or not meta.special[p] then
            local src, src_pos = nil, nil

            for i, l in ipairs(live) do
                if detect[i] then
                    local v = l.api.GetParamNormalized(l.host, l.fx, p)
                    cur[i] = v
                    local last = l.m.last[p]
                    if last == nil then
                        l.m.last[p] = v
                    elseif not src and math.abs(v - last) > EPS then
                        src, src_pos = v, i
                    end
                else
                    cur[i] = nil
                end
            end

            if src then
                for i, l in ipairs(live) do
                    if i ~= src_pos then
                        local v = cur[i] or l.api.GetParamNormalized(l.host, l.fx, p)
                        if math.abs(v - src) > EPS then
                            l.api.SetParamNormalized(l.host, l.fx, p, src)
                        end
                    end
                end
                for _, l in ipairs(live) do
                    l.m.last[p] = l.api.GetParamNormalized(l.host, l.fx, p)
                end
                Core.last_event = {
                    group = group.name,
                    param = meta.names[p],
                    time = reaper.time_precise(),
                }
            end
        end
    end

    if group.sync_bypass then
        local src_en, src_pos = nil, nil
        local states = {}
        for i, l in ipairs(live) do
            local en = l.api.GetEnabled(l.host, l.fx)
            states[i] = en
            if l.m.last_enabled == nil then
                l.m.last_enabled = en
            elseif src_en == nil and en ~= l.m.last_enabled then
                src_en, src_pos = en, i
            end
        end
        if src_en ~= nil then
            for i, l in ipairs(live) do
                if i ~= src_pos and states[i] ~= src_en then
                    l.api.SetEnabled(l.host, l.fx, src_en)
                end
                l.m.last_enabled = src_en
            end
        end
    end
end

function Core.SyncGroup(group)
    if not group.enabled then return end

    local live = liveMembers(group)
    if #live < 2 then return end

    local meta = Core.EnsureParamMeta(group, live[1].host, live[1].fx, live[1].api)

    if group.mode == "master" then
        syncMasterMode(group, live, meta)
    else
        syncBidirectional(group, live, meta)
    end
end

function Core.Sync()
    if not Core.settings.active then return end

    local now = reaper.time_precise()
    local interval = 1 / math.max(1, Core.settings.poll_hz)
    if now - last_poll < interval then return end
    last_poll = now

    for _, group in ipairs(Core.groups) do
        Core.SyncGroup(group)
    end
end

--------------------------------------------------------------------------------
-- Persistence: groups live in the project, settings in ExtState
-- "M" lines are track FX, "T" lines are take FX. Keeping them as distinct
-- record types means links saved before take FX support still load.
--------------------------------------------------------------------------------

function Core.Save()
    local lines = { "V|1" }

    for _, g in ipairs(Core.groups) do
        lines[#lines + 1] = table.concat({
            "G", esc(g.id), esc(g.name), esc(g.plugin), esc(g.plugin_key),
            g.param_count or 0,
            g.enabled and 1 or 0,
            g.mode,
            g.master_index,
            g.sync_bypass and 1 or 0,
            g.sync_specials and 1 or 0,
        }, "|")

        for _, m in ipairs(g.members) do
            if kindOf(m) == "take" then
                lines[#lines + 1] = table.concat({
                    "T", esc(m.item_guid), esc(m.take_guid), m.take_number or 0,
                    esc(m.fx_guid), esc(m.cached_label),
                }, "|")
            else
                lines[#lines + 1] = table.concat({
                    "M", esc(m.track_guid), esc(m.fx_guid), esc(m.cached_label),
                }, "|")
            end
        end
    end

    reaper.SetProjExtState(0, "DM_FX_LINK", "groups", table.concat(lines, "\n"))
end

function Core.Load()
    Core.groups = {}

    local ok, data = reaper.GetProjExtState(0, "DM_FX_LINK", "groups")
    if ok == 0 or not data or data == "" then return end

    local current
    for line in data:gmatch("[^\n]+") do
        local fields = {}
        for field in (line .. "|"):gmatch("([^|]*)|") do
            fields[#fields + 1] = field
        end

        if fields[1] == "G" then
            current = {
                id = unesc(fields[2]),
                name = unesc(fields[3]),
                plugin = unesc(fields[4]),
                plugin_key = unesc(fields[5]),
                param_count = tonumber(fields[6]) or 0,
                enabled = fields[7] == "1",
                mode = (fields[8] == "master") and "master" or "bidirectional",
                master_index = tonumber(fields[9]) or 1,
                sync_bypass = fields[10] == "1",
                sync_specials = fields[11] == "1",
                members = {},
            }
            Core.groups[#Core.groups + 1] = current
        elseif fields[1] == "M" and current then
            current.members[#current.members + 1] = {
                kind = "track",
                track_guid = unesc(fields[2]),
                fx_guid = unesc(fields[3]),
                cached_label = unesc(fields[4]),
                last = {},
            }
        elseif fields[1] == "T" and current then
            current.members[#current.members + 1] = {
                kind = "take",
                item_guid = unesc(fields[2]),
                take_guid = unesc(fields[3]),
                take_number = tonumber(fields[4]) or 0,
                fx_guid = unesc(fields[5]),
                cached_label = unesc(fields[6]),
                last = {},
            }
        end
    end

    for _, g in ipairs(Core.groups) do
        if g.master_index > #g.members then g.master_index = 1 end
        Core.ResetBaseline(g)
    end
end

function Core.SaveSettings()
    local s = Core.settings
    local packed = table.concat({
        s.active and 1 or 0,
        s.poll_hz,
        s.only_when_open and 1 or 0,
        s.include_take_fx and 1 or 0,
        s.group_by_track and 1 or 0,
        s.selection_only and 1 or 0,
    }, "|")
    reaper.SetExtState("DM_FX_Link", "settings", packed, true)
end

function Core.LoadSettings()
    local packed = reaper.GetExtState("DM_FX_Link", "settings")
    if not packed or packed == "" then return end

    local fields = {}
    for field in (packed .. "|"):gmatch("([^|]*)|") do
        fields[#fields + 1] = field
    end

    if fields[1] ~= "" then Core.settings.active = fields[1] == "1" end
    if tonumber(fields[2]) then Core.settings.poll_hz = math.max(5, math.min(60, tonumber(fields[2]))) end
    if fields[3] ~= "" then Core.settings.only_when_open = fields[3] == "1" end
    if fields[4] and fields[4] ~= "" then Core.settings.include_take_fx = fields[4] == "1" end
    if fields[5] and fields[5] ~= "" then Core.settings.group_by_track = fields[5] == "1" end
    if fields[6] and fields[6] ~= "" then Core.settings.selection_only = fields[6] == "1" end
end

return Core
