# Reaper Toolbox

A collection of REAPER scripts. A single repo, one folder per category.

| Script | Purpose | ReaImGui |
|---|---|---|
| **Dialogue** / [DM_DialogueLeveler](Dialogue/DM_DialogueLeveler) | Batch dialogue leveling and QC (peak / loudness) | yes |
| **FX** / [DM_FX_Link](FX/DM_FX_Link) | Links multiple instances of the same plugin (track, input and take FX) | yes |
| **Items** / DM_Items - Reposition | Spaces items like a Wwise random container: random order, delay, trigger rate or crossfade | yes (0.10+) |
| **Items** / DM_Items - Randomize envelope | LFO or random pattern on take envelopes | yes (0.10+) |
| **Items** / DM_Items - Render in place selected items | Glues each selected item with its take FX, pre-roll and tail | yes (0.10+) |
| **Items** / DM_Items - Shepard Tone | Builds a Shepard tone from the selected item | yes (0.10+) |
| **Items** / DM_Items - Trim from Anchor | Trims items around the snap offset, start or end | yes |
| **Markers** / DM_Markers - Add at start of selected items | Adds a marker at the start of each selected item | no |
| **MIDI** / [DM_MIDI_PerformanceEditor](MIDI/DM_MIDI_PerformanceEditor) | Edits MPE MIDI performances: envelopes, velocity, patterns, auto channel (SWS) | yes (0.10+) |
| **MIDI** / [SBS_Midi to Sheet Music](MIDI/SBS_Midi%20to%20Sheet%20Music) | Displays the project's MIDI tracks as sheet music | yes (0.10+) |
| **Session** / [DM_Session - Prepare Video Regions](Session/DM_Session%20-%20Prepare%20Video%20Regions) | Duplicates items with spacing, regions and markers | yes |
| **Subproject** / DM_Subproject - Rename Pieces | Renames subproject pieces after the item they cover | no |
| **Takes** / DM_Takes - Align stretch markers to markers | Snaps stretch markers to the nearest project markers | no |
| **Takes** / DM_Takes - Reset gain to 0dB | Resets take volume to 0 dB, preserving polarity | no |
| **Tracks** / DM_Tracks - Create bus above selected tracks and send to it | Creates a bus above the selected tracks and sends them to it | no |

## Installation

In REAPER: *Actions > Show action list > New action > Load ReaScript*, then choose the `.lua` file.
Install ReaImGui through ReaPack (ReaTeam Extensions repository).

The Dialogue Leveler specs (`DM_DialogueLeveler_Specs.toml`) stay local and are ignored by git.
If the file is missing, the script creates one with its default values on first launch.

## Shared look (ReaImGui)

All ReaImGui tools get the DM-XYZ-Pad look from `Lib/DM_UI.lua`, which must be shipped with them.
This file is a **copy**: the source is the `DemuteReaImGui` repo, whose `sync.ps1` updates the copy. Do not edit it here.

```lua
local dir = debug.getinfo(1, 'S').source:match('^@?(.*[\\/])')
local UI = dofile(dir .. '../Lib/DM_UI.lua')   -- '../../Lib/' from a subfolder
local ImGui = UI.imgui('0.10')                 -- instead of require('imgui')('0.10')
```

## Conventions

- **Name**: `DM_<Category> - <Action>.lua`, in the `<Category>/` folder.
- **Multiple files**: a subfolder named after the script, inside its category.
- **Header**: `@description`, `@author`, `@version`, `@about`; `@noindex` for modules.
- **Commits**: start with the script name, e.g. `DM_Items - Trim from Anchor: fix ...`.
- **Branches**: temporary, one per change (`trim-from-anchor/fix-xyz`), merged into `main`.

History of a single script:

```
git log -- "Items/DM_Items - Trim from Anchor.lua"
```

## Imported history

`DM_DialogueLeveler` (`ReaDialogLeveler` repo), `DM_Session - Prepare Video Regions`
(`Reaper Video Setter` repo) and `DM_MIDI_PerformanceEditor` (local repo) were imported with all their commits. The original hash
is in the `Imported-From` line of each message.
