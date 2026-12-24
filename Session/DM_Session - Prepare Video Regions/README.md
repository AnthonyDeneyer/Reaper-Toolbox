# DM Session - Prepare Video Regions

Duplicates the selected items (video, audio, MIDI) with configurable spacing, and
creates a named region per group plus markers at the start and end of each copy.

## Installation

1. Install ReaImGui through ReaPack (ReaTeam Extensions repository).
2. Download or clone the whole Toolbox repository and keep its folder structure:
   the script needs the `Lib` folder.
3. In REAPER: *Actions > Show action list > New action > Load ReaScript*, then choose
   `DM_Session - Prepare Video Regions.lua`.

## Usage

1. Place the edit cursor where the first group should start.
2. Select the items and run the script. The list follows the selection.
3. Set the copies and spacing of each item, then click **Apply**.

### Global settings

- **Spacing between groups**: gap between the groups of two items (5 s by default).
- **Align items to whole seconds**: rounds each start position up to the next second.
  Copies with a spacing of 0 stay back to back.

### Per item

- **Active**: includes or excludes the item.
- **Copies**: total number of items in the group, original included (1-100, 3 by default).
- **Spacing**: minimum gap between copies (0-60 s, 1 s by default).

When several rows are selected in the list, a batch bar edits them together.

## Good to know

- The original item is **moved**: it becomes the first copy of its group.
- Each region takes the name of its item, without the file extension. Markers are unnamed.
- Everything is a single undo point.

## License

MIT
