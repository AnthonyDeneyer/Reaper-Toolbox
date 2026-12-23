# DM MIDI Performance Editor

ReaImGui tool for REAPER (theme of DM XYZ-Pad) to edit MPE MIDI performances, in one window:

- **Envelopes** — smooth / thin / amount on selected CC points, resolution (add or resample points on a 1/4…1/128 grid, across gaps), Shape nodes (keeps the detail), freehand Limits (Rescale or Clip), rhythmic Pattern (Euclidean circles + drawable steps, Scale/Replace, Glide, Vary / Jitter random, Amount per lane, points added at step edges), bar / step grid on the graph.
- **Velocity** — offset, spread, node shape, metric accent patterns from the time signature, or your own (Custom: Euclidean circles with levels + a drawable step row).
- **Pattern** — reshape written chords and melodies: draw a rhythm and a movement, the selected notes (local pool per bar) are redistributed on it. Polish (break repeats), shapes and classic figures, Limits, Restack chords, pattern library.
- **Auto channel** toggle (MIDI editor follows the channel under the mouse in CC lanes).

Requires ReaImGui 0.10 (and SWS for Auto channel).

Script: `DM_MIDI_PerformanceEditor.lua`
