# Reaper Toolbox

A collection of REAPER scripts for sound design, dialogue, MIDI and session work.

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

With [ReaPack](https://reapack.com/) (recommended, includes updates):

1. *Extensions > ReaPack > Import repositories*, then paste:
   ```
   https://github.com/AnthonyDeneyer/Reaper-Toolbox/raw/main/index.xml
   ```
2. *Extensions > ReaPack > Browse packages*, then install **Reaper Toolbox**. All the scripts appear in the action list.
3. For the scripts marked "yes" in the ReaImGui column, also install ReaImGui (ReaTeam Extensions repository).

Manually: download the whole repository, keep its folder structure (the scripts with an interface need the `Lib` folder), then load the `.lua` files with *Actions > Show action list > New action > Load ReaScript*.
