-- @description Markers - Add at start of selected items
-- @author Anthony Deneyer
-- @version 1.0.0
-- @about
--   Adds a project marker at the start of each selected item.

-- Crée un marqueur au début de chaque item sélectionné

-- Compte le nombre d'items sélectionnés
local num_selected_items = reaper.CountSelectedMediaItems(0)

-- Vérifie s'il y a des items sélectionnés
if num_selected_items > 0 then
    -- Parcourt tous les items sélectionnés
    for i = 0, num_selected_items - 1 do
        -- Récupère l'item sélectionné
        local item = reaper.GetSelectedMediaItem(0, i)
        
        -- Récupère la position de début de l'item
        local item_start_position = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
        
        -- Ajoute un marqueur à cette position
        reaper.AddProjectMarker2(0, false, item_start_position, 0, "", -1, 0)
    end
    
    -- Rafraîchit l'affichage pour voir les nouveaux marqueurs
    reaper.UpdateTimeline()
else
    reaper.ShowMessageBox("Aucun item sélectionné.", "Erreur", 0)
end
