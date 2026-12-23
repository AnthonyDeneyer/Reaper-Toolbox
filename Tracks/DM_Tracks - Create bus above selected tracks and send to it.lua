-- @description Tracks - Create bus above selected tracks and send to it
-- @author Anthony Deneyer
-- @version 1.0.0
-- @about
--   Creates a bus track above the first selected track, sends every selected
--   track to it and turns off their master send.

-- Crée une track au-dessus de la première track sélectionnée,
-- envoie toutes les tracks sélectionnées vers elle et retire leur envoi master.

local count = reaper.CountSelectedTracks(0)
if count == 0 then return end

local tracks = {}
for i = 0, count - 1 do
  tracks[#tracks + 1] = reaper.GetSelectedTrack(0, i)
end

reaper.Undo_BeginBlock()
reaper.PreventUIRefresh(1)

local idx = reaper.GetMediaTrackInfo_Value(tracks[1], "IP_TRACKNUMBER") - 1
reaper.InsertTrackAtIndex(idx, true)
local bus = reaper.GetTrack(0, idx)
reaper.GetSetMediaTrackInfo_String(bus, "P_NAME", "Bus", true)
reaper.SetMediaTrackInfo_Value(bus, "B_MAINSEND", 1)

for _, tr in ipairs(tracks) do
  reaper.CreateTrackSend(tr, bus)
  reaper.SetMediaTrackInfo_Value(tr, "B_MAINSEND", 0)
end

reaper.SetOnlyTrackSelected(bus)

reaper.PreventUIRefresh(-1)
reaper.TrackList_AdjustWindows(false)
reaper.Undo_EndBlock("Create bus above selected tracks and send to it", -1)
