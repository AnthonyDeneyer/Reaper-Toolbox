-- @description Takes - Reset gain to 0dB
-- @author DM
-- @version 1.0
-- @about Remet le volume (gain) de toutes les takes des items sélectionnés à 0 dB.
--        La polarité (phase inversée) de chaque take est conservée.

local item_count = reaper.CountSelectedMediaItems(0)
if item_count == 0 then return end

reaper.Undo_BeginBlock()
reaper.PreventUIRefresh(1)

for i = 0, item_count - 1 do
  local item = reaper.GetSelectedMediaItem(0, i)
  local take_count = reaper.CountTakes(item)
  for t = 0, take_count - 1 do
    local take = reaper.GetTake(item, t)
    if take then
      local vol = reaper.GetMediaItemTakeInfo_Value(take, "D_VOL")
      -- Un volume négatif signifie polarité inversée : on garde le signe
      local new_vol = (vol < 0) and -1.0 or 1.0
      reaper.SetMediaItemTakeInfo_Value(take, "D_VOL", new_vol)
    end
  end
end

reaper.PreventUIRefresh(-1)
reaper.UpdateArrange()
reaper.Undo_EndBlock("Reset gain des takes à 0 dB", -1)
