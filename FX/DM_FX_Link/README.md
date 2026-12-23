# DM FX Link

Links X instances of the same plugin in REAPER: parameter changes made on one
instance are replicated on the others. Works on track FX, input FX and item
take FX — and a single link may mix them, so a track FX can drive a take FX.

## Installation

1. ReaImGui must be installed (ReaPack > ReaTeam Extensions).
2. Drop the `DM_FX_Link` folder into your REAPER Scripts folder.
3. Run `DM_FX_Link.lua` (Actions > Load ReaScript). The script can be assigned
   to a toolbar button; its on/off state is reflected there.

## Usage

**New link** tab:

1. Pick a plugin from the dropdown — it lists every plugin present at least
   twice in the project, on tracks and on item takes alike.
2. Tick the instances to link and pick the **master**, the reference instance.
   Each row is one FX instance, described by two columns: **Lives on** (the
   track, or the item and its position for a take FX — dimmed `track chain`
   when the FX sits in the track's own chain) and **FX slot** (`Track FX 1`,
   `Take FX 1`, or the name you gave the slot in REAPER). `Show` selects the
   track or the item and opens the plugin; `Selected` ticks the instances
   living on selected tracks or selected items.
3. **Create link**.

### View menu

Two display options, both remembered between sessions:

- **Group by track** — one collapsible folder per track, with the track name
  written once and the rows shortened accordingly (`Track FX 1`, `Take FX 1`).
  It pays off when many items on a few tracks carry take FX; the flat list is
  shorter when the plugin simply sits once per track. The folder checkbox ticks
  or unticks every instance on that track at once.
- **Selection only** — lists nothing but the instances living on selected
  tracks and selected items, for a much shorter list. Everything downstream
  follows that filter: the tick-all buttons, the instance count and what
  **Create link** actually builds. An instance ticked earlier and since
  filtered out never joins a link silently.

The link is live immediately: move a parameter on any linked instance and the
others follow.

**Links** tab lists the existing links. Each one can be paused with its
checkbox, renamed, and reconfigured.

### Modes

- **Bidirectional** — editing any instance updates the others.
- **Master only** — the master drives; edits made on any other instance are
  pulled back to the master's value.

### Per-link options

- **Bypass** — enabling or bypassing one instance does the same on the others.
- **Wet / Delta** — REAPER appends Bypass, Wet and Delta to every plugin's
  parameter list. They stay out of the link by default, so each instance can
  keep its own dry/wet balance.
- **Align to master** — copies every parameter of the master onto the others
  right away.
- **Copy full state** — copies the master's native plugin state: current preset,
  loaded impulse, active band count, anything not exposed as a parameter. Handy
  after a preset change. Not available for JSFX, which have no state chunk.
- **More > Add instance** — adds another instance of the same plugin to an
  existing link.

### Rescan

The instance list refreshes on its own. REAPER has no "FX added/removed" event,
so the trigger is `GetProjectStateChangeCount`, which moves on any project
modification — adding, removing or reordering a plugin included. A floor of
0.25 s keeps a burst of edits from rescanning every frame, and a 1 s fallback
catches what the counter does not report (track and item selection, mostly).

The **Rescan** button in the menu bar forces a scan immediately, for the rare
case where something still looks out of date.

### Global settings (Sync menu)

- **Enabled** — master switch. Links stay stored while it is off.
- **Detect on open windows only** — only reads parameters from instances whose
  UI is open. Cheaper on very large plugins, but changes made from the TCP, a
  MIDI controller or an automation lane are no longer propagated.
- **Scan take FX** — look for linkable plugins on item takes as well as on
  tracks. Turn it off on very large projects to keep the scan cheap; existing
  take FX links keep working either way.
- **Detection rate** — 30 Hz by default. Lower it if a very heavy plugin
  (hundreds of parameters across many instances) hurts performance.

## How it works

REAPER exposes no callback for FX parameter changes, so detection is done by
**comparative polling**: on every tick, each parameter's current value is
compared to the last value observed *on that instance*. Whichever moved is the
source, and its value is written to the others.

Comparing per instance (rather than against a single reference value) is what
avoids oscillation with plugins that quantize incoming values: the value
actually applied is read back after writing, so a plugin's correction
propagates on the next pass instead of ping-ponging.

Instances are identified by GUID, never by index — **track GUID + FX GUID** for
track FX, **item GUID + take GUID + FX GUID** for take FX — so adding, removing
or reordering plugins in a chain does not break a link. An instance deleted from
the project is flagged as missing and simply skipped.

Track FX and take FX go through an API dispatch table (`TrackFX_*` vs
`TakeFX_*`), so the sync engine only ever sees a "host" and never needs to know
which kind it is. That is what lets one link mix both.

## Scope and limits

- Works on **track FX**, **input FX**, **master track FX** (monitoring FX
  included) and **item take FX**.
- Take FX links survive moving, renaming and trimming an item. They do **not**
  survive an edit that replaces the item or the take: glue, re-record, or the
  right-hand half of a split, which is a brand new item with a new GUID. The
  instance then shows up as missing and has to be re-added.
- Resolving a take FX after its item pointer went stale costs a sweep of every
  item in the project, since REAPER has no `GetItemByGUID`. It only happens
  once per stale member, but it is why take FX scanning can be turned off.
- Links are stored **in the project** (`ProjExtState`): they come back when the
  project is reopened and follow project tab switches. They only apply while
  the script is running.
- Linked instances must be the **same plugin**; the creation panel only ever
  offers compatible instances. Plugins are matched on their canonical identity
  (`fx_ident`) and parameter count, never on their displayed name — renaming an
  FX slot in REAPER does not split it away from its siblings. A renamed slot is
  listed under the name REAPER shows for it.
- In bidirectional mode, a change coming from an **automation lane** is treated
  like any other and propagates. Switch the link to master mode or pause it
  during playback if that is not wanted.
- Syncing writes parameters directly and creates no undo points. Only **Align
  to master** and **Copy full state** are undoable.
