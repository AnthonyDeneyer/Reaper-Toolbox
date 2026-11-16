# DM MIDI Performance Editor

ReaImGui tool for REAPER (theme of DM XYZ-Pad) to edit MPE MIDI performances, in one window:

- **Envelopes** — smooth / thin / amount on selected CC points, Shape nodes (keeps the detail), freehand Limits (Rescale or Clip).
- **Velocity** — offset, spread, node shape, metric accent patterns from the time signature.
- **Pattern** — reshape written chords and melodies: draw a rhythm and a movement, the selected notes (local pool per bar) are redistributed on it. Polish (break repeats), shapes and classic figures, Limits, Restack chords, pattern library.
- **Auto channel** toggle (MIDI editor follows the channel under the mouse in CC lanes).

Requires ReaImGui 0.10 (and SWS for Auto channel).

Script: `DM_MIDI_PerformanceEditor.lua`
