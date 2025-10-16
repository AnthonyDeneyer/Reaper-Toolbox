# DM Session - Prepare Video Regions

A powerful Reaper script for automating the duplication and organization of media items (video, audio, MIDI) with intelligent spacing, automatic region creation, and marker placement.

## Features

- **Smart Duplication**: Create multiple copies of each selected item with configurable spacing
- **Intelligent Alignment**: Automatically align items to whole seconds for clean organization
- **Automatic Regions**: Each group of duplicated items gets its own named region
- **Marker Placement**: Start and end markers are automatically added to each item
- **Interactive GUI**: Configure all settings through an intuitive ReaImGui interface
- **Real-time Preview**: See timeline calculations and validate before applying
- **Flexible Configuration**: Per-item settings for copies and spacing
- **Universal Support**: Works with all media types (video, audio, MIDI, empty items)

## Requirements

- **Reaper**: Version 6.0 or higher
- **ReaImGui**: Install from ReaPack (Extensions > ReaPack > Browse packages > search "ReaImGui")

## Installation

1. Copy all files to your Reaper Scripts folder:
   - `DM_Session - Prepare Video Regions.lua`
   - `DM_Session - Prepare Video Regions_Core.lua`
   - `DM_Session - Prepare Video Regions_GUI.lua`

2. In Reaper: Actions > Show action list > New action > Load ReaScript
3. Select `DM_Session - Prepare Video Regions.lua`
4. (Optional) Assign a keyboard shortcut or toolbar button

## Usage

### Basic Workflow

1. **Select Items**: Select one or more items in your Reaper timeline
2. **Run Script**: Execute the script from your action list or assigned shortcut
3. **Configure**: In the GUI window:
   - Set number of copies for each item
   - Adjust spacing between items
   - Configure global settings (group spacing, alignment)
4. **Preview**: Review the timeline calculation and validation
5. **Apply**: Click "Apply" to create the duplicates

### GUI Overview

#### Global Settings
- **Spacing between groups**: Time gap between different item groups (default: 5 seconds)
- **Align items to whole seconds**: Round all positions to nearest second
- **Show preview**: Toggle preview panel visibility

#### Items Configuration
For each selected item:
- **Active**: Toggle checkbox to include/exclude from processing
- **Item Name**: Displays name without file extension
- **Copies**: Number of duplicates to create (1-100)
- **Spacing**: Minimum gap between copies in seconds (0-60)
- **Duration**: Shows original item length

#### Bulk Actions
- **Select All**: Enable all items
- **Deselect All**: Disable all items
- **Reset All Settings**: Return to default values (1 copy, 1s spacing)

#### Preview Panel
- Shows total duration of generated timeline
- Displays validation issues (overlaps, etc.)
- Expandable timeline details with exact positions

### Example Use Cases

#### Scenario 1: Video Repetition for Motion Design
You have 3 video clips that need to repeat 5 times each with 1 second spacing:

1. Select all 3 video items
2. Run script
3. Set "Copies" to 5 for each item
4. Keep spacing at 1.0 seconds
5. Result: Each video repeats 5 times, aligned to seconds, with regions and markers

#### Scenario 2: Audio Sample Grid
Create a grid of audio samples with precise spacing:

1. Select audio items
2. Set different copy counts per item
3. Adjust spacing to 2.0 seconds
4. Set group spacing to 10 seconds
5. Result: Clean grid layout with clear separation between groups

## How It Works

### Processing Pipeline

1. **Collection**: Gathers all selected items with properties (position, length, track)
2. **Calculation**: Computes timeline positions based on:
   - Original item duration
   - Configured number of copies
   - Spacing between copies
   - Group spacing
   - Second alignment (if enabled)
3. **Validation**: Checks for overlaps and issues
4. **Creation**: Generates duplicates with:
   - Copied takes and properties
   - Precise positioning
   - Markers at start/end
   - Named regions per group
5. **Finalization**: Single undo point for entire operation

### Timeline Calculation

For each item group:
```
Position calculation:
- First item: currentPosition (rounded if alignment enabled)
- Next items: previousEnd + spacing (rounded if alignment enabled)
- Group end: lastItemStart + itemDuration

Region: Spans from group start to group end
Markers: Placed at each item start and end position
```

### File Structure

```
DM_Session - Prepare Video Regions.lua       # Entry point, initialization, main loop
DM_Session - Prepare Video Regions_Core.lua  # Core logic: calculation, duplication, validation
DM_Session - Prepare Video Regions_GUI.lua   # ReaImGui interface and state management
```

## Technical Details

### Core Functions

#### `Core.GetSelectedItems()`
Collects all selected items with metadata

#### `Core.CalculateTimeline(itemConfigs, groupSpacing, alignToSeconds)`
Computes positions for all duplicates

#### `Core.ApplyTimeline(timeline)`
Creates items, regions, and markers in one undo block

#### `Core.ValidateTimeline(timeline)`
Checks for overlaps and issues

### Item Properties Copied

When duplicating items, the script preserves:
- All takes with their sources
- Take properties (volume, pan, pitch, playrate, start offset)
- Item properties (volume, fades, colors)
- Active take selection

### Limitations

- Maximum 100 copies per item (configurable in code)
- Maximum 60 seconds spacing (configurable in code)
- Markers are unnamed (for visual reference only)
- Original items are repositioned (first copy uses original item)

## Troubleshooting

### "Missing Dependency" Error
Install ReaImGui from ReaPack:
1. Extensions > ReaPack > Browse packages
2. Search for "ReaImGui"
3. Install and restart Reaper

### "No Items Selected" Error
Select at least one item in the timeline before running the script

### Items Overlapping
Increase spacing values or reduce number of copies

### Script Not Appearing in Action List
Ensure all 3 `.lua` files are in the same directory

## Tips & Best Practices

1. **Start Small**: Test with 1-2 items first to understand the behavior
2. **Use Preview**: Always check the preview before applying
3. **Group Spacing**: Use larger group spacing (5-10s) for better organization
4. **Alignment**: Enable second alignment for cleaner timeline appearance
5. **Undo**: Everything is in one undo point - use Ctrl+Z if needed
6. **Performance**: Large copy counts (50+) may take a few seconds to process

## Version History

### v1.0.0 (2025-01-16)
- Initial release
- ReaImGui interface
- Item duplication with configurable copies and spacing
- Automatic region and marker creation
- Real-time preview and validation
- Support for all media types

## Credits

**Author**: DEMUTE
**License**: MIT
**Contact**: [Your contact info]

## License

MIT License - Feel free to modify and distribute

---

For bug reports or feature requests, please contact the author or submit an issue to the repository.
