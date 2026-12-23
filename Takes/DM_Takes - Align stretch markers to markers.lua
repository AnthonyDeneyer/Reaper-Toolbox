-- @description Takes - Align stretch markers to markers
-- @author Anthony Deneyer
-- @version 1.0.0
-- @about
--   Moves each stretch marker of the first selected item's active take to the
--   nearest project marker.

local debug = false

function msg(message)
  if debug then
    reaper.ShowConsoleMsg(tostring(message) .. "\n")
  end
end

function findNearestMarker(pos)
  local nearestDist = math.huge
  local nearestPos = pos
  local markerIndex = 0
  local numMarkers = reaper.CountProjectMarkers(0)
  
  msg("Recherche du marker le plus proche de la position: " .. pos)
  
  for i = 0, numMarkers - 1 do
    local _, isRegion, markerPos, _, _, _ = reaper.EnumProjectMarkers(i)
    if not isRegion then
      msg("  Marker de projet trouvé à la position: " .. markerPos)
      local dist = math.abs(markerPos - pos)
      if dist < nearestDist then
        nearestDist = dist
        nearestPos = markerPos
        markerIndex = i
      end
    end
  end
  
  msg("  Marker le plus proche trouvé à la position: " .. nearestPos)
  return nearestPos, markerIndex
end

function main()
  local item = reaper.GetSelectedMediaItem(0, 0)
  if not item then
    reaper.ShowMessageBox("Veuillez sélectionner un item audio.", "Erreur", 0)
    return
  end
  
  local take = reaper.GetActiveTake(item)
  if not take then return end
  
  local numStretchMarkers = reaper.GetTakeNumStretchMarkers(take)
  msg("Nombre de stretch markers trouvés: " .. numStretchMarkers)
  
  local itemPos = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
  local itemLength = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
  local playbackRate = reaper.GetMediaItemTakeInfo_Value(take, "D_PLAYRATE")
  
  msg("Position de l'item: " .. itemPos)
  msg("Longueur de l'item: " .. itemLength)
  msg("Playback rate: " .. playbackRate)
  
  reaper.Undo_BeginBlock()
  
  for i = 0, numStretchMarkers - 1 do
    local _, pos, _ = reaper.GetTakeStretchMarker(take, i)
    local absPos = itemPos + (pos / playbackRate)
    msg("\nStretch marker " .. i .. " trouvé à la position relative: " .. pos)
    msg("Position absolue du stretch marker: " .. absPos)
    
    local nearestPos, _ = findNearestMarker(absPos)
    
    local newPos = (nearestPos - itemPos) * playbackRate
    msg("Nouvelle position relative du stretch marker: " .. newPos)
    
    reaper.SetTakeStretchMarker(take, i, newPos)
  end
  
  reaper.Undo_EndBlock("Déplacer les stretch markers vers les markers de projet", -1)
  
  reaper.UpdateArrange()
end

msg("Début de l'exécution du script")
main()
msg("Fin de l'exécution du script")