-- @description DM Dialogue Leveler (inspired by Naughty Dog's GDC "Customized Reaper Pipeline for Dialogue" leveling tool)
-- @version 1.7.1
-- @author DM
-- @about
--   Batch dialogue leveler for REAPER (ReaImGui).
--   * Presets hold a list of projections / categories. Each one has a Peak spec (sample or true peak),
--     a Loudness spec (RMS, LUFS-M max, LUFS-S max or LUFS-I), a QC range, an optional "long file" rule,
--     name match terms and the envelope variables (Cycles, Window, Tension).
--   * Modes: Item volume, Take volume envelope, or Both (item volume for the overall gain,
--     envelope dips for the syllables / phrases still over spec) - "hand leveled" style.
--   * Custom search + "Filter Takes" to keep only matching items selected.
--   * Analyze Max / Analyze Full for QC, Level Peaks / Level Loudness to level. Runs in background, can be cancelled.
--   Requires ReaImGui (ReaPack > ReaTeam Extensions).

local SCRIPT_NAME  = "DM Dialogue Leveler"
local VERSION      = "1.7.1"
local EXT          = "DM_DialogueLeveler"
local SPEC_VERSION = 4
local FINE_HOP     = 0.005 -- analysis resolution (s): 5 ms blocks, every window is built from them

if not reaper.ImGui_GetBuiltinPath then
  reaper.MB("This script requires ReaImGui.\nInstall it with ReaPack: Extensions > ReaPack > Browse packages > 'ReaImGui'.", SCRIPT_NAME, 0)
  return
end
package.path = reaper.ImGui_GetBuiltinPath() .. '/?.lua'
local ImGui = require 'imgui' '0.9'

local script_path = debug.getinfo(1, 'S').source:match("^@?(.*[\\/])") or ""
local SPEC_FILE   = script_path .. "DM_DialogueLeveler_Specs.toml"

---------------------------------------------------------------------------------------------------
-- Utils
---------------------------------------------------------------------------------------------------
local LOG10 = math.log(10)
local function log10(x) return math.log(x) / LOG10 end
local function to_db(a) a = math.abs(a or 0); if a <= 1e-10 then return -200 end return 20 * log10(a) end
local function to_amp(d) return 10 ^ (d / 20) end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function round(x) return math.floor(x + 0.5) end

local function deep_copy(t)
  if type(t) ~= "table" then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = deep_copy(v) end
  return o
end

local function fmt_db(v)
  if v == nil then return "-" end
  if v <= -150 then return "-inf" end
  return string.format("%.1f", v)
end
local function fmt_delta(v)
  if v == nil then return "-" end
  return string.format("%+.1f", v)
end

---------------------------------------------------------------------------------------------------
-- Measurement types
---------------------------------------------------------------------------------------------------
local PEAK_TYPES = { { id = "sample", label = "Sample Peak", short = "Peak", unit = "dBFS" },
                     { id = "true",   label = "True Peak",   short = "TP",   unit = "dBTP" } }
local LOUD_TYPES = { { id = "rms",    label = "RMS max",    short = "RMS",    unit = "dB" },
                     { id = "lufs_m", label = "LUFS-M max", short = "LUFS-M", unit = "LUFS" },
                     { id = "lufs_s", label = "LUFS-S max", short = "LUFS-S", unit = "LUFS" },
                     { id = "lufs_i", label = "LUFS-I",     short = "LUFS-I", unit = "LUFS" } }
local function type_info(list, id)
  for _, t in ipairs(list) do if t.id == id then return t end end
  return list[1]
end

---------------------------------------------------------------------------------------------------
-- Tooltips (shown after a long hover on a label / field)
---------------------------------------------------------------------------------------------------
local TIPS = {
  projections = "Categories (projections) of the current preset.\n\nClick = load its values in the panel on the right (and fill Custom Search if the category has 'Name match' terms).\nDouble-click = also select every item of the project matching its 'Name match' (replaces the selection).\nRight-click = add, duplicate, rename, move or delete a category.",
  only_session = "Show only the categories that have files in this project.\n\nThe number next to each category is how many items of the project match its 'Name match' (greyed out when 0). Categories without Name match have no count and are always shown.",
  preset = "Spec preset. Each preset has its own list of categories and values (e.g. one preset per project or per client spec).\n\nNew = empty preset, Copy = duplicate the current one, Rename, Delete.\nEverything is saved in DM_DialogueLeveler_Specs.toml next to the script (human editable).",
  peak_type = "How the peak is measured.\n\n- Sample Peak: highest sample value (dBFS).\n- True Peak: real peak between samples, 4x oversampled as per ITU-R BS.1770 (dBTP). This is what most delivery specs ask for (e.g. -6 dBTP).",
  peak = "Peak limit of the category.\n\n- Level Peaks: the file is brought to this peak value.\n- Level Loudness: used as a ceiling when 'Loudness keeps Peak spec' is ticked (Global settings). Passages going over get an envelope dip (Envelope / Both modes) or limit the gain (Item mode).\n- QC: above it = PEAK OVER.",
  loud_type = "Loudness measurement used for leveling and QC.\n\n- RMS max: loudest RMS over a 'Window' ms window.\n- LUFS-M max: loudest momentary loudness (400 ms). Best for grunts / short files.\n- LUFS-S max: loudest short-term loudness (3 s). For long files.\n- LUFS-I: integrated (gated) loudness of the whole file. Best for dialogue lines.",
  loud = "Loudness target of the category, in the unit of the measurement chosen above.\n\nLevel Loudness brings every file to this value. QC compares the measured value with this target + the Range.",
  lo = "Lowest accepted value below the target (negative or 0).\n\ne.g. target -21 and Range - = -3: a file at -24 is OK, at -24.5 it is QUIET.\nOnly used by QC (Analyze), not by leveling.",
  hi = "Highest accepted value above the target (positive or 0).\n\ne.g. target -21 and Range + = +3: a file at -18 is OK, at -17.5 it is LOUD.\nOnly used by QC (Analyze), not by leveling.",
  cycles = "Controls how many envelope points are created (Envelope / Both modes).\n\nDips closer than Cycles x Window are merged into one.\n- Low: many small, granular dips (can sound like pumping).\n- High: fewer points, one dip covers a whole syllable or phrase (more natural).\nTypically 2 to 4.\n\nCurve envelope: gaps shorter than Cycles x Window between two dips are bridged.",
  window = "Analysis resolution, in milliseconds.\n\n- Sets the time precision of the envelope dips (and the RMS window).\n- Low (20-50 ms): follows every syllable.\n- High (100+ ms): smoother, fewer points.\nDoesn't change the LUFS definitions (400 ms / 3 s stay fixed).",
  tension = "Shape of the transitions around an envelope dip (0 to 1).\n\n- 0: long linear ramps (V shape), very smooth transitions.\n- 1: short curved ramps (square shape), the dip hugs the syllable.\nBase ramp length is set with 'Ramp ms' (Global settings), deep dips get longer ramps (Max slope).\n\nCurve envelope: speed of the ramps, 0 = slow (1/4 of Max slope), 1 = Max slope.",
  long_len = "'Long files' rule (0 = off).\n\nItems at least this long (seconds) use the 'Long' measurement and target instead of the normal loudness.\ne.g. short grunts in LUFS-M, grunts longer than 3 s in LUFS-S. The Range stays the same.",
  long_type = "Loudness measurement used for long files (see 'Long >= (s)').",
  long_target = "Loudness target for long files (see 'Long >= (s)'). Range - / + also applies.",
  match = "Search terms linked to the category.\n\nWhen you click the category they're copied into Custom Search: then just press Filter Takes to keep only this category's files.\nSyntax: space separated terms (all required), 'a|b' = a or b, '-word' = exclude.\ne.g. 'vo laugh'  /  'dialog gameplay -shout'",
  ramp_ms = "Base length (ms) of the ramps before / after an envelope dip (block dips and Ride).\n\nTension shortens it (tension 1 = 20% of this value), Max slope lengthens it for deep dips, and the release is 'Release' times longer. Longer = smoother transitions, but the dip bleeds onto neighbouring sounds.",
  curve_env = "How the loudness dips are drawn (Envelope / Both modes, Ride off).\n\n- Ticked (curve): the envelope follows the level like a gentle compressor drawn as points. Each dip is only as deep as needed at each moment, goes down ahead of the syllable (attack), comes back slowly (release), then the curve is simplified to a few points.\n- Unticked (block): classic flat-bottomed dips (one depth for the whole merged region).\n\nCurve: Cycles = gaps shorter than Cycles x Window are bridged, Tension = speed of the ramps (0 slow, 1 fast).",
  max_slope = "Fastest the envelope may move, in dB per 10 ms (all layers).\n\nA ramp is lengthened when its change would be faster than this: a deep dip gets a long ramp, a small one stays short.\n- 1: very gentle.\n- 2: hand-leveling feel (6 dB in 30 ms).\n- 5+: fast, can be heard as pumping.\nPeak dips may move 4x faster (transients).",
  release_mult = "Release / attack ratio.\n\nThe gain comes back up this many times slower than it goes down, like a compressor's release. 1 = symmetric (old behaviour), 2-3 = natural.",
  hysteresis = "Extra margin (dB) to leave a dip.\n\nA dip starts when the level goes over spec by more than Tolerance and only ends when it falls back under (Tolerance - Hysteresis). Avoids dips flickering on / off with the level.",
  hold_tails = "Word endings, breaths and air are not lifted (Envelope / Both modes).\n\nWithout it, when a dip ends the gain comes back up during the decay of the word, which brings up its ending, the breath and the room tone after it.\nWith it, the gain may go down anywhere but only comes back up at the start of the next word (just before its attack, which masks the move). No word after = held to the end of the item.\nRide: the decay of each syllable keeps that syllable's gain.",
  breaths = "Detects breaths and keeps them down (Envelope / Both modes).\n\nA breath = a part more than 'Breath under' dB below the file's speech level, with no pitch (aperiodic noise, YIN pitch detection) and lasting at least 100 ms.\n- Curve envelope: a breath never gets more gain than the speech on either side of it.\n- Ride: breaths count as silence (never boosted, they keep the gain of the word next to them).\n- Envelope QC: breaths count as quiet parts for LIFTED.\nVoiced sounds (even soft words, moans) have a pitch and are not breaths.",
  breath_db = "Breaths: how far under the file's speech level (dB) a part must be to be a breath candidate.\n12 = default. Higher = only quieter breaths. Loud gasps in efforts are louder than that and stay content.",
  ride_floor_db = "Ride: what counts as speech, in dB under the file's speech level (95th percentile of the Ride loudness).\n\nBelow that (air, room tone, quiet noises, breaths) is treated as silence: never boosted, it keeps the gain of the word next to it.\n- 20: default.\n- 30: quieter syllables are ridden too.\n- 12: only the body of the performance is ridden.",
  onset_db = "How loud a new word must be to count as an onset (Hold tails), in dB under the file's speech level (95th percentile of the 10 ms level).\n\nAn onset = the level rises 10 dB from its lowest point and is above this.\n- -20: breaths and air don't count as onsets (default).\n- -30: quiet words count too, but loud breaths may release the gain.\n- -12: only clearly spoken onsets.",
  qc_env = "Envelope QC: checks what the leveling does INSIDE each file, which the loudness spec can't see.\n\n- LIFTED: the quiet parts (breaths, air, word endings) get more gain than the speech: they come up in the mix.\n- RESHAPED: the envelope moves the speech itself a lot (the performance's dynamics are changed).\nA file can be right on spec and still be flagged: listen to it. Shown in 'Issues' and as QC markers.",
  qc_low_db = "Envelope QC: what counts as a quiet part, in dB under the file's speech level (95th percentile of the 10 ms level).\n20 = breaths, air, decays. Lower = only the quietest parts are checked.",
  qc_lift_db = "Envelope QC: LIFTED when the quiet parts get more than this many dB of gain above the speech's (90th percentile of the quiet parts vs median of the speech).",
  qc_range_db = "Envelope QC: RESHAPED when the gain applied to the speech spreads over more than this many dB (10th to 90th percentile).\nLeveling should mostly move whole words, a big spread means the performance is reshaped.",
  peak_max_db = "Maximum depth (dB) of a dip placed on a single peak going over the limit.\n\nWhat's left above is taken off the overall gain instead, so a plosive can't punch a deep hole in the envelope.",
  simplify_db = "Removes the envelope points that aren't needed (dB, 0 = off).\n\nThe envelope is redrawn with as few points as possible while staying within this many dB of the computed one. It is only ever lowered, never raised, so peaks stay under the limit; the overall gain then puts the file back on target.\n- 0.25: close to the computed curve.\n- 0.5: good balance.\n- 1+: very few points, hand-leveling look.",
  peak_release_ms = "Release (ms) of the dips placed on peaks (peak limit layer and Smooth peaks).\n\nThe attack stays short (Smooth ramp), the gain comes back over this time: no more '5 ms in / 5 ms out' gain clicks.",
  percentile = "Envelope / Both modes: how the overall gain is chosen.\n\nItem volume puts this percentile of the active windows on target; louder passages get dips. The gain is then refined so the measurement lands right on target.\n- 90: 'hand leveling' style (body of the file on target, peaks tamed).\n- 100: gain based on the loudest passage (almost no dips).",
  gate_db = "Silence threshold (dB RMS).\n\nQuieter windows are ignored when computing the gain and the dips (silences, room tone, reverb tails). Doesn't change LUFS-I, which has its own BS.1770 gating.",
  max_boost = "Maximum gain (dB) an item can receive.\n\nAvoids pushing up an almost empty or very quiet file (and its noise floor). If the target isn't reached because of this limit, the value is shown in orange in the results.",
  ceiling = "Absolute peak ceiling after leveling, in the category's peak type (Sample or True Peak).\n\nAlways applied, even when 'Loudness keeps Peak spec' is unticked.",
  tolerance = "Margin (dB) before creating an envelope dip.\n\nA passage must be over spec by more than this to be corrected. Higher = fewer points, cleaner envelope.",
  ride = "Ride the level syllable by syllable, like a very precise compressor + expander drawn as envelope points.\n\nSyllables louder than the file's median level are turned down, quieter ones turned up; then the overall gain puts the file back on its loudness target (and under the Peak spec).\n\nUnticked: Naughty Dog behaviour, only dips on what goes over spec.\nIgnored in Item mode. Loudness is measured (K-weighted) over Window, min 100 ms. Cycles / Tension / Ramp shape the envelope.",
  ride_range = "Dead zone around the file's median level (LU).\n\nSyllables within +/- this range are left alone; only the part beyond it is corrected.\n- Small (0-1): very even, like heavy compression.\n- Large (3-6): only the outliers are touched, most natural.",
  ride_amount = "How much of the correction is applied, like a compression ratio.\n\n100% = syllables are brought fully to the edge of the range.\n50% = halfway there, keeps more of the original dynamics.",
  ride_cut = "Maximum gain reduction the ride applies on a loud syllable (dB).\n\nThe Peak spec can still dip further if a peak goes over.",
  ride_boost = "Maximum gain the ride adds on a quiet syllable (dB).\n\nKeep it low (2-4 dB) so breaths and noise aren't lifted. Windows under the Gate are never boosted. Max 6 dB (take envelope limit).",
  smooth = "Gently rounds the peaks that stick out of the surrounding level, like a fast compressor placed before your processing chain.\n\nEach 5 ms block whose peak is more than 'Crest threshold' above the local RMS (Window) gets a short envelope dip. Leveling then works on the smoothed sound, so every stage does a little and no single process does all the work.\n\nIgnored in Item mode.",
  smooth_crest = "How far a peak may stick out above the local RMS (Window) before it's reduced, in dB.\n\nVoice is typically 10-14 dB of crest. Lower = more peaks touched (more compression), higher = only the spikes (plosives, hard attacks).",
  smooth_amount = "Share of the excess removed, like a compression ratio.\n\n50% = a peak 4 dB over the threshold is reduced by 2 dB. 100% = brought right to the threshold.",
  smooth_max = "Maximum reduction on a single peak (dB). Keeps the smoothing gentle: 2-4 dB is usually inaudible.",
  smooth_ramp = "Attack / release of each peak dip (ms).\n\nShort (1-3 ms) = only the transient is touched but can click on low sounds. Longer (5-10 ms) = smoother, takes a bit of the syllable with it.",
  i_dip_above = "LUFS-I categories only (dialogue).\n\nThe overall gain brings the integrated loudness on target; words whose LUFS-M goes more than this above the target get an envelope dip.\ne.g. target -21 and 4: dips on words above -17 LUFS-M.",
  rms_keeps_peak = "Ticked: Level Loudness levels loudness AND peaks in one pass. The file goes to the loudness target while staying under the category's Peak spec: passages that would go over get a dip (Envelope / Both) or the gain is limited (Item).\nUnticked: only the 'Ceiling' is respected.",
  plan_chain = "Level Peaks / Loudness / Auto Level: plan the envelope and the gain on the item AS IT COMES OUT of the chain (take FX, track FX, folders, master), not on the raw file.\n\ne.g. a plosive your EQ removes no longer holds the gain down, a de-esser or a fader is taken into account.\n\nEach item is rendered once through the chain (REAPER render, a temporary file deleted right after), quietly enough that the limiters / clippers of the chain don't work: they stay a safety net. Slower (one render per batch).\nTick Measure via master too, to check and correct the final level at the master.",
  chain_drive = "How much the chain correction may push an item into the limiters / clippers of your chain (dB).\n\n- 0: the limiters stay a safety net. If raising an item only makes them work, the raise is given back and the item stays QUIET.\n- 2-3: they may shave the few peaks the envelope can't remove (a plosive, a hard consonant).\n\nMeasured: the tool raises the item, re-measures at the master and checks how much of the raise the chain ate.",
  dry_max_corr = "Maximum gain change (dB, up or down) the chain correction may apply to an item after leveling.\n\nThe correction is meant to compensate what your chain does to the level (EQ, compressor, limiter: a few dB). When the target needs more than this, the item is flagged instead of being pushed hard into the limiters (which would crush it).",
  dry_run = "Measure through the WHOLE processing chain - take FX, track FX, folders and the master - with REAPER's own dry run render, instead of the raw item.\n\n- Analyze / Auto Analyze: the values are the ones of what you hear at the master.\n- Level / Auto Level: after leveling, the items are measured through the chain and their item volume is corrected (up to 2 correction passes + a check), e.g. when a limiter or compressor changes the loudness. Each correction pass is its own undo point.\n\nEach item is rendered alone, with its own channel count (mono files as mono). Your render settings are restored after each measurement. True peak is REAPER's when available, otherwise estimated from the tool's true peak shifted by the change of the sample peak through the chain.\nSlower: about 2 s per batch of 40 items + 0.2 s per item, per pass.",
  qc_markers = "After each Analyze / Auto Analyze, every out-of-spec item gets a project marker at its start, named with its status, e.g.\n  QC QUIET -11.0 LU | LUFS-M -23.0 (target -12, -3/+3) | Projected | vo_..._01.wav\n\nTo check afterwards or to report to the client. Colored like the status.\n- Auto modes: an item whose name matches no category gets a 'QC NO CATEGORY' marker (purple).\n- The analyzed items' old QC markers are replaced (an item back in spec loses its marker).\n- Markers of items not analyzed stay.\n- 'Clear QC markers' (results area) removes them all.\n- Only markers starting with 'QC ' are touched.",
  qc_muffled = "Flags MUFFLED files (dull, band-limited, over-cleaned in RX...).\n\nMeasures the share of energy above 5 kHz in the active parts of the file (the 'HF' value, dB vs total energy) and compares it to the other files of the same category in the same run.\nShown in the 'Issues' column and as a QC marker. Nothing is changed in the file.",
  muffle_db = "A file is MUFFLED when its HF value is this many dB below the median of its category (in the same Analyze / Level run, at least 4 files of the category).\n\nLower = more sensitive.",
  muffle_abs = "A file is MUFFLED anyway when its HF value is under this level (dB), even alone in its category.\n\nTypical clean close-mic dialogue: about -15 to -30 dB. Band-limited at 4 kHz (phone, heavy low-pass): under -40 dB.\nCheck the HF column of Analyze Full on your own files to tune it.",
  qc_clipping = "Flags CLIPPED files: runs of 3+ identical samples at the file's own peak (flat tops).\n\nAlso finds files that clipped at recording and were normalized down afterwards. Shown in the 'Issues' column and as a QC marker. Nothing is changed in the file.",
  clip_events = "Number of flat runs needed to flag a file as CLIPPED.\n\n1 = any flat top. Higher ignores one isolated sample run.",
  mono_dual = "Measures mono files as dual mono (+3 LU), like some meters do.\n\nSet it so values match the client's QC tool. Off by default (BS.1770: mono = one channel).",
  search = "Filter on take names, used by 'Filter Takes'.\n\nSpace separated terms, all required, case-insensitive.\n'a|b' = a or b, '-word' = exclude.\ne.g. 'vo laugh'  /  'effort hard|heavy'  /  'dialog -menu'\nFilled automatically by the category's 'Name match'.",
  relevel_oos = "Re-level only the items the results table shows OUT OF SPEC (LOUD / QUIET / PEAK OVER), from the latest Analyze or Level of each item.\n\n- Items never leveled are leveled as usual.\n- Leveled items in spec are kept as they are.\n- Leveled items without analysis data are skipped: run Analyze (or Auto Analyze) first.\n\nRecording issues (MUFFLED / CLIPPED) don't count: leveling can't fix them.",
  relevel = "Ticked: every selected item is (re)leveled.\nUnticked: items already leveled by the tool are skipped. Handy to work in batches over thousands of files without redoing what's done.",
  mode = "What the tool changes.\n\n- Item: item volume only, the whole file goes up / down (good for short efforts).\n- Envelope: take volume envelope only (base level + dips, boost limited to +6 dB).\n- Both: item volume for the overall gain + envelope dips on what goes over. Closest to hand leveling.",
  analyze_max = "Measures each selected item (item volume + envelope included) against the category: peak, loudness (category's measurement), distance to target and status OK / LOUD / QUIET / PEAK OVER.",
  analyze_full = "Like Analyze Max but with every measurement: Sample Peak, True Peak, RMS, LUFS-M, LUFS-S, LUFS-I and length.",
  filter = "Keeps only the items whose take name matches Custom Search.\n\n- Items selected: the selection is narrowed to the matching ones.\n- Nothing selected: the whole project is searched and the matching items are selected.",
  cancel = "Stops the running analysis / leveling. Nothing is changed.",
  level_peak = "Levels the selected items so their peak (Sample or True Peak, per category) sits at the 'Peak' value. Loudness is not targeted.",
  level_loud = "Levels the selected items to the category's loudness target (and the 'Long' target for long files), with the chosen Mode. One undo point for the whole batch.\n\nWith 'Loudness keeps Peak spec' ticked (Global settings, default) the Peak spec is respected at the same time: '+ TP' / '+ Peak' in the button name.",
  auto = "Levels every item with the category that matches its file name (Name match terms of the current preset), in one pass and one undo point.\n\n- Scope: the selected items, or the whole project when nothing is selected.\n- A name matching several categories uses the most specific one (most terms); equal ties are shown in orange.\n- Items matching no category are not touched and listed in the results.\n- Uses the current Mode, each category's own loudness / peak / envelope / ride / smoothing settings, and 'Re-level Items'.",
  auto_analyze = "QC of every item against the category that matches its file name (same rules as Auto Level): peak, loudness (each category's own measurement), distance to target and status OK / LOUD / QUIET / PEAK OVER.\n\n- Scope: the selected items, or the whole project when nothing is selected.\n- Items matching no category are listed, not checked.\n- 'Out-of-spec only' then lists everything to fix.",
  reset = "Puts the selected items back to their original state: item volume 0 dB and take volume envelope removed (not just emptied). The take volume, take FX and fades are not touched.\n\nOne undo point (Ctrl+Z to get the leveling back).",
}

local ctx -- created later

local function long_tip(key)
  local text = TIPS[key]
  if not text then return end
  if ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_DelayNormal | ImGui.HoveredFlags_NoSharedDelay) then
    if ImGui.BeginTooltip(ctx) then
      ImGui.PushTextWrapPos(ctx, ImGui.GetFontSize(ctx) * 30)
      ImGui.Text(ctx, text)
      ImGui.PopTextWrapPos(ctx)
      ImGui.EndTooltip(ctx)
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Specs (stored in DM_DialogueLeveler_Specs.toml next to the script)
---------------------------------------------------------------------------------------------------
local PARAM_DEFAULTS = {
  peak = -6, peak_type = "sample",
  loud = -20, loud_type = "rms",
  lo = -1, hi = 1,
  long_len = 0, long_type = "lufs_s", long_target = -20,
  cycles = 3, window = 50, tension = 0.3,
  match = "",
  ride = false, ride_range = 2, ride_amount = 100, ride_cut = 8, ride_boost = 4,
  smooth = true, smooth_crest = 12, smooth_amount = 50, smooth_max = 3, smooth_ramp = 5,
}

local function P(peak, loud, cycles, window, tension)
  local p = deep_copy(PARAM_DEFAULTS)
  p.peak, p.loud, p.cycles, p.window, p.tension = peak, loud, cycles, window, tension
  return p
end

local ND_PROJ = { "Custom", "Breaths", "Whispered", "Self", "Spoken", "Spojected", "Projected", "Combat-Projected", "Everything" }

-- NOTE: Lines / Efforts values are placeholders (Naughty Dog style presets).
local function default_specs()
  return {
    version = SPEC_VERSION,
    order = { "Lines", "Efforts" },
    sets = {
      ["Lines"] = { projections = deep_copy(ND_PROJ), params = {
        ["Custom"]           = P(-6,  -20, 3, 50, 0.3),
        ["Breaths"]          = P(-20, -36, 2, 60, 0.2),
        ["Whispered"]        = P(-15, -31, 3, 50, 0.3),
        ["Self"]             = P(-12, -27, 3, 50, 0.3),
        ["Spoken"]           = P(-8,  -23, 3, 50, 0.3),
        ["Spojected"]        = P(-6,  -21, 3, 50, 0.3),
        ["Projected"]        = P(-4,  -18, 3, 40, 0.4),
        ["Combat-Projected"] = P(-3,  -16, 3, 40, 0.4),
        ["Everything"]       = P(-6,  -20, 3, 50, 0.3),
      } },
      ["Efforts"] = { projections = deep_copy(ND_PROJ), params = {
        ["Custom"]           = P(-6,  -20, 2, 30, 0.3),
        ["Breaths"]          = P(-18, -34, 2, 40, 0.2),
        ["Whispered"]        = P(-14, -30, 2, 30, 0.3),
        ["Self"]             = P(-10, -25, 2, 30, 0.3),
        ["Spoken"]           = P(-6,  -21, 2, 30, 0.3),
        ["Spojected"]        = P(-4,  -19, 2, 30, 0.3),
        ["Projected"]        = P(-3,  -16, 2, 30, 0.4),
        ["Combat-Projected"] = P(-2,  -14, 2, 30, 0.4),
        ["Everything"]       = P(-4,  -18, 2, 30, 0.3),
      } },
    },
    other = {
      ramp_ms        = 40,
      percentile     = 90,
      gate_db        = -50,
      max_boost      = 24,
      ceiling        = -1,
      tolerance      = 0.5,
      curve_env      = true,
      max_slope      = 2.0,
      release_mult   = 2.5,
      hysteresis     = 1.0,
      hold_tails     = true,
      breaths        = true,
      breath_db      = 12,
      ride_floor_db  = 20,
      onset_db       = -20,
      peak_max_db    = 6.0,
      peak_release_ms = 30,
      simplify_db    = 0.5,
      rms_keeps_peak = true,
      i_dip_above    = 4,
      mono_dual      = false,
      dry_run        = false,
      dry_max_corr   = 6,
      chain_drive    = 0,
      plan_chain     = true,
      qc_markers     = true,
      qc_muffled     = true,
      muffle_db      = 8,
      muffle_abs     = -38,
      qc_clipping    = true,
      clip_events    = 3,
      qc_env         = true,
      qc_low_db      = 20,
      qc_lift_db     = 3,
      qc_range_db    = 8,
    },
  }
end

local function fix_params(p)
  if type(p.rms) == "number" and type(p.loud) ~= "number" then p.loud = p.rms end -- v1 -> v2
  p.rms = nil
  for k, v in pairs(PARAM_DEFAULTS) do if type(p[k]) ~= type(v) then p[k] = deep_copy(v) end end
  p.peak_type = type_info(PEAK_TYPES, p.peak_type).id
  p.loud_type = type_info(LOUD_TYPES, p.loud_type).id
  p.long_type = type_info(LOUD_TYPES, p.long_type).id
  return p
end

---------------------------------------------------------------------------------------------------
-- Spec file: TOML (human editable). One [[preset]] per preset, one [[preset.category]] per category,
-- in display order. A legacy DM_DialogueLeveler_Specs.lua is converted once and kept as .bak.
---------------------------------------------------------------------------------------------------
local SPEC_LEGACY = script_path .. "DM_DialogueLeveler_Specs.lua"
local spec_error  = nil -- set when the TOML can't be read: the file is then never overwritten
local spec_warn   = nil -- unknown keys, renamed duplicates...

local PARAM_KEYS = {
  { "match",         "name terms copied into Custom Search ('a|b' = or, '-x' = exclude)" },
  { "peak_type",     "\"sample\" | \"true\"" },
  { "peak",          "peak limit (dBFS or dBTP)" },
  { "loud_type",     "\"rms\" | \"lufs_m\" | \"lufs_s\" | \"lufs_i\"" },
  { "loud",          "loudness target" },
  { "lo",            "QC range below target (<= 0)" },
  { "hi",            "QC range above target (>= 0)" },
  { "long_len",      "items >= this many seconds use long_type / long_target (0 = off)" },
  { "long_type",     "" },
  { "long_target",   "" },
  { "cycles",        "dips closer than cycles x window are merged" },
  { "window",        "analysis window (ms)" },
  { "tension",       "0 = long linear ramps, 1 = short square ramps" },
  { "ride",          "turn down loud / turn up quiet syllables" },
  { "ride_range",    "dead zone around the median (LU)" },
  { "ride_amount",   "% of the correction applied" },
  { "ride_cut",      "max cut (dB)" },
  { "ride_boost",    "max boost (dB, <= 6)" },
  { "smooth",        "gently smooth peaks sticking out of the local level" },
  { "smooth_crest",  "peaks more than this above the local RMS are reduced (dB)" },
  { "smooth_amount", "% of the excess removed (like a ratio)" },
  { "smooth_max",    "max reduction per peak (dB)" },
  { "smooth_ramp",   "attack / release of the peak dips (ms)" },
}
local OTHER_KEYS = {
  { "ramp_ms",        "base ramp length around a dip (ms)" },
  { "percentile",     "Both / Envelope: percentile of the loud windows put on target" },
  { "gate_db",        "windows under this RMS (dB) are ignored" },
  { "max_boost",      "max gain applied to an item (dB)" },
  { "ceiling",        "absolute peak ceiling" },
  { "tolerance",      "over spec by more than this = dip (dB)" },
  { "curve_env",      "true = dips follow the level (curve), false = flat-bottomed block dips" },
  { "max_slope",      "fastest envelope move (dB per 10 ms), deep dips get longer ramps" },
  { "release_mult",   "the gain comes back this many times slower than it goes down" },
  { "hysteresis",     "a dip ends only below (tolerance - hysteresis) (dB)" },
  { "hold_tails",     "the gain only comes back up at the next word onset (word endings / breaths / air not lifted)" },
  { "breaths",        "breaths (quiet, no pitch, >= 100 ms) never get more gain than the speech around them" },
  { "breath_db",      "Breaths: only parts more than this many dB under the file's speech level can be breaths" },
  { "ride_floor_db",  "Ride only rides what is within this many dB of the file's speech level (the rest = silence)" },
  { "onset_db",       "Hold tails: a word onset must be within this many dB of the file's speech level" },
  { "peak_max_db",    "max depth of a dip on one peak, the rest lowers the overall gain (dB)" },
  { "peak_release_ms", "release of the dips placed on peaks (ms)" },
  { "simplify_db",    "points removed while the envelope stays within this many dB (0 = off)" },
  { "rms_keeps_peak", "Level Loudness also keeps peaks under the Peak spec" },
  { "i_dip_above",    "LUFS-I: dips where LUFS-M goes this far above target" },
  { "mono_dual",      "mono files measured as dual mono (+3 LU)" },
  { "dry_run",        "measure through the whole chain up to the master (REAPER dry run, slower)" },
  { "dry_max_corr",   "max gain change (dB) the chain correction may apply to an item" },
  { "plan_chain",     "leveling is planned on each item rendered through its whole chain (EQ, FX, master)" },
  { "chain_drive",    "dB the chain correction may push an item into the limiters of the chain (0 = never)" },
  { "qc_markers",     "Analyze puts a marker with the status on every out-of-spec item" },
  { "qc_muffled",     "flag muffled files (little energy above 5 kHz)" },
  { "muffle_db",      "MUFFLED when this many dB below the median of its category" },
  { "muffle_abs",     "MUFFLED anyway under this HF level (dB, energy above 5 kHz vs total)" },
  { "qc_clipping",    "flag clipped files (flat runs of samples at the file's peak)" },
  { "clip_events",    "CLIPPED from this many flat runs" },
  { "qc_env",         "flag envelopes that bring up quiet parts (LIFTED) or reshape the speech (RESHAPED)" },
  { "qc_low_db",      "quiet parts = more than this many dB under the file's speech level" },
  { "qc_lift_db",     "LIFTED when the quiet parts get this many dB more gain than the speech" },
  { "qc_range_db",    "RESHAPED when the gain on the speech spreads over more than this (dB)" },
}

local TOML_HEADER = [==[
# DM Dialogue Leveler - spec presets
#
# Edit freely, then More > Reload spec file in the tool (changes made in the tool are saved here,
# so reload before editing in the tool again). Comments you add are not kept when the tool saves.
#
# [other]              global settings
# [[preset]]           one block per preset: name = "..."
# [[preset.category]]  one block per category of the preset above, in display order: name = "..." + values.
#                      Missing values take their default.
]==]

local function toml_value(v)
  local tv = type(v)
  if tv == "boolean" then return tostring(v) end
  if tv == "number" then
    if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
    return (string.format("%.6f", v):gsub("0+$", ""):gsub("%.$", ".0"))
  end
  local s = tostring(v):gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' elseif c == "\\" then return "\\\\"
    elseif c == "\n" then return "\\n" elseif c == "\t" then return "\\t"
    else return string.format("\\u%04X", c:byte()) end
  end)
  return '"' .. s .. '"'
end

local function save_specs(specs)
  if spec_error then return false end
  local out = { TOML_HEADER, "version = " .. SPEC_VERSION .. "                                 # file format, don't change", "" }
  local function kv(key, v, comment, width)
    local line = string.format("%-" .. (width or 14) .. "s = %s", key, toml_value(v))
    if comment and comment ~= "" then line = string.format("%-44s # %s", line, comment) end
    out[#out + 1] = line
  end
  out[#out + 1] = "[other]"
  for _, k in ipairs(OTHER_KEYS) do kv(k[1], specs.other[k[1]], k[2], 14) end
  for si, sn in ipairs(specs.order) do
    local set = specs.sets[sn]
    out[#out + 1] = ""
    out[#out + 1] = "# " .. string.rep("=", 98)
    out[#out + 1] = "[[preset]]"
    kv("name", sn)
    for ci, pn in ipairs(set.projections) do
      local p = set.params[pn]
      out[#out + 1] = ""
      out[#out + 1] = "  [[preset.category]]"
      out[#out + 1] = "  " .. string.format("%-14s = %s", "name", toml_value(pn))
      for _, k in ipairs(PARAM_KEYS) do
        -- comments only on the first category of the first preset, to keep the file readable
        local line = string.format("  %-14s = %s", k[1], toml_value(p[k[1]]))
        if si == 1 and ci == 1 and k[2] ~= "" then line = string.format("%-46s # %s", line, k[2]) end
        out[#out + 1] = line
      end
    end
  end
  local f = io.open(SPEC_FILE, "wb")
  if not f then return false end
  f:write(table.concat(out, "\n") .. "\n")
  f:close()
  return true
end

-- Minimal TOML reader: comments, [table], [[array.of.tables]], key = string / number / bool / array.
local function toml_parse(text)
  local root = { other = {}, preset = {} }
  local cur, ln = root, 0
  local function fail(msg) return nil, string.format("line %d: %s", ln, msg) end

  local function parse_value(s)
    local c = s:sub(1, 1)
    if c == '"' then
      local out, i = {}, 2
      while i <= #s do
        local ch = s:sub(i, i)
        if ch == '"' then return table.concat(out), s:sub(i + 1) end
        if ch == "\\" then
          local e = s:sub(i + 1, i + 1)
          local map = { n = "\n", t = "\t", r = "\r", ['"'] = '"', ["\\"] = "\\" }
          if map[e] then out[#out + 1] = map[e]; i = i + 2
          elseif e == "u" then
            local cp = tonumber(s:sub(i + 2, i + 5), 16)
            out[#out + 1] = (cp and cp < 128) and string.char(cp) or "?"; i = i + 6
          else return nil, nil, "bad escape \\" .. e end
        else
          out[#out + 1] = ch; i = i + 1
        end
      end
      return nil, nil, "unterminated string"
    elseif c == "'" then
      local str, rest = s:match("^'([^']*)'(.*)$")
      if not str then return nil, nil, "unterminated string" end
      return str, rest
    elseif c == "[" then
      local arr, rest = {}, s:sub(2)
      while true do
        rest = rest:match("^%s*(.*)$")
        if rest:sub(1, 1) == "]" then return arr, rest:sub(2) end
        local v, r2, e = parse_value(rest)
        if e then return nil, nil, e end
        arr[#arr + 1] = v
        rest = r2:match("^%s*(.*)$")
        if rest:sub(1, 1) == "," then rest = rest:sub(2)
        elseif rest:sub(1, 1) ~= "]" then return nil, nil, "expected ',' or ']' in array" end
      end
    else
      local w, rest = s:match("^([%w%.%+%-_]+)(.*)$")
      if not w then return nil, nil, "missing value" end
      if w == "true" then return true, rest end
      if w == "false" then return false, rest end
      local n = tonumber((w:gsub("_", "")))
      if not n then return nil, nil, "invalid value '" .. w .. "' (strings need quotes)" end
      return n, rest
    end
  end

  text = text:gsub("^\239\187\191", "")
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    ln = ln + 1
    local s = line:gsub("\r$", ""):match("^%s*(.-)%s*$")
    if s == "" or s:sub(1, 1) == "#" then
      -- nothing
    elseif s:sub(1, 2) == "[[" then
      local name, rest = s:match("^%[%[%s*([^%]]-)%s*%]%](.*)$")
      if not name or not rest:match("^%s*$") and not rest:match("^%s*#") then return fail("bad table header") end
      if name == "preset" then
        cur = { category = {} }
        root.preset[#root.preset + 1] = cur
      elseif name == "preset.category" then
        local pr = root.preset[#root.preset]
        if not pr then return fail("[[preset.category]] before any [[preset]]") end
        cur = {}
        pr.category[#pr.category + 1] = cur
      else
        return fail("unknown table [[" .. name .. "]]")
      end
    elseif s:sub(1, 1) == "[" then
      local name, rest = s:match("^%[%s*([^%]]-)%s*%](.*)$")
      if not name or not rest:match("^%s*$") and not rest:match("^%s*#") then return fail("bad table header") end
      if name ~= "other" then return fail("unknown table [" .. name .. "]") end
      cur = root.other
    else
      local key, rest = s:match("^([%w_%-]+)%s*=%s*(.*)$")
      if not key then key, rest = s:match('^"([^"]+)"%s*=%s*(.*)$') end
      if not key then return fail("expected key = value") end
      local v, r2, e = parse_value(rest)
      if e then return fail(e) end
      if not r2:match("^%s*$") and not r2:match("^%s*#") then return fail("unexpected text after the value of '" .. key .. "'") end
      if cur[key] ~= nil then return fail("duplicate key '" .. key .. "'") end
      cur[key] = v
    end
  end
  return root
end

local function specs_from_toml(root)
  local def = default_specs()
  local warns = {}
  local specs = { version = SPEC_VERSION, order = {}, sets = {}, other = {} }
  for k, v in pairs(def.other) do
    local x = root.other[k]
    if x ~= nil and type(x) ~= type(v) then warns[#warns + 1] = "[other] " .. k .. ": wrong type, default used" end
    if type(x) == type(v) then specs.other[k] = x else specs.other[k] = v end -- ('and/or' would turn false into the default)
  end
  for k in pairs(root.other) do if def.other[k] == nil then warns[#warns + 1] = "[other] unknown key '" .. k .. "'" end end
  for i, pr in ipairs(root.preset) do
    local name = (type(pr.name) == "string" and pr.name:match("%S")) and pr.name or ("Preset " .. i)
    while specs.sets[name] do name = name .. " (2)"; warns[#warns + 1] = "duplicate preset renamed '" .. name .. "'" end
    local set = { projections = {}, params = {} }
    for j, c in ipairs(pr.category or {}) do
      local cn = (type(c.name) == "string" and c.name:match("%S")) and c.name or ("Category " .. j)
      while set.params[cn] do cn = cn .. " (2)"; warns[#warns + 1] = name .. ": duplicate category renamed '" .. cn .. "'" end
      local p = deep_copy(PARAM_DEFAULTS)
      for k, v in pairs(c) do
        if k ~= "name" then
          if PARAM_DEFAULTS[k] == nil then warns[#warns + 1] = name .. " / " .. cn .. ": unknown key '" .. k .. "'"
          elseif type(v) ~= type(PARAM_DEFAULTS[k]) then warns[#warns + 1] = name .. " / " .. cn .. ": '" .. k .. "' has the wrong type, default used"
          else p[k] = v end
        end
      end
      set.projections[#set.projections + 1] = cn
      set.params[cn] = fix_params(p)
    end
    if #set.projections == 0 then set.projections = { "Custom" }; set.params.Custom = deep_copy(PARAM_DEFAULTS) end
    specs.sets[name] = set
    specs.order[#specs.order + 1] = name
  end
  if #specs.order == 0 then
    warns[#warns + 1] = "no [[preset]] in the file, default presets used"
    specs.order, specs.sets = def.order, def.sets
  end
  return specs, warns
end

-- legacy Lua spec file (v1 / v2) -> internal structure
local function load_legacy_lua()
  local def = default_specs()
  local chunk = loadfile(SPEC_LEGACY)
  if not chunk then return nil end
  local ok, t = pcall(chunk)
  if not ok or type(t) ~= "table" or type(t.sets) ~= "table" then return nil end
  if (tonumber(t.version) or 1) < 2 then
    local plist = (type(t.projections) == "table" and #t.projections > 0) and t.projections or ND_PROJ
    for name, set in pairs(t.sets) do
      if type(set) == "table" and set.params == nil then
        local list, known = {}, {}
        for _, pn in ipairs(plist) do if type(set[pn]) == "table" then list[#list + 1] = pn; known[pn] = true end end
        for pn, v in pairs(set) do if not known[pn] and type(v) == "table" then list[#list + 1] = pn end end
        local params = {}
        for _, pn in ipairs(list) do params[pn] = set[pn] end
        t.sets[name] = { projections = list, params = params }
      end
    end
    if type(t.order) ~= "table" then t.order = {} end
    for _, n in ipairs(def.order) do
      if not t.sets[n] then t.sets[n] = def.sets[n]; t.order[#t.order + 1] = n end
    end
  end
  local specs = { version = SPEC_VERSION, order = {}, sets = {}, other = {} }
  local seen = {}
  local names = {}
  for _, n in ipairs(type(t.order) == "table" and t.order or {}) do names[#names + 1] = n end
  for n in pairs(t.sets) do names[#names + 1] = n end
  for _, n in ipairs(names) do
    local set = t.sets[n]
    if type(set) == "table" and not seen[n] then
      seen[n] = true
      local s = { projections = {}, params = {} }
      for _, pn in ipairs(type(set.projections) == "table" and set.projections or {}) do
        if type(pn) == "string" and not s.params[pn] then
          s.projections[#s.projections + 1] = pn
          s.params[pn] = fix_params(type(set.params) == "table" and type(set.params[pn]) == "table" and set.params[pn] or deep_copy(PARAM_DEFAULTS))
        end
      end
      if #s.projections == 0 then s.projections = { "Custom" }; s.params.Custom = deep_copy(PARAM_DEFAULTS) end
      specs.sets[n] = s
      specs.order[#specs.order + 1] = n
    end
  end
  local o = type(t.other) == "table" and t.other or {}
  for k, v in pairs(def.other) do if type(o[k]) == type(v) then specs.other[k] = o[k] else specs.other[k] = v end end
  if #specs.order == 0 then return nil end
  return specs
end

local function load_specs()
  spec_error, spec_warn = nil, nil
  local f = io.open(SPEC_FILE, "rb")
  if f then
    local txt = f:read("a")
    f:close()
    local root, e = toml_parse(txt)
    if not root then
      spec_error = "Spec file error, " .. e .. ". Fix it then More > Reload spec file (the file won't be overwritten meanwhile)."
      return default_specs()
    end
    local specs, warns = specs_from_toml(root)
    if #warns > 0 then spec_warn = table.concat(warns, "\n") end
    -- file written by an older version: save it in the current format
    if (tonumber(root.version) or 3) < 4 then
      save_specs(specs)
    end
    return specs
  end
  -- first run of this version: convert the legacy Lua file (kept as .bak) or write the defaults
  local specs = load_legacy_lua()
  local converted = specs ~= nil
  specs = specs or default_specs()
  save_specs(specs)
  if converted then os.rename(SPEC_LEGACY, SPEC_LEGACY .. ".bak") end
  return specs
end

---------------------------------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------------------------------
local MODES = { "Item", "Envelope", "Both" }
local MODE_ITEM, MODE_ENV, MODE_BOTH = 1, 2, 3

local S = {
  specs    = load_specs(),
  set_name = reaper.GetExtState(EXT, "set"),
  proj     = reaper.GetExtState(EXT, "proj"),
  mode     = tonumber(reaper.GetExtState(EXT, "mode")) or MODE_BOTH,
  relevel  = reaper.GetExtState(EXT, "relevel") ~= "0",
  relevel_oos = reaper.GetExtState(EXT, "relevel_oos") == "1",
  search   = reaper.GetExtState(EXT, "search"),
  job      = nil,
  results  = nil,
  status   = "",
  dock_req = nil,
  popup    = nil,
  edit_name = "",
  edit_target = nil,
  top_h    = tonumber(reaper.GetExtState(EXT, "top_h")) or 400,
  only_session = reaper.GetExtState(EXT, "only_session") == "1",
  left_w   = tonumber(reaper.GetExtState(EXT, "left_w")),
  results_id = 0,
}

local function cur_set() return S.specs.sets[S.set_name] end
local function cur_params() return cur_set().params[S.proj] end

local function validate_selection()
  if not S.specs.sets[S.set_name] then S.set_name = S.specs.order[1] end
  local set = cur_set()
  if not set.params[S.proj] then S.proj = set.projections[1] end
end
validate_selection()
S.mode = clamp(math.floor(S.mode), 1, 3)

local function save_ui_state()
  reaper.SetExtState(EXT, "set", S.set_name or "", true)
  reaper.SetExtState(EXT, "proj", S.proj or "", true)
  reaper.SetExtState(EXT, "mode", tostring(S.mode), true)
  reaper.SetExtState(EXT, "relevel", S.relevel and "1" or "0", true)
  reaper.SetExtState(EXT, "relevel_oos", S.relevel_oos and "1" or "0", true)
  reaper.SetExtState(EXT, "search", S.search or "", true)
end

local function select_projection(pn)
  S.proj = pn
  local m = cur_params().match
  if m and m:match("%S") then S.search = m end
  save_ui_state()
end

-- true when the item is shorter than the measurement window (it's then padded with silence and reads low)
local function is_padded(ltype, len)
  return (ltype == "lufs_s" and len < 3.0) or ((ltype == "lufs_m" or ltype == "lufs_i") and len < 0.4)
end

-- loudness spec for an item (long file rule)
local function effective_loud(prm, len)
  if prm.long_len and prm.long_len > 0 and len >= prm.long_len then
    return prm.long_type, prm.long_target, true
  end
  return prm.loud_type, prm.loud, false
end

---------------------------------------------------------------------------------------------------
-- Item helpers
---------------------------------------------------------------------------------------------------
local function take_name(take)
  local _, n = reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", "", false)
  return n or ""
end

local function get_selected_audio_items()
  local list = {}
  for i = 0, reaper.CountSelectedMediaItems(0) - 1 do
    local item = reaper.GetSelectedMediaItem(0, i)
    local take = reaper.GetActiveTake(item)
    if take and not reaper.TakeIsMIDI(take) then list[#list + 1] = item end
  end
  return list
end

local function is_leveled(item)
  local _, v = reaper.GetSetMediaItemInfo_String(item, "P_EXT:" .. EXT, "", false)
  return v ~= nil and v ~= ""
end

-- Per-item tags stored on the item (P_EXT, saved with the project):
-- * envelope QC approval: the user listened to a LIFTED / RESHAPED item and accepts it, until the item is
--   leveled again (or reset, or the approval cleared).
--   ITAG.get(item) -> date or nil, ITAG.set(item, on), ITAG.env(r, oth, ignore) sets the envelope flags of a row
-- * fingerprint of what the leveling wrote (item volume, take volume, take volume envelope), taken after the
--   last pass: a leveled item that no longer matches was adjusted by hand and is not re-leveled without a
--   clear decision. ITAG.stamp(item), ITAG.edited(item), ITAG.fp(item)
local ITAG = { key = "P_EXT:" .. EXT .. "_qcok", fkey = "P_EXT:" .. EXT .. "_fp", flags = { LIFTED = true, RESHAPED = true } }

function ITAG.fp(item)
  local take = reaper.GetActiveTake(item)
  local t = { string.format("%.5f", reaper.GetMediaItemInfo_Value(item, "D_VOL")) }
  if take then
    t[#t + 1] = string.format("%.5f", reaper.GetMediaItemTakeInfo_Value(take, "D_VOL"))
    local env = reaper.GetTakeEnvelopeByName(take, "Volume")
    if env then
      for i = 0, reaper.CountEnvelopePoints(env) - 1 do
        local _, tm, v, sh, tn = reaper.GetEnvelopePoint(env, i)
        t[#t + 1] = string.format("%.4f:%.4f:%d:%.2f", tm, v, sh, tn)
      end
    end
  end
  local h = -3750763034362895579 -- FNV-1a 64
  for b in table.concat(t, "|"):gmatch(".") do h = (h ~ b:byte()) * 1099511628211 end
  return string.format("%x", h)
end

function ITAG.stamp(item)
  if item and reaper.ValidatePtr2(0, item, "MediaItem*") then
    reaper.GetSetMediaItemInfo_String(item, ITAG.fkey, ITAG.fp(item), true)
  end
end

-- leveled by the tool, then changed by hand (items leveled before the fingerprint existed: never)
function ITAG.edited(item)
  if not (item and reaper.ValidatePtr2(0, item, "MediaItem*")) then return false end
  local _, f = reaper.GetSetMediaItemInfo_String(item, ITAG.fkey, "", false)
  return f ~= "" and is_leveled(item) and f ~= ITAG.fp(item)
end

function ITAG.get(item)
  if not (item and reaper.ValidatePtr2(0, item, "MediaItem*")) then return nil end
  local _, v = reaper.GetSetMediaItemInfo_String(item, ITAG.key, "", false)
  return v ~= "" and v or nil
end

function ITAG.set(item, on)
  if item and reaper.ValidatePtr2(0, item, "MediaItem*") then
    reaper.GetSetMediaItemInfo_String(item, ITAG.key, on and os.date("%Y-%m-%d %H:%M") or "", true)
  end
end

-- (re)computes LIFTED / RESHAPED in r.issues; approved items get r.approved instead (ignore = fresh leveling)
function ITAG.env(r, oth, ignore)
  local list = {}
  for w in (r.issues or ""):gmatch("[%u]+") do if not ITAG.flags[w] then list[#list + 1] = w end end
  local env = {}
  if oth.qc_env and r.qlift and r.qlift > oth.qc_lift_db then env[#env + 1] = "LIFTED" end
  if oth.qc_env and r.qrange and r.qrange > oth.qc_range_db then env[#env + 1] = "RESHAPED" end
  r.approved = nil
  local ok = #env > 0 and not ignore and ITAG.get(r.item)
  if ok then r.approved = ok
  else for _, w in ipairs(env) do list[#list + 1] = w end end
  r.issues = #list > 0 and table.concat(list, " + ") or nil
end

-- Space separated terms, all must match (case-insensitive). 'a|b' = a or b, '-term' excludes.
local function name_matches(name, query)
  name = name:lower()
  for term in query:lower():gmatch("%S+") do
    local neg = false
    if term:sub(1, 1) == "-" and #term > 1 then neg, term = true, term:sub(2) end
    local hit = false
    for alt in term:gmatch("[^|]+") do
      if name:find(alt, 1, true) then hit = true; break end
    end
    if hit == neg then return false end
  end
  return true
end

-- whole_project = true: the selection is replaced by every matching item of the project
local function filter_takes(whole_project)
  local q = S.search or ""
  if q:match("^%s*$") then S.status = "Custom Search is empty: nothing filtered."; return end
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  if whole_project then reaper.Main_OnCommand(40289, 0) end -- unselect all items
  local total, kept = reaper.CountSelectedMediaItems(0), 0
  if total > 0 then
    -- narrow the current selection
    for i = total - 1, 0, -1 do
      local item = reaper.GetSelectedMediaItem(0, i)
      local take = reaper.GetActiveTake(item)
      if take and name_matches(take_name(take), q) then kept = kept + 1
      else reaper.SetMediaItemSelected(item, false) end
    end
    S.status = string.format("Filter '%s': kept %d / %d selected items.", q, kept, total)
  else
    -- nothing selected: search the whole project and select the matches
    total = reaper.CountMediaItems(0)
    for i = 0, total - 1 do
      local item = reaper.GetMediaItem(0, i)
      local take = reaper.GetActiveTake(item)
      if take and name_matches(take_name(take), q) then
        reaper.SetMediaItemSelected(item, true); kept = kept + 1
      end
    end
    S.status = string.format(whole_project and "'%s': %d / %d items of the project selected."
      or "Filter '%s': nothing was selected, %d / %d items of the project selected.", q, kept, total)
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock(SCRIPT_NAME .. ": filter takes", -1)
end

local function select_only(items)
  reaper.PreventUIRefresh(1)
  reaper.Main_OnCommand(40289, 0) -- Item: Unselect all items
  for _, it in ipairs(items) do
    if reaper.ValidatePtr2(0, it, "MediaItem*") then reaper.SetMediaItemSelected(it, true) end
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
end

local function focus_item(item)
  if not reaper.ValidatePtr2(0, item, "MediaItem*") then return end
  select_only({ item })
  reaper.SetEditCurPos(reaper.GetMediaItemInfo_Value(item, "D_POSITION"), true, false)
  local tr = reaper.GetMediaItem_Track(item)
  if tr then reaper.SetOnlyTrackSelected(tr); reaper.Main_OnCommand(40913, 0) end -- scroll selected track into view
end

---------------------------------------------------------------------------------------------------
-- DSP: K-weighting (ITU-R BS.1770) and 4x true peak interpolation
---------------------------------------------------------------------------------------------------
local function k_coefs(sr)
  local f0, G, Q = 1681.974450955533, 3.999843853973347, 0.7071752369554196
  local K = math.tan(math.pi * f0 / sr)
  local Vh = 10 ^ (G / 20)
  local Vb = Vh ^ 0.4996667741545416
  local a0 = 1 + K / Q + K * K
  local s = { b0 = (Vh + Vb * K / Q + K * K) / a0, b1 = 2 * (K * K - Vh) / a0, b2 = (Vh - Vb * K / Q + K * K) / a0,
              a1 = 2 * (K * K - 1) / a0, a2 = (1 - K / Q + K * K) / a0 }
  f0, Q = 38.13547087602444, 0.5003270373238773
  K = math.tan(math.pi * f0 / sr)
  local d = 1 + K / Q + K * K
  local h = { a1 = 2 * (K * K - 1) / d, a2 = (1 - K / Q + K * K) / d }
  return s, h
end

-- BS.1770-4 Annex 2 polyphase FIR (4x, 12 taps per phase)
local TP_COEF = {
  { 0.0017089843750, 0.0109863281250, -0.0196533203125, 0.0332031250000, -0.0594482421875, 0.1373291015625,
    0.9721679687500, -0.1022949218750, 0.0476074218750, -0.0266113281250, 0.0148925781250, -0.0083007812500 },
  { -0.0291748046875, 0.0292968750000, -0.0517578125000, 0.0891113281250, -0.1665039062500, 0.4650878906250,
    0.7797851562500, -0.2003173828125, 0.1015625000000, -0.0582275390625, 0.0330810546875, -0.0189208984375 },
  { -0.0189208984375, 0.0330810546875, -0.0582275390625, 0.1015625000000, -0.2003173828125, 0.7797851562500,
    0.4650878906250, -0.1665039062500, 0.0891113281250, -0.0517578125000, 0.0292968750000, -0.0291748046875 },
  { -0.0083007812500, 0.0148925781250, -0.0266113281250, 0.0476074218750, -0.1022949218750, 0.9721679687500,
    0.1373291015625, -0.0594482421875, 0.0332031250000, -0.0196533203125, 0.0109863281250, 0.0017089843750 },
}

---------------------------------------------------------------------------------------------------
-- Analysis
--   Reads the take source (take volume forced to 0 dB and take volume envelope bypassed while reading)
--   into "hops" of Window/2. Per hop: sample peak, true peak, mean power, K-weighted power.
--   Every metric (RMS, LUFS-M/S/I, peaks) is rebuilt from the hops, with or without gains.
---------------------------------------------------------------------------------------------------
-- Channels the take really plays: the take channel mode (mono downmix / mono of one channel,
-- e.g. NVK subprojects) turns a multichannel source into mono.
-- Returns the effective channel count, the source channel count and the mono mode (nil, "mix" or a channel index).
local function take_channels(take)
  local src = reaper.GetMediaItemTake_Source(take)
  local snch = clamp(reaper.GetMediaSourceNumChannels(src) or 1, 1, 64)
  local cm = math.floor(reaper.GetMediaItemTakeInfo_Value(take, "I_CHANMODE") or 0)
  if snch > 1 and cm >= 2 and cm <= 66 then
    if cm == 2 then return 1, snch, "mix" end
    local ch = cm - 2 -- 3 = left, 4 = right, 5+ = channel 3+
    if ch <= snch then return 1, snch, ch end
  end
  return snch, snch, nil
end

local function rpp_in_chain(src)
  while src do
    if reaper.GetMediaSourceType(src, "") == "RPP_PROJECT" then return true end
    src = reaper.GetMediaSourceParent(src)
  end
  return false
end

-- REAPER's take audio accessor returns silence for subproject (.rpp) sources. Their rendered proxy
-- (<file>.rpp-PROX, a plain WAVE file) is read instead, through a temporary copy of the item whose
-- subproject source(s) point to the proxy. Returns the temporary item (to delete) or nil.
local function proxy_item(item)
  local _, ck = reaper.GetItemStateChunk(item, "", false)
  local _, proj_fn = reaper.EnumProjects(-1)
  local proj_dir = (proj_fn or ""):gsub("[/\\][^/\\]*$", "") -- for a relative FILE path
  local out, depth_skip, file, ok = {}, 0, nil, false
  local env_skip = 0
  for line in ck:gmatch("[^\n]+") do
    local l = line:match("^%s*(.-)%s*$")
    if depth_skip > 0 then
      if l:sub(1, 1) == "<" then depth_skip = depth_skip + 1
      elseif l == ">" then depth_skip = depth_skip - 1
      elseif depth_skip == 1 and not file then file = l:match('^FILE%s+"(.-)"') or l:match("^FILE%s+(%S+)") end
      if depth_skip == 0 then
        local p = (file or "") .. "-PROX"
        if not reaper.file_exists(p) then p = proj_dir .. "/" .. p end
        if reaper.file_exists(p) then ok = true end
        out[#out + 1] = "<SOURCE WAVE"; out[#out + 1] = 'FILE "' .. p .. '"'; out[#out + 1] = ">"
      end
    elseif env_skip > 0 then
      if l:sub(1, 1) == "<" then env_skip = env_skip + 1 elseif l == ">" then env_skip = env_skip - 1 end
    elseif l:match("^<SOURCE%s+RPP_PROJECT") then
      depth_skip, file = 1, nil
    elseif l:match("^<VOLENV") then
      env_skip = 1
    elseif not (l:match("^I?GUID ") or l:match("^SEL ")) then
      out[#out + 1] = line
    end
  end
  if not ok then return nil end
  local tmp = reaper.AddMediaItemToTrack(reaper.GetMediaItem_Track(item))
  reaper.SetItemStateChunk(tmp, table.concat(out, "\n") .. "\n", false)
  return tmp
end

-- QC: muffled = little energy above HF_FREQ (4th order high-pass), clipped = flat runs at the file's peak
local HF_FREQ   = 5000
local CLIP_RUN  = 3      -- identical consecutive samples = one flat top
local CLIP_EPS  = 2e-6   -- "identical" (a few 24-bit LSB)
local CLIP_MIN  = 0.05   -- ignore flat runs in quiet parts (digital silence, DC)
local CLIP_NEAR = 0.98   -- a flat top counts when it is at the file's peak (also after normalization)

local function hp_coefs(sr, f)
  local w0 = 2 * math.pi * f / sr
  local cw, al = math.cos(w0), math.sin(w0) / (2 * 0.7071)
  local a0 = 1 + al
  return { b0 = (1 + cw) / 2 / a0, b1 = -(1 + cw) / a0, b2 = (1 + cw) / 2 / a0, a1 = -2 * cw / a0, a2 = (1 - al) / a0 }
end

-- qc_only: only what the recording QC needs (peaks, power, HF, flat tops), no K-weighting: faster
local function analyze_item(item, window_ms, want_tp, mono_dual, want_hf, qc_only)
  local take = reaper.GetActiveTake(item)
  if not take or reaper.TakeIsMIDI(take) then return nil end
  local len   = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
  local tvol  = reaper.GetMediaItemTakeInfo_Value(take, "D_VOL")
  local ivol  = reaper.GetMediaItemInfo_Value(item, "D_VOL")
  local src   = reaper.GetMediaItemTake_Source(take)
  local sr    = reaper.GetMediaSourceSampleRate(src)
  if not sr or sr <= 0 then sr = 48000 end
  local nch, rnch, mono = take_channels(take)
  nch, rnch = clamp(nch, 1, 16), clamp(rnch, 1, 64)

  local env = reaper.GetTakeEnvelopeByName(take, "Volume")
  local env_chunk, env_active = nil, false
  if env and reaper.CountEnvelopePoints(env) > 0 then
    local _, ch = reaper.GetEnvelopeStateChunk(env, "", false)
    env_chunk = ch
    env_active = ch:match("\nACT 1") ~= nil or ch:match("\nACT%s") == nil
  end

  reaper.PreventUIRefresh(1)
  if tvol ~= 1 then reaper.SetMediaItemTakeInfo_Value(take, "D_VOL", 1) end
  if env_chunk and env_active then
    reaper.SetEnvelopeStateChunk(env, (env_chunk:gsub("\nACT 1", "\nACT 0", 1)), false)
  end

  local tmp_item = rpp_in_chain(src) and proxy_item(item) or nil
  local acc   = reaper.CreateTakeAudioAccessor(tmp_item and reaper.GetActiveTake(tmp_item) or take)
  local t0    = reaper.GetAudioAccessorStartTime(acc)
  local t1    = reaper.GetAudioAccessorEndTime(acc)
  local win   = math.max(5, window_ms) / 1000
  local hopN  = math.max(1, math.floor(FINE_HOP * sr + 0.5)) -- 5 ms resolution, windows are built from hops
  local hop   = hopN / sr
  local total = math.max(0, math.floor((t1 - t0) * sr))
  local CH    = 16384
  local buf   = reaper.new_array(CH * rnch)

  local ks, kh = k_coefs(sr)
  local sb0, sb1, sb2, sa1, sa2 = ks.b0, ks.b1, ks.b2, ks.a1, ks.a2
  local ha1, ha2 = kh.a1, kh.a2
  local x1, x2, y1, y2, z1, z2, ring = {}, {}, {}, {}, {}, {}, {}
  for c = 1, nch do
    x1[c], x2[c], y1[c], y2[c], z1[c], z2[c] = 0, 0, 0, 0, 0, 0
    local r = {}
    for i = 0, 11 do r[i] = 0 end
    ring[c] = r
  end
  local rpos = 0
  local C1, C2, C3, C4 = TP_COEF[1], TP_COEF[2], TP_COEF[3], TP_COEF[4]
  local kmul = (nch == 1 and mono_dual) and 2 or 1

  -- QC state: HF energy (two cascaded biquads per channel), flat runs per channel
  local hf_ok = want_hf and sr > 2.2 * HF_FREQ
  local hc = hp_coefs(sr, HF_FREQ)
  local hb0, hb1, hb2, hfa1, hfa2 = hc.b0, hc.b1, hc.b2, hc.a1, hc.a2
  local u1, u2, v1, v2, w1, w2 = {}, {}, {}, {}, {}, {}
  local cprev, crun, clips = {}, {}, {}
  for c = 1, nch do
    u1[c], u2[c], v1[c], v2[c], w1[c], w2[c] = 0, 0, 0, 0, 0, 0
    cprev[c], crun[c] = 0, 0
  end
  local hhf, cur_hf = {}, 0

  local hpk, htp, hpow, hk, hcnt = {}, {}, {}, {}, {}
  -- decimated mono (breaths): ~8 kHz, mean of dsD samples
  local dsD = math.max(1, math.floor(sr / 8000 + 0.5))
  local ds = (not qc_only) and {} or nil
  local dacc, dcnt = 0, 0
  local h, in_hop, cur_pk, cur_tp, cur_pow, cur_k = 1, 0, 0, 0, 0, 0
  local run_max = 0
  local pos = 0
  local inv_nch = 1 / nch
  while pos < total do
    local n = math.min(CH, total - pos)
    buf.clear()
    reaper.GetAudioAccessorSamples(acc, sr, rnch, t0 + pos / sr, n, buf)
    local b = buf.table(1, n * rnch)
    if mono then -- take channel mode: mono downmix or one channel of a multichannel source
      local m, j = {}, 0
      if mono == "mix" then
        local inv = 1 / rnch
        for f = 1, n do
          local v = 0
          for c = 1, rnch do v = v + b[j + c] end
          m[f] = v * inv; j = j + rnch
        end
      else
        for f = 1, n do m[f] = b[j + mono]; j = j + rnch end
      end
      b = m
    end
    local idx = 1
    for _ = 1, n do
      local fpk, fpow, fk, fhf, fsum = 0, 0, 0, 0, 0
      rpos = (rpos + 1) % 12
      for c = 1, nch do
        local s = b[idx]; idx = idx + 1
        -- flat tops (clipping): identical consecutive samples, away from silence
        local d = s - cprev[c]
        if (s > CLIP_MIN or s < -CLIP_MIN) and d < CLIP_EPS and d > -CLIP_EPS then
          local rl = crun[c] + 1
          crun[c] = rl
          if rl == CLIP_RUN - 1 then clips[#clips + 1] = s < 0 and -s or s end
        else
          crun[c] = 0
        end
        cprev[c] = s
        -- energy above HF_FREQ (muffled)
        if hf_ok then
          local p = hb0 * s + hb1 * u1[c] + hb2 * u2[c] - hfa1 * v1[c] - hfa2 * v2[c]
          local q = hb0 * p + hb1 * v1[c] + hb2 * v2[c] - hfa1 * w1[c] - hfa2 * w2[c]
          u2[c] = u1[c]; u1[c] = s
          v2[c] = v1[c]; v1[c] = p
          w2[c] = w1[c]; w1[c] = q
          fhf = fhf + q * q
        end
        -- K-weighting: shelf then high-pass (direct form I)
        if not qc_only then
          local y = sb0 * s + sb1 * x1[c] + sb2 * x2[c] - sa1 * y1[c] - sa2 * y2[c]
          local z = y - 2 * y1[c] + y2[c] - ha1 * z1[c] - ha2 * z2[c]
          x2[c] = x1[c]; x1[c] = s
          y2[c] = y1[c]; y1[c] = y
          z2[c] = z1[c]; z1[c] = z
          fk = fk + z * z
        end
        -- true peak (only around loud samples, the rest can't produce the max)
        if want_tp then
          local r = ring[c]
          r[rpos] = s
          local mid = r[(rpos - 6) % 12]
          if mid < 0 then mid = -mid end
          if mid > 1e-6 and mid >= run_max * 0.5 then
            for ph = 1, 4 do
              local cf = (ph == 1 and C1) or (ph == 2 and C2) or (ph == 3 and C3) or C4
              local v = 0
              for k = 0, 11 do v = v + cf[k + 1] * r[(rpos - k) % 12] end
              if v < 0 then v = -v end
              if v > cur_tp then cur_tp = v end
            end
          end
        end
        fsum = fsum + s
        if s < 0 then s = -s end
        if s > fpk then fpk = s end
        fpow = fpow + s * s
      end
      -- mono signal decimated to ~8 kHz, for the breath detection (pitch / aperiodicity)
      if ds then
        dacc = dacc + fsum * inv_nch; dcnt = dcnt + 1; fsum = 0
        if dcnt == dsD then ds[#ds + 1] = dacc / dsD; dacc, dcnt = 0, 0 end
      end
      if fpk > run_max then run_max = fpk end
      if fpk > cur_pk then cur_pk = fpk end
      cur_pow = cur_pow + fpow * inv_nch
      cur_k = cur_k + fk * kmul
      cur_hf = cur_hf + fhf * inv_nch
      in_hop = in_hop + 1
      if in_hop >= hopN then
        hpk[h], htp[h], hpow[h], hk[h], hcnt[h] = cur_pk, math.max(cur_tp, cur_pk), cur_pow, cur_k, in_hop
        hhf[h] = cur_hf
        h = h + 1; in_hop, cur_pk, cur_tp, cur_pow, cur_k, cur_hf = 0, 0, 0, 0, 0, 0
      end
    end
    pos = pos + n
  end
  if in_hop > 0 then
    hpk[h], htp[h], hpow[h], hk[h], hcnt[h] = cur_pk, math.max(cur_tp, cur_pk), cur_pow, cur_k, in_hop
    hhf[h] = cur_hf
  else
    h = h - 1
  end
  reaper.DestroyAudioAccessor(acc)
  if tmp_item then reaper.DeleteTrackMediaItem(reaper.GetMediaItem_Track(tmp_item), tmp_item) end

  if tvol ~= 1 then reaper.SetMediaItemTakeInfo_Value(take, "D_VOL", tvol) end
  if env_chunk and env_active then reaper.SetEnvelopeStateChunk(env, env_chunk, false) end
  reaper.PreventUIRefresh(-1)

  local H = h
  if H < 1 then return nil end
  local tdb = to_db(tvol)
  local tpow = tvol * tvol
  local A = {
    item = item, take = take, name = take_name(take), len = len, win = win, hop = hop, hopN = hopN, H = H,
    t = {}, pk = {}, tp = {}, pw = {}, kp = {}, cnt = {}, act = {},
    item_db = to_db(ivol), take_db = tdb,
    env = (env_chunk and env_active) and env or nil,
    hf = want_hf and {} or nil, hf_ok = hf_ok, sr = sr,
    ds = ds, dsr = sr / dsD,
  }
  -- flat runs at the file's own peak (a clipped file normalized afterwards still has them at its new peak)
  local nclip = 0
  for _, a in ipairs(clips) do if a >= run_max * CLIP_NEAR then nclip = nclip + 1 end end
  A.clips = nclip
  -- "pre" values = raw take audio + take volume (what the tool's gains act on)
  for i = 1, H do
    A.t[i]   = t0 + (i - 1) * hop
    A.pk[i]  = to_db(hpk[i]) + tdb
    A.tp[i]  = to_db(htp[i]) + tdb
    A.pw[i]  = hpow[i] * tpow
    A.kp[i]  = hk[i] * tpow
    A.cnt[i] = hcnt[i]
    if A.hf then A.hf[i] = (hhf[i] or 0) * tpow end
  end
  return A
end

---------------------------------------------------------------------------------------------------
-- Metrics from hops
---------------------------------------------------------------------------------------------------
local function prefix(A, key, g)
  local Ps, Pc = { [0] = 0 }, { [0] = 0 }
  local src = A[key]
  for i = 1, A.H do
    local v = src[i]
    if g then v = v * 10 ^ (g[i] / 10) end
    Ps[i] = Ps[i - 1] + v
    Pc[i] = Pc[i - 1] + A.cnt[i]
  end
  return Ps, Pc
end

-- centered windows of n hops (clamped to the item), dB values.
-- pad = nominal window length in samples: items shorter than the window are padded with silence (like REAPER)
local function win_series(Ps, Pc, H, n, offset, pad)
  local out = {}
  local a = math.floor((n - 1) / 2)
  for i = 1, H do
    local lo, hi = i - a, i - a + n - 1
    if lo < 1 then hi = hi + (1 - lo); lo = 1 end
    if hi > H then lo = lo - (hi - H); hi = H end
    if lo < 1 then lo = 1 end
    local s, c = Ps[hi] - Ps[lo - 1], Pc[hi] - Pc[lo - 1]
    if pad and c < pad then c = pad end
    out[i] = (s > 0 and c > 0) and (offset + 10 * log10(s / c)) or -200
  end
  return out
end

local function integrated(Ps, Pc, H, hop, hopN)
  local nb = math.max(1, round(0.4 / hop))
  local st = math.max(1, round(0.1 / hop))
  local blocks = {}
  if H < nb then
    -- shorter than one 400 ms block: single block padded with silence
    if Ps[H] > 0 then blocks[1] = Ps[H] / math.max(Pc[H], nb * hopN) end
  else
    for s = 1, H - nb + 1, st do
      local e = s + nb - 1
      local c = Pc[e] - Pc[s - 1]
      if c > 0 then
        local m = (Ps[e] - Ps[s - 1]) / c
        if m > 0 and -0.691 + 10 * log10(m) > -70 then blocks[#blocks + 1] = m end
      end
    end
  end
  if #blocks == 0 then return -200 end
  local sum = 0
  for _, m in ipairs(blocks) do sum = sum + m end
  local gate = -0.691 + 10 * log10(sum / #blocks) - 10
  local s2, n2 = 0, 0
  for _, m in ipairs(blocks) do
    if -0.691 + 10 * log10(m) > gate then s2 = s2 + m; n2 = n2 + 1 end
  end
  if n2 == 0 then return -200 end
  return -0.691 + 10 * log10(s2 / n2)
end

local function n_hops(A, seconds) return math.max(1, round(seconds / A.hop)) end
local function n_win(A) return math.max(2, n_hops(A, A.win)) end -- hops in one "Window"

-- per-hop series used to place dips
local function loud_series(A, ltype, g)
  if ltype == "rms" then
    local Ps, Pc = prefix(A, "pw", g)
    return win_series(Ps, Pc, A.H, n_win(A), 0)
  end
  local Ps, Pc = prefix(A, "kp", g)
  local n = (ltype == "lufs_s") and n_hops(A, 3.0) or n_hops(A, 0.4)
  return win_series(Ps, Pc, A.H, n, -0.691, n * A.hopN)
end

-- all metrics; g = per-hop gain (dB) for power, gp = per-hop gain for peaks
local function measure(A, g, gp)
  local M = { pk = -200, tp = -200 }
  for i = 1, A.H do
    local add = gp and gp[i] or 0
    if A.pk[i] + add > M.pk then M.pk = A.pk[i] + add end
    if A.tp[i] + add > M.tp then M.tp = A.tp[i] + add end
  end
  local Pp, Pcp = prefix(A, "pw", g)
  local rms = win_series(Pp, Pcp, A.H, n_win(A), 0)
  M.rms = -200
  for i = 1, A.H do if A.act[i] and rms[i] > M.rms then M.rms = rms[i] end end
  local Pk, Pck = prefix(A, "kp", g)
  local nm, ns = n_hops(A, 0.4), n_hops(A, 3.0)
  local mom = win_series(Pk, Pck, A.H, nm, -0.691, nm * A.hopN)
  local sht = win_series(Pk, Pck, A.H, ns, -0.691, ns * A.hopN)
  M.lufs_m, M.lufs_s = -200, -200
  for i = 1, A.H do
    if mom[i] > M.lufs_m then M.lufs_m = mom[i] end
    if sht[i] > M.lufs_s then M.lufs_s = sht[i] end
  end
  M.lufs_i = integrated(Pk, Pck, A.H, A.hop, A.hopN)
  M.sample, M["true"] = M.pk, M.tp
  return M
end

-- a hop is "active" when the RMS over the Window around it is above the gate
local function set_activity(A, gate)
  local Ps, Pc = prefix(A, "pw")
  local L = win_series(Ps, Pc, A.H, n_win(A), 0)
  for i = 1, A.H do A.act[i] = L[i] > gate end
end

-- QC: HF value = energy above HF_FREQ vs total energy (dB) over the active hops (needs set_activity).
-- -100 = nothing up there (band-limited source), nil = not measured.
local function hf_level(A)
  if not A.hf then return nil end
  if not A.hf_ok then return -100 end
  local e, t = 0, 0
  for i = 1, A.H do
    if A.act[i] then e = e + A.hf[i]; t = t + A.pw[i] end
  end
  if t <= 0 then return nil end
  return e > 0 and math.max(-100, 10 * log10(e / t)) or -100
end

-- current gains (item volume + take envelope) per hop, for QC
local function current_gains(A)
  local g = {}
  local mode = A.env and reaper.GetEnvelopeScalingMode(A.env) or 0
  for i = 1, A.H do
    local v = A.item_db
    if A.env then
      local _, ev = reaper.Envelope_Evaluate(A.env, A.t[i] + A.hop * 0.5, 0, 0)
      v = v + to_db(reaper.ScaleFromEnvelopeMode(mode, ev))
    end
    g[i] = v
  end
  return g
end

---------------------------------------------------------------------------------------------------
-- Leveling plan
---------------------------------------------------------------------------------------------------
local ENV_MAX_DB = 6.0 -- take volume envelope can't boost much more than this
local TP_MARGIN  = 0.1 -- safety margin under true peak limits (meters differ by a few hundredths of dB)

local function percentile(vals, p)
  local c = {}
  for i = 1, #vals do c[i] = vals[i] end
  table.sort(c)
  return c[clamp(math.ceil(#c * p / 100), 1, #c)]
end

-- gain (dB) at time t for a list of points (linear interpolation, approximation of the curve)
local function gain_at(pts, t)
  local n = #pts
  if n == 0 then return 0 end
  if t <= pts[1].t then return pts[1].db end
  for i = 1, n - 1 do
    local a, b = pts[i], pts[i + 1]
    if t <= b.t then
      if b.t - a.t < 1e-9 then return a.db end
      return a.db + (b.db - a.db) * (t - a.t) / (b.t - a.t)
    end
  end
  return pts[n].db
end

-- same as gain_at, for increasing t (keeps its position: linear time over a whole item)
local function gain_reader(pts)
  local n, k = #pts, 1
  return function(t)
    if n == 0 then return 0 end
    if t <= pts[1].t then return pts[1].db end
    while k < n and pts[k + 1].t < t do k = k + 1 end
    if k >= n then return pts[n].db end
    local a, b = pts[k], pts[k + 1]
    if b.t - a.t < 1e-9 then return b.db end
    return a.db + (b.db - a.db) * (t - a.t) / (b.t - a.t)
  end
end

local function hop_gains(A, item_db, pts)
  local g, gp = {}, {}
  if #pts == 0 then
    for i = 1, A.H do g[i], gp[i] = item_db, item_db end
    return g, gp
  end
  local rd = gain_reader(pts)
  local prev = rd(A.t[1])
  for i = 1, A.H do
    local t = A.t[i]
    local mid = rd(t + A.hop * 0.5)
    local e = rd(t + A.hop)
    g[i]  = item_db + mid
    gp[i] = item_db + math.max(prev, mid, e) -- peaks: loudest gain over the hop
    prev = e
  end
  return g, gp
end

-- Smooth peaks: short dips on the 5 ms blocks whose peak sticks out of the local RMS (Window) by more
-- than smooth_crest, like a fast gentle compressor. Applies the dips to A (so leveling works on the
-- smoothed signal) and returns them as envelope points (dB, relative).
local PEAK_SLOPE_MULT = 4   -- dips on peaks may go down this many times faster than Max slope
local SMOOTH_MIN_DB   = 0.5 -- peak smoothing dips shallower than this are not drawn
local MIN_POINT_GAP   = 0.010 -- s, envelope points closer than this are merged (when simplifying)...
local MIN_GAP_MAX_DB  = 1.0   -- ...when it costs at most this much extra reduction (dB)
local MIN_GAP_COST    = 0.01  -- ...and extra depth x duration stays under this (dB x s: 1 dB over 10 ms)

-- envelope slope limit, dB per second
local function slope_s(oth) return math.max(0.1, oth.max_slope or 2) * 100 end

-- Level-shape helpers (onsets, envelope QC, breaths). One table: the main chunk is at Lua's 200 locals limit.
local LEV = {}

-- fast level per hop (10 ms, dB) and the file's speech level (95th percentile of it), nil when silent
function LEV.fast(A)
  local F, vals = {}, {}
  for i = 1, A.H do
    local p = A.pw[i] + (A.pw[i - 1] or A.pw[i])
    local c = A.cnt[i] + (A.cnt[i - 1] or A.cnt[i])
    F[i] = (p > 0 and c > 0) and 10 * log10(p / c) or -200
    if F[i] > -150 then vals[#vals + 1] = F[i] end
  end
  return F, (#vals > 0) and percentile(vals, 95) or nil
end

-- Word / syllable onsets, for "Hold tails": the leveling gain only comes back up at the start of a new
-- word, never on the decay of the previous one (word endings, breaths and room tone keep the held gain).
-- Onset = fast level (10 ms) rising ONSET_RISE_DB (10 dB) above its lowest point since the last onset, and
-- loud enough to be speech: within onset_db (<0) of the file's speech level (95th percentile).
function LEV.onsets(A, onset_db)
  local ONSET_RISE_DB = 10 -- word-ending bumps rise 6-8 dB, real onsets 10-20+
  local H = A.H
  local F, speech = LEV.fast(A)
  local on = {}
  if not speech then for i = 1, H do on[i] = false end return on end
  local floor_db = speech + math.min(0, onset_db or -20)
  local trough = math.huge
  for i = 1, H do
    on[i] = false
    if F[i] < trough then trough = F[i] end
    if F[i] >= floor_db and F[i] >= trough + ONSET_RISE_DB then
      on[i] = true
      trough = F[i]
    end
  end
  return on
end

-- Breaths: quiet (more than below_db under the speech level), aperiodic (no pitch: YIN aperiodicity
-- > 0.45 on the ~8 kHz mono, pitch range 60-500 Hz) and lasting at least 100 ms (gaps up to 30 ms bridged).
-- Measured on this project's breath files vs dialogue: breaths 0.48-0.79, voiced speech 0.01-0.50.
-- Returns br[hop] = true inside a breath, and the list of regions { {s, e} } (seconds from item start).
function LEV.breaths(A, below_db)
  local br, regs = {}, {}
  for i = 1, A.H do br[i] = false end
  local ds = A.ds
  if not ds or #ds < 400 then return br, regs end
  local F, speech = LEV.fast(A)
  if not speech then return br, regs end
  local dsr = A.dsr
  local W  = math.floor(0.028 * dsr)
  local lo = math.max(2, math.floor(dsr / 500))
  local hi = math.floor(dsr / 60)
  local below = -math.abs(below_db or 12)
  local step = math.max(1, round(0.010 / A.hop))  -- one frame every 10 ms
  local lenN = math.max(1, round(0.040 / A.hop))  -- level over 40 ms
  local t1 = A.t[1]
  local flag, fi = {}, {}
  for i = 1, A.H - lenN + 1, step do
    local p, c = 0, 0
    for k = i, i + lenN - 1 do p = p + A.pw[k]; c = c + A.cnt[k] end
    local rel = (p > 0 and c > 0) and (10 * log10(p / c) - speech) or -200
    local b = false
    if rel < below and rel > -50 then
      local s = math.floor((A.t[i] - t1) * dsr) + 1
      if s + W + hi - 1 <= #ds then
        local run, best = 0, 1
        for tau = 1, hi do
          local sum = 0
          for k = s, s + W - 1 do local v = ds[k] - ds[k + tau]; sum = sum + v * v end
          run = run + sum
          if tau >= lo then
            local cm = run > 0 and (sum * tau / run) or 1
            if cm < best then best = cm end
          end
        end
        b = best > 0.45
      end
    end
    flag[#flag + 1] = b; fi[#fi + 1] = i
  end
  -- regions of flagged frames, gaps up to 3 frames bridged, at least 10 frames (100 ms)
  local k, n = 1, #flag
  while k <= n do
    if flag[k] then
      local s, e, j = k, k, k + 1
      while j <= n and j - e <= 4 do -- up to 3 unflagged frames between two flagged ones
        if flag[j] then e = j end
        j = j + 1
      end
      if e - s + 1 >= 10 then
        local hs, he = fi[s], math.min(A.H, fi[e] + lenN - 1)
        for h = hs, he do br[h] = true end
        regs[#regs + 1] = { s = A.t[hs] - t1, e = A.t[he] + A.hop - t1 }
      end
      k = e + 1
    else
      k = k + 1
    end
  end
  return br, regs
end

-- Envelope QC: what the gain does INSIDE the file (the loudness spec can't see it).
-- g = per-hop gain (dB, any offset: only differences count), measured on the original signal A.
--  lift  = how much more gain the quiet parts (> low_db under the speech level: breaths, air, word
--          endings) get than the speech itself (median gain of the hops within 10 dB of the speech level).
--          90th percentile over the quiet hops, so a few hops don't count. > 0 = quiet parts brought up.
--  range = spread of the gain over the speech (10th to 90th percentile): how much the envelope reshapes it.
function LEV.env_qc(A, g, low_db, br)
  local F, speech = LEV.fast(A)
  if not speech then return nil, nil end
  low_db = math.abs(low_db or 20)
  local main, low = {}, {}
  for i = 1, A.H do
    if F[i] >= speech - 10 then main[#main + 1] = g[i]
    elseif (br and br[i]) or (F[i] < speech - low_db and F[i] > -100) then low[#low + 1] = i end
  end
  if #main == 0 then return nil, nil end
  local mm = percentile(main, 50)
  local range = percentile(main, 90) - percentile(main, 10)
  local lift = 0
  if #low >= n_hops(A, 0.030) then
    local d = {}
    for k, i in ipairs(low) do d[k] = g[i] - mm end
    lift = percentile(d, 90)
  end
  return lift, range
end

-- Short dips on peaks. regions = { {s, e, d}, ... } (consecutive hops, d < 0 dB).
-- Attack: at least att_min, never faster than PEAK_SLOPE_MULT x Max slope.
-- Release: at least rel_min, never faster than Max slope. Dips less than one Window apart (between the end
-- of one's release and the start of the next one's attack) are merged into one: fewer points.
local function peak_dip_points(A, regions, att_min, rel_min, slope)
  if #regions == 0 then return {}, 0 end
  local function att(d) return math.max(att_min, MIN_POINT_GAP, -d / (PEAK_SLOPE_MULT * slope)) end -- >= MIN_POINT_GAP: no overlapping pair
  local function rel(d) return math.max(rel_min, -d / slope) end
  local m = regions
  repeat
    local out, changed = {}, false
    for _, rg in ipairs(m) do
      local last = out[#out]
      if last and rg.s - att(rg.d) <= last.e + rel(last.d) + A.win then
        last.e = math.max(last.e, rg.e); last.d = math.min(last.d, rg.d); changed = true
      else
        out[#out + 1] = { s = rg.s, e = rg.e, d = rg.d }
      end
    end
    m = out
  until not changed
  local pts = {}
  local function add(t, d)
    t = clamp(t, 0, A.len)
    if #pts > 0 and t <= pts[#pts].t + 1e-6 then pts[#pts].db = math.min(pts[#pts].db, d); return end
    pts[#pts + 1] = { t = t, db = d, shape = 0, tension = 0 }
  end
  for _, rg in ipairs(m) do
    local r = rel(rg.d)
    if rg.e - rg.s <= 2 * A.hop + 1e-6 then
      -- short dip: V shape (3 points instead of a 5 ms flat bottom drawn as 2 nearly overlapping points).
      -- The bottom is at the start of the peak, a bit deeper so the release line is still at the
      -- needed depth at its end: same safety, one point less.
      local D = rg.d * (rg.e - rg.s + r) / r
      add(rg.s - att(D), 0); add(rg.s, D); add(rg.e + r, 0)
    else
      add(rg.s - att(rg.d), 0); add(rg.s, rg.d); add(rg.e, rg.d); add(rg.e + r, 0)
    end
  end
  return pts, #m
end

local function smooth_peaks(A, prm, oth)
  local P = (prm.peak_type == "true") and A.tp or A.pk
  local Ps, Pc = prefix(A, "pw")
  local L = win_series(Ps, Pc, A.H, n_win(A), 0)
  local crest, amt, mx = prm.smooth_crest, clamp(prm.smooth_amount, 0, 100) / 100, math.abs(prm.smooth_max)
  local ramp = math.max(0.0005, prm.smooth_ramp / 1000)
  local regions, cur = {}, nil
  for i = 1, A.H do
    local r = 0
    if A.act[i] then
      local over = P[i] - L[i] - crest
      if over > 0 then r = -math.min(over * amt, mx) end
    end
    if r < -0.05 then
      local s, e = A.t[i], math.min(A.t[i] + A.hop, A.len)
      if cur and s <= cur.e + 1e-9 then
        cur.e = e; cur.d = math.min(cur.d, r)
      else
        cur = { s = s, e = e, d = r }
        regions[#regions + 1] = cur
      end
    else
      cur = nil
    end
  end
  -- dips under SMOOTH_MIN_DB aren't worth 4 points (this layer isn't a spec: dropping them is safe)
  local kept = {}
  for _, rg in ipairs(regions) do if rg.d <= -SMOOTH_MIN_DB then kept[#kept + 1] = rg end end
  regions = kept
  if #regions == 0 then return nil, 0 end
  local pts, n = peak_dip_points(A, regions, ramp, math.max(ramp, (oth.peak_release_ms or 30) / 1000), slope_s(oth))
  -- apply to the analysis data
  local g, gp = hop_gains(A, 0, pts)
  for i = 1, A.H do
    A.pk[i] = A.pk[i] + gp[i]
    A.tp[i] = A.tp[i] + gp[i]
    local m = 10 ^ (g[i] / 10)
    A.pw[i] = A.pw[i] * m
    A.kp[i] = A.kp[i] * m
  end
  return pts, n
end

-- Ramer-Douglas-Peucker (polyline within eps dB of the curve), then every kept segment that passes
-- above the curve is lowered by its excess: never less reduction than needed (no level over spec),
-- at most ~eps more.
local function simplify_points(pts, eps)
  local n = #pts
  if n <= 2 then return pts end
  local function line(a, b, t)
    local pa, pb = pts[a], pts[b]
    local dt = pb.t - pa.t
    return (dt > 1e-12) and (pa.db + (pb.db - pa.db) * (t - pa.t) / dt) or pa.db
  end
  local keep = { [1] = true, [n] = true }
  local stack = { { 1, n } }
  while #stack > 0 do
    local seg = table.remove(stack)
    local a, b = seg[1], seg[2]
    local worst, wi = eps, nil
    for k = a + 1, b - 1 do
      local d = math.abs(pts[k].db - line(a, b, pts[k].t))
      if d > worst then worst, wi = d, k end
    end
    if wi then
      keep[wi] = true
      stack[#stack + 1] = { a, wi }
      stack[#stack + 1] = { wi, b }
    end
  end
  local function sorted_keep()
    local t = {}
    for k = 1, n do if keep[k] then t[#t + 1] = k end end
    return t
  end
  -- segments more than 0.1 dB above the curve keep one more point where they are the furthest above
  local idx = sorted_keep()
  stack = {}
  for j = 1, #idx - 1 do stack[#stack + 1] = { idx[j], idx[j + 1] } end
  while #stack > 0 do
    local seg = table.remove(stack)
    local a, b = seg[1], seg[2]
    local worst, wi = 0.1, nil
    for k = a + 1, b - 1 do
      local d = line(a, b, pts[k].t) - pts[k].db
      if d > worst then worst, wi = d, k end
    end
    if wi then
      keep[wi] = true
      stack[#stack + 1] = { a, wi }
      stack[#stack + 1] = { wi, b }
    end
  end
  idx = sorted_keep()
  -- what's left above (<= 0.1 dB): lower the segment's two points
  local db = {}
  for j, k in ipairs(idx) do db[j] = pts[k].db end
  for j = 1, #idx - 1 do
    local a, b = idx[j], idx[j + 1]
    local over = 0
    for k = a + 1, b - 1 do
      local d = line(a, b, pts[k].t) - pts[k].db
      if d > over then over = d end
    end
    if over > 1e-6 then
      db[j] = math.min(db[j], pts[a].db - over)
      db[j + 1] = math.min(db[j + 1], pts[b].db - over)
    end
  end
  local out = {}
  for j, k in ipairs(idx) do out[j] = { t = pts[k].t, db = db[j], shape = pts[k].shape or 0, tension = pts[k].tension or 0 } end

  -- no two points closer than MIN_POINT_GAP: the shallower one of a too close pair is removed and the
  -- remaining one lowered just enough for the line to stay at or under the original curve (max 3 dB)
  local function poly_at(poly, t)
    if t <= poly[1].t then return poly[1].db end
    for q = 1, #poly - 1 do
      local a, b = poly[q], poly[q + 1]
      if t <= b.t then
        local dt = b.t - a.t
        return (dt > 1e-12) and (a.db + (b.db - a.db) * (t - a.t) / dt) or math.min(a.db, b.db)
      end
    end
    return poly[#poly].db
  end
  local changed = true
  while changed and #out > 2 do
    changed = false
    for j = 1, #out - 1 do
      if out[j + 1].t - out[j].t < MIN_POINT_GAP then
        -- try removing either point of the pair, keep the option that needs the least extra reduction
        local best_trial, best_cost = nil, MIN_GAP_COST + 1e-12
        for _, rem in ipairs({ j, j + 1 }) do
          if rem > 1 and rem < #out then
            local trial = {}
            for q = 1, #out do if q ~= rem then trial[#trial + 1] = { t = out[q].t, db = out[q].db, shape = out[q].shape, tension = out[q].tension } end end
            local kept = j -- the other point of the pair, in trial (removing rem shifts j + 1 down to j)
            local t0, t1 = out[rem - 1].t, out[rem + 1].t
            local delta, ok = 0, true
            for _, p in ipairs(pts) do
              if p.t > t0 and p.t < t1 then
                local over = poly_at(trial, p.t) - p.db
                if over > 1e-6 then
                  -- weight of the kept point at p.t (linear interpolation)
                  local kp = trial[kept]
                  local nb = (p.t < kp.t) and trial[kept - 1] or trial[kept + 1]
                  local w = 0
                  if nb and math.abs(kp.t - nb.t) > 1e-12 then w = 1 - math.abs(p.t - kp.t) / math.abs(kp.t - nb.t) end
                  if w < 0.2 then ok = false break end
                  delta = math.max(delta, over / w)
                end
              end
            end
            if ok and delta <= MIN_GAP_MAX_DB then
              trial[kept].db = trial[kept].db - delta
              -- cost = extra reduction x time (area between the current and the trial envelope, dB x s):
              -- removing a point between two dips bridges them, lowering the kept one lowers its segments
              local ta = trial[kept - 1] and trial[kept - 1].t or trial[kept].t
              local tb = trial[kept + 1] and trial[kept + 1].t or trial[kept].t
              local cost, steps = 0, 64
              local dt = (tb - ta) / steps
              if dt > 0 then
                for q = 0, steps - 1 do
                  local t = ta + (q + 0.5) * dt
                  cost = cost + math.max(0, poly_at(out, t) - poly_at(trial, t)) * dt
                end
              end
              if cost < best_cost then best_trial, best_cost = trial, cost end
            end
          end
        end
        if best_trial then
          out = best_trial
          changed = true
          break
        end
      end
    end
  end
  return out
end

-- sum of two envelopes (main moves + peak smoothing). Main point shapes are kept where the smoothing is flat.
local function combine_points(mp, tp, len)
  if not tp or #tp == 0 then return mp end
  local times, seen = {}, {}
  local function addt(t)
    t = clamp(t, 0, len)
    local k = math.floor(t * 1e6 + 0.5)
    if not seen[k] then seen[k] = true; times[#times + 1] = t end
  end
  addt(0); addt(len)
  for _, p in ipairs(mp) do addt(p.t) end
  for _, p in ipairs(tp) do addt(p.t) end
  table.sort(times)
  local main_at = {}
  for _, p in ipairs(mp) do main_at[math.floor(p.t * 1e6 + 0.5)] = p end
  local out = {}
  for k, t in ipairs(times) do
    local sm = gain_at(tp, t)
    local v = gain_at(mp, t) + sm
    local src = main_at[math.floor(t * 1e6 + 0.5)]
    local tn = times[k + 1]
    local flat = math.abs(sm) < 1e-6 and (not tn or math.abs(gain_at(tp, tn)) < 1e-6)
    if src and flat then
      out[#out + 1] = { t = t, db = v, shape = src.shape, tension = src.tension }
    else
      out[#out + 1] = { t = t, db = v, shape = 0, tension = 0 }
    end
  end
  return out
end

-- kind = "peak" | "loud"
local function plan_item(A, kind, mode, prm, oth)
  set_activity(A, oth.gate_db)
  local any = false
  for i = 1, A.H do if A.act[i] then any = true break end end
  if not any then return { skip = "silent (below gate)" } end

  local ptype = prm.peak_type
  local pser  = (ptype == "true") and A.tp or A.pk
  local ltype, ltarget, is_long = effective_loud(prm, A.len)
  local mtype, target
  if kind == "peak" then mtype, target = ptype, prm.peak else mtype, target = ltype, ltarget end
  if kind == "peak" and ptype == "true" then target = target - TP_MARGIN end

  local limit = oth.ceiling
  if kind == "peak" or oth.rms_keeps_peak then limit = math.min(limit, prm.peak) end
  if ptype == "true" then limit = limit - TP_MARGIN end

  local pre = measure(A, nil, nil) -- original values, for the report

  -- 1) gentle peak smoothing first (like a fast compressor before the chain); the rest works on the smoothed signal
  local smooth_pts, smooth_n = nil, 0
  -- A0 = the original signal (smooth_peaks changes A in place), used to measure the final envelope
  local A0 = A
  if prm.smooth and mode ~= MODE_ITEM then
    local pk, tp, pw, kp = {}, {}, {}, {}
    for i = 1, A.H do pk[i], tp[i], pw[i], kp[i] = A.pk[i], A.tp[i], A.pw[i], A.kp[i] end
    A0 = setmetatable({ pk = pk, tp = tp, pw = pw, kp = kp }, { __index = A })
    smooth_pts, smooth_n = smooth_peaks(A, prm, oth)
  end
  local cur = smooth_pts and measure(A, nil, nil) or pre
  local maxP = cur[ptype]
  local Mpre = cur[mtype]

  -- per-hop series used for the initial gain (the dips use a spike-free version, see the layers below)
  local sser, thr
  if kind == "peak" then
    sser, thr = pser, target
  elseif ltype == "lufs_i" then
    sser, thr = loud_series(A, "lufs_m"), target + oth.i_dip_above
  else
    sser, thr = loud_series(A, ltype), target
  end

  local cap = oth.max_boost
  if mode == MODE_ENV then cap = math.min(cap, ENV_MAX_DB) end

  local base
  if mode == MODE_ITEM or (kind == "loud" and ltype == "lufs_i") then
    base = target - Mpre
  else
    local act = {}
    for i = 1, A.H do if A.act[i] then act[#act + 1] = sser[i] end end
    base = target - percentile(act, clamp(oth.percentile, 1, 100))
  end
  if mode == MODE_ITEM then base = math.min(base, limit - maxP) end
  base = math.min(base, cap)

  local ten   = clamp(prm.tension, 0, 1)
  local ramp  = (oth.ramp_ms / 1000) * (1 - 0.8 * ten)
  local gap   = math.max(0, prm.cycles) * A.win
  local shape = ten > 0.001 and 5 or 0

  -- The envelope is built like a hand leveling, in two independent layers:
  --  1) peak layer: short dips (Ramp of the peak smoothing) only where a peak goes over the limit.
  --     Never merged with anything: a spike gets its own narrow dip, the phrase around it is untouched.
  --  2) level layer: loudness dips (Cycles / Window / Tension) or Ride, measured on the signal WITHOUT
  --     the spikes (a single plosive must not pull a whole phrase down).
  -- The two layers add up in the final envelope.
  local stype = (ltype == "lufs_i") and "lufs_m" or ltype
  local pramp = math.max(0.0005, prm.smooth_ramp / 1000)
  local prel  = math.max(pramp, (oth.peak_release_ms or 30) / 1000)
  local pcap  = math.max(0.5, math.abs(oth.peak_max_db or 6))
  local slope = slope_s(oth)                          -- dB / s, fastest move of the level layer (attack)
  local rmult = math.max(1, oth.release_mult or 1)    -- release = rmult x slower than the attack
  local rramp = ramp * rmult
  local simp_eps = clamp(oth.simplify_db or 0.5, 0, 3) -- envelope simplification tolerance (dB)
  -- Hold tails: word onsets, the only places the level layer's gain may come back up
  local onsets = (oth.hold_tails ~= false and mode ~= MODE_ITEM) and LEV.onsets(A, oth.onset_db) or nil
  -- Breaths: never get more gain than the speech around them (curve, Ride), never an onset
  local breaths, breath_regs = nil, {}
  if oth.breaths ~= false and mode ~= MODE_ITEM then breaths, breath_regs = LEV.breaths(A, oth.breath_db) end
  if breaths and onsets then for i = 1, A.H do if breaths[i] then onsets[i] = false end end end

  local function flat(v)
    local t = {}
    for i = 1, A.H do t[i] = v end
    return t
  end

  -- peak layer. base_db[i] = gain already applied at hop i (loudest over the hop)
  -- Depth capped at Peak dip max: what is left over the limit is taken off the overall gain (refine loop).
  local function peak_layer(base_db)
    local regions, cur = {}, nil
    for i = 1, A.H do
      local need = limit - (pser[i] + base_db[i])
      if need < 0 then
        local s, e = A.t[i], math.min(A.t[i] + A.hop, A.len)
        local d = math.max(math.floor(need * 10) / 10, -pcap) -- round down: safely under the limit
        if cur and s <= cur.e + 1e-9 then
          cur.e = e; cur.d = math.min(cur.d, d)
        else
          cur = { s = s, e = e, d = d }
          regions[#regions + 1] = cur
        end
      else
        cur = nil
      end
    end
    return peak_dip_points(A, regions, pramp, prel, slope)
  end

  -- level layer, loudness dips: regions where the (spike-free) loudness is over the threshold
  -- over-spec detection with hysteresis: enter above Tolerance, leave below (Tolerance - Hysteresis)
  local tol, hyst = oth.tolerance, math.max(0, oth.hysteresis or 0)
  local function over_spec(s, b)
    local need, on = {}, false
    for i = 1, A.H do
      local n = 0
      if A.act[i] then
        local x = thr - (s[i] + b)
        if on then on = x < -tol + hyst else on = x < -tol end
        if on then n = math.min(0, x) end
      else
        on = false
      end
      need[i] = n
    end
    return need
  end

  -- attack / release ramps of a block dip: Ramp (Tension), lengthened so no move is faster than Max slope
  local function att_len(d) return math.max(ramp, math.abs(d) / slope) end
  local function rel_len(d) return math.max(rramp, math.abs(d) * rmult / slope) end

  local function dip_points(b, env_base, gpow)
    local need = over_spec(loud_series(A, stype, gpow), b)
    local regions, cur = {}, nil
    for i = 1, A.H do
      if need[i] < 0 then
        local s0, e0 = A.t[i], math.min(A.t[i] + A.hop, A.len)
        if cur and s0 <= cur.e + 1e-9 then
          cur.e = math.max(cur.e, e0); cur.need = math.min(cur.need, need[i])
        else
          cur = { s = s0, e = e0, need = need[i] }
          regions[#regions + 1] = cur
        end
      else
        cur = nil
      end
    end
    -- Hold tails: each dip lasts until the next word onset, the release (at attack speed, masked by
    -- the attack) ends on the onset; no onset after it = held to the end of the item
    local function rlen(r) return r.hold and att_len(r.need) or rel_len(r.need) end
    if onsets then
      for _, r in ipairs(regions) do
        local j = 1
        while j <= A.H and A.t[j] < r.e - 1e-9 do j = j + 1 end
        while j <= A.H and not onsets[j] do j = j + 1 end
        r.hold = true
        local e = (j <= A.H) and (A.t[j] - att_len(r.need)) or A.len
        if e > r.e then r.e = e end
      end
    end
    -- Cycles: merge dips closer than Cycles x Window (or whose ramps would overlap)
    local merged = {}
    for _, r in ipairs(regions) do
      local last = merged[#merged]
      if last and (r.s - last.e <= gap or r.s - att_len(r.need) <= last.e + rlen(last)) then
        last.e = math.max(last.e, r.e); last.need = math.min(last.need, r.need)
      else
        merged[#merged + 1] = { s = r.s, e = r.e, need = r.need, hold = r.hold }
      end
    end
    regions = merged
    local pts = {}
    if mode == MODE_ENV or #regions > 0 then
      local len = A.len
      local function add(t, d, sh, tn)
        t = clamp(t, 0, len)
        if #pts > 0 and math.abs(pts[#pts].t - t) < 1e-6 then pts[#pts].db = math.min(pts[#pts].db, d); return end
        pts[#pts + 1] = { t = t, db = d, shape = sh or 0, tension = tn or 0 }
      end
      if #regions == 0 or regions[1].s - att_len(regions[1].need) > 0.0005 then add(0, env_base) end
      for _, r in ipairs(regions) do
        local v = env_base + r.need
        local ra, rr = att_len(r.need), rlen(r)
        if r.s - ra > 0.0005 then add(r.s - ra, env_base, shape, ten); add(r.s, v)
        else add(0, v) end
        if r.e + rr < len - 0.0005 then add(r.e, v, shape, -ten); add(r.e + rr, env_base)
        else add(len, v) end
      end
      if pts[#pts].t < len - 0.0005 then add(len, env_base) end
    end
    return pts, #regions
  end

  -- level layer, curve dips: a gain computer drawn as points.
  --  want  = reduction needed at each hop (hysteresis), short gaps (Cycles x Window) bridged
  --  slew  = never faster than the attack slope going down (look-ahead: down BEFORE the loud part)
  --          and the release slope coming back up, always at least as deep as needed
  --  then the dips under Min dip are dropped and the curve is simplified to a few points.
  local function curve_points(b, env_base, gpow)
    local need = over_spec(loud_series(A, stype, gpow), b)
    local H = A.H
    -- need[j] is for the window centred on hop j: every hop of that window gets at least that reduction,
    -- otherwise the less reduced hops around keep the window over spec
    local n = (stype == "rms") and n_win(A) or ((stype == "lufs_s") and n_hops(A, 3.0) or n_hops(A, 0.4))
    n = math.min(n, H)
    local a0 = math.floor((n - 1) / 2)
    local want = {}
    for i = 1, H do want[i] = 0 end
    for j = 1, H do
      local v = need[j]
      if v < 0 then
        local lo = j - a0
        local hi = lo + n - 1
        if lo < 1 then hi = hi + (1 - lo); lo = 1 end -- same clamping as win_series
        if hi > H then lo = lo - (hi - H); hi = H end
        if lo < 1 then lo = 1 end
        for k = lo, hi do if v < want[k] then want[k] = v end end
      end
    end
    -- Cycles: bridge gaps shorter than Cycles x Window between two dips (straight line between their edges)
    local gapN = math.max(0, round(math.max(0, prm.cycles) * A.win / A.hop))
    local last = nil
    for i = 1, H do
      if want[i] < 0 then
        if last and i - last > 1 and i - last - 1 <= gapN then
          local a, c = want[last], want[i]
          for k = last + 1, i - 1 do want[k] = a + (c - a) * (k - last) / (i - last) end
        end
        last = i
      end
    end
    -- slew limits (dB per hop). Tension: 0 = slow ramps, 1 = fastest allowed by Max slope
    local att = slope * (0.25 + 0.75 * ten) * A.hop
    local rel = att / rmult
    local g, prev = {}, 0
    for i = 1, H do prev = math.min(want[i], prev + rel); g[i] = prev end   -- release (forward)
    prev = 0
    for i = H, 1, -1 do prev = math.min(g[i], prev + att); g[i] = prev end  -- attack / look-ahead (backward)
    -- Hold tails: the gain may go down anywhere but only comes back up at a word onset (and during its
    -- attack): the release no longer lifts word endings / breaths / air. The rise is moved just before
    -- the onset, at Max slope (masked by the attack).
    if onsets then
      local follow = n_hops(A, 0.040) -- 40 ms after an onset: the gain follows the curve freely (attack)
      local free = 0
      local out = { g[1] }
      for i = 2, H do
        if onsets[i] then free = follow end
        if free > 0 then out[i] = g[i]; free = free - 1 else out[i] = math.min(g[i], out[i - 1]) end
      end
      local up = slope * A.hop
      for i = H - 1, 1, -1 do
        local v = math.min(g[i], out[i + 1] - up)
        if v > out[i] then out[i] = v end
      end
      g = out
    end
    -- Breaths: no more gain than the speech on either side (the lower of the two), the drop made
    -- before the breath at the attack slope, the rise back at Max slope just before the next word
    if #breath_regs > 0 then
      local ceil = {}
      for i = 1, H do ceil[i] = g[i] end
      local i = 1
      while i <= H do
        if breaths[i] then
          local s0 = i
          while i <= H and breaths[i] do i = i + 1 end
          local e0 = i - 1
          local v = math.min(g[s0 - 1] or 0, g[e0 + 1] or g[s0 - 1] or 0)
          for k = s0, e0 do if g[k] < v then v = g[k] end end
          for k = s0, e0 do g[k] = v end
        else
          i = i + 1
        end
      end
      prev = 0
      for k = H, 1, -1 do prev = math.min(g[k], prev + att); g[k] = prev end
      local up = slope * A.hop
      for k = H - 1, 1, -1 do
        local v = math.min(ceil[k], g[k + 1] - up)
        if v > g[k] and not breaths[k] then g[k] = v end
      end
    end
    -- number of dips (for the report)
    local runs = 0
    for k = 1, H do if g[k] < -0.01 and (k == 1 or g[k - 1] >= -0.01) then runs = runs + 1 end end
    if runs == 0 then return {}, 0 end
    local raw = { { t = 0, db = g[1] } }
    for k = 1, H do
      local t = A.t[k] + A.hop * 0.5
      if t > 0 and t < A.len then raw[#raw + 1] = { t = t, db = g[k] } end
    end
    raw[#raw + 1] = { t = A.len, db = g[H] }
    local simp = simplify_points(raw, math.max(0.1, simp_eps))
    local pts = {}
    for _, p in ipairs(simp) do pts[#pts + 1] = { t = p.t, db = env_base + p.db, shape = 0, tension = 0 } end
    return pts, runs
  end

  -- level layer, Ride: relative gain per hop bringing each syllable toward the file's median level
  local function ride_points(env_base, gpow)
    -- breaths count as silence: never boosted, they keep the gain of the word next to them
    -- only what is close to the file's speech level is ridden (Ride floor): air, room tone and quiet
    -- noises (the Gate is far too low to tell them from speech) count as silence too
    local Ps, Pc = prefix(A, "kp", gpow)
    local R = win_series(Ps, Pc, A.H, math.max(2, n_hops(A, math.max(A.win, 0.1))), -0.691)
    local rv = {}
    for i = 1, A.H do if A.act[i] then rv[#rv + 1] = R[i] end end
    local rfloor = (#rv > 0 and percentile(rv, 95) or 0) - math.abs(oth.ride_floor_db or 20)
    local ract = {}
    for i = 1, A.H do ract[i] = A.act[i] and R[i] >= rfloor and not (breaths and breaths[i]) end
    local act = {}
    for i = 1, A.H do if ract[i] then act[#act + 1] = R[i] end end
    if #act == 0 then return {}, 0 end
    local ref = percentile(act, 50)
    local rng, amt = math.max(0, prm.ride_range), clamp(prm.ride_amount, 0, 100) / 100
    local mcut, mboost = math.abs(prm.ride_cut), math.min(math.abs(prm.ride_boost), ENV_MAX_DB)
    mboost = math.min(mboost, ENV_MAX_DB - env_base)
    -- noises without pitch at any level (exhales, huffs, loud breaths): may be cut, never boosted
    local noisy = (oth.breaths ~= false) and LEV.breaths(A, 0.01) or nil
    local want = {}
    for i = 1, A.H do
      local d = 0
      if ract[i] then
        d = ref - R[i]
        if d > rng then d = d - rng elseif d < -rng then d = d + rng else d = 0 end
        d = clamp(d * amt, -mcut, mboost)
        if noisy and noisy[i] and d > 0 then d = 0 end
      end
      want[i] = d
    end
    -- Hold tails: between two onsets, the hops after the syllable's loudest point keep its gain (the decay
    -- is quieter than the median, it would otherwise get boosted)
    if onsets then
      local Fk = win_series(Ps, Pc, A.H, 2, -0.691)
      local s = 1
      for i = 2, A.H + 1 do
        if i > A.H or onsets[i] then
          local m = s
          for k = s, i - 1 do if ract[k] and Fk[k] > Fk[m] then m = k end end
          for k = m + 1, i - 1 do if ract[k] then want[k] = want[m] end end
          s = i
        end
      end
    end
    -- silences / breaths / air (everything that isn't ridden): the LOWEST gain of the words on either side
    -- (each word = its lowest gain, not the gain of its attack or tail hop). So they never get more gain
    -- than the speech around them, and there's no move back to 0 dB between two words.
    local words = {}
    do
      local i = 1
      while i <= A.H do
        if ract[i] then
          local s, m = i, want[i]
          while i <= A.H and ract[i] do if want[i] < m then m = want[i] end; i = i + 1 end
          words[#words + 1] = { s = s, e = i - 1, m = m }
        else
          i = i + 1
        end
      end
    end
    if #words > 0 then
      -- ...and never more than the gain of the main speech (median gain of what is within 10 dB of the top)
      local top = percentile(act, 95)
      local mg = {}
      for k = 1, A.H do if ract[k] and R[k] >= top - 10 then mg[#mg + 1] = want[k] end end
      local main = #mg > 0 and percentile(mg, 50) or 0
      local w = 1
      local i = 1
      while i <= A.H do
        if ract[i] then
          i = i + 1
        else
          local s = i
          while i <= A.H and not ract[i] do i = i + 1 end
          while w <= #words and words[w].e < s do w = w + 1 end -- first word after the gap (or nil)
          local nxt, prv = words[w], words[w - 1]
          local v = math.min(prv and prv.m or math.huge, nxt and nxt.m or math.huge, main)
          for k = s, i - 1 do want[k] = v end
        end
      end
    end
    -- segments of similar gain
    local step = math.max(0.25, oth.tolerance)
    local segs, cur = {}, nil
    for i = 1, A.H do
      local w = want[i]
      if cur and math.abs(w - cur.sum / cur.n) <= step then
        cur.e, cur.n, cur.sum = i, cur.n + 1, cur.sum + w
      else
        cur = { s = i, e = i, n = 1, sum = w }
        segs[#segs + 1] = cur
      end
    end
    local function val(sg) return sg.sum / sg.n end
    -- Cycles: segments shorter than Cycles x Window are merged into their closest neighbour
    local min_hops = math.max(1, round(math.max(0, prm.cycles) * A.win / A.hop))
    while #segs > 1 do
      local best, bi = nil, nil
      for k, sg in ipairs(segs) do
        if sg.n < min_hops and (not best or sg.n < best.n) then best, bi = sg, k end
      end
      if not best then break end
      local left, right = segs[bi - 1], segs[bi + 1]
      local into
      if left and right then
        into = (math.abs(val(left) - val(best)) <= math.abs(val(right) - val(best))) and bi - 1 or bi + 1
      else
        into = left and bi - 1 or bi + 1
      end
      local t = segs[into]
      t.s, t.e = math.min(t.s, best.s), math.max(t.e, best.e)
      t.n, t.sum = t.n + best.n, t.sum + best.sum
      table.remove(segs, bi)
    end
    local fin = {}
    for _, sg in ipairs(segs) do
      local v = math.floor(val(sg) * 10 + 0.5) / 10
      if math.abs(v) < oth.tolerance * 0.5 then v = 0 end
      local last = fin[#fin]
      if last and math.abs(last.v - v) < 0.05 then last.e = sg.e else fin[#fin + 1] = { s = sg.s, e = sg.e, v = v } end
    end
    local moving = 0
    for _, sg in ipairs(fin) do if sg.v ~= 0 then moving = moving + 1 end end
    local pts = {}
    if mode == MODE_ENV or moving > 0 then
      local len = A.len
      local function add(t, d, sh, tn)
        t = clamp(t, 0, len)
        if #pts > 0 and math.abs(pts[#pts].t - t) < 1e-6 then pts[#pts].db = math.min(pts[#pts].db, d); return end
        pts[#pts + 1] = { t = t, db = d, shape = sh or 0, tension = tn or 0 }
      end
      add(0, env_base + fin[1].v)
      for k = 2, #fin do
        local a, c = fin[k - 1], fin[k]
        local tb = A.t[c.s]
        local down = c.v < a.v
        -- ramp: Ramp (Tension) for the attack, Release x longer coming back up, never faster than Max slope
        local dv = math.abs(c.v - a.v)
        local r = down and math.max(ramp, dv / slope) or math.max(rramp, dv * rmult / slope)
        -- silence just before the new segment: the whole change happens in it, whatever its direction
        local sil = 0
        local j = c.s - 1
        while j >= a.s and not ract[j] do sil = sil + A.hop; j = j - 1 end
        local last_t = pts[#pts].t
        if down or sil > 0 then -- be at the new gain when the new part starts
          r = math.min(r, math.max(sil, (tb - A.t[a.s]) * 0.5), tb - last_t - 0.001)
          r = math.max(r, 0.001)
          add(tb - r, env_base + a.v, shape, ten); add(tb, env_base + c.v)
        else                    -- going up inside the speech: start rising when the louder part ends
          r = math.min(r, (math.min(A.t[c.e] + A.hop, len) - tb) * 0.5)
          r = math.max(r, 0.001)
          add(math.max(tb, last_t + 0.001), env_base + a.v, shape, -ten); add(math.max(tb, last_t + 0.001) + r, env_base + c.v)
        end
      end
      if pts[#pts].t < len - 0.0005 then add(len, env_base + fin[#fin].v) end
    end
    return pts, moving
  end

  local ride = prm.ride and mode ~= MODE_ITEM

  local function build(b)
    local item_db, env_base
    if mode == MODE_ENV then item_db, env_base = 0, b else item_db, env_base = b, 0 end
    if mode == MODE_ITEM then
      local g, gp = hop_gains(A, item_db, {})
      return { item_db = item_db, points = {}, dips = 0, peak_n = 0, post = measure(A, g, gp) }
    end
    -- 1) spikes on the flat gain, so the level layer is measured without them
    local P0 = peak_layer(flat(b))
    local gpow0 = hop_gains(A, 0, P0)
    -- 2) level layer
    local L, moving
    if kind == "peak" then
      L, moving = {}, 0
    elseif ride then
      L, moving = ride_points(env_base, gpow0)
    elseif oth.curve_env then
      L, moving = curve_points(b, env_base, gpow0)
    else
      L, moving = dip_points(b, env_base, gpow0)
    end
    if mode == MODE_ENV and #L == 0 then
      L = { { t = 0, db = env_base, shape = 0, tension = 0 }, { t = A.len, db = env_base, shape = 0, tension = 0 } }
    end
    -- 3) spikes again, on top of the level layer
    local _, gL = hop_gains(A, item_db, L)
    local P, pn = peak_layer(gL)
    local pts = (#P > 0) and combine_points(L, P, A.len) or L
    -- 4) peak smoothing dips added here, so the whole envelope is simplified and measured at once
    if smooth_pts then pts = combine_points(pts, smooth_pts, A.len) end
    -- whole envelope simplified (only ever more reduction, never less: peaks stay under the limit,
    -- the refine loop below puts the level back on target)
    if simp_eps > 0 and #pts > 2 then pts = simplify_points(pts, simp_eps) end
    -- measured on the original (unsmoothed) signal: the envelope now carries the smoothing too
    local g, gp = hop_gains(A0, item_db, pts)
    return { item_db = item_db, points = pts, dips = moving, peak_n = pn, post = measure(A0, g, gp) }
  end

  local plan = build(base)
  if mode ~= MODE_ITEM then
    -- refine the overall gain so the measured metric lands on target.
    -- The envelope can jump when the gain changes (dips appearing / merging, Ride segments): once the
    -- target is bracketed, bisect; the plan kept is the closest to target among those under the peak limit.
    local function safe(pl) return pl.post[ptype] - limit <= 0.02 end
    local function err(pl) return math.abs(target - pl.post[mtype]) end
    local best = safe(plan) and plan or nil
    local below, above -- gains whose result is under / over the target
    for _ = 1, 14 do
      local d = target - plan.post[mtype]
      -- peaks the capped peak dips (Peak dip max) couldn't bring under the limit: the overall gain
      -- gets a ceiling (kept for the next iterations, so loudness can't push it back up)
      local over = plan.post[ptype] - limit
      if over > 0.02 then
        cap = math.min(cap, base - over - 0.05)
      elseif d > 0 then
        below = math.max(below or -math.huge, base)
      else
        above = math.min(above or math.huge, base)
      end
      if math.abs(d) < 0.05 and over <= 0.02 then break end
      local nb = base + d
      if below and above then
        if above - below < 0.02 then break end
        nb = (below + above) * 0.5
      end
      nb = math.min(nb, cap)
      if math.abs(nb - base) < 0.01 then break end
      local np = build(nb)
      -- raising the gain only helps if the metric follows; when the peak limit eats the extra gain
      -- (too much crest factor for the spec), keep the previous plan instead of pumping the quiet parts
      -- (1/3: the peak dips release slowly, they keep a bit more of each raise than before)
      if nb > base and not (below and above) and (np.post[mtype] - plan.post[mtype]) < (nb - base) / 3 then break end
      base, plan = nb, np
      if safe(plan) and (not best or err(plan) < err(best)) then best = plan end
    end
    if best then plan = best end
  end
  -- add the peak smoothing dips to the envelope
  plan.smooth_n = smooth_n + (plan.peak_n or 0)
  -- Both mode: a gain the envelope applies to the whole file belongs to the item volume.
  -- Shift so the envelope's highest point is 0 dB (envelope = relative moves only), drop it if flat.
  -- Same sound, but no more "+12 dB item / -16 dB envelope".
  if mode == MODE_BOTH and #plan.points > 0 then
    local top = -math.huge
    for _, pt in ipairs(plan.points) do if pt.db > top then top = pt.db end end
    if math.abs(top) > 0.005 then
      plan.item_db = plan.item_db + top
      for _, pt in ipairs(plan.points) do pt.db = pt.db - top end
    end
    local flat = true
    for _, pt in ipairs(plan.points) do if math.abs(pt.db) > 0.01 then flat = false break end end
    if flat then plan.points, plan.dips = {}, 0 end
  end
  -- 'target not reached' only matters when the result is out of the accepted range (QUIET)
  local is_peak = mtype == "sample" or mtype == "true"
  plan.clamped = (target - plan.post[mtype]) > (is_peak and 0.5 or math.max(0.5, -(prm.lo or -0.5) + 0.05))
  plan.padded = is_padded(ltype, A.len)
  -- envelope QC, on the original signal with the final gains
  if mode ~= MODE_ITEM then
    local gq = hop_gains(A0, plan.item_db, plan.points)
    plan.qlift, plan.qrange = LEV.env_qc(A0, gq, oth.qc_low_db, breaths)
  end
  plan.breath_regs = breath_regs
  plan.target, plan.limit, plan.mtype = target, limit, mtype
  plan.preP, plan.preL = pre[ptype], pre[ltype]
  plan.postP, plan.postL = plan.post[ptype], plan.post[ltype]
  plan.ltype, plan.is_long = ltype, is_long
  return plan
end

---------------------------------------------------------------------------------------------------
-- Apply (single undo block)
---------------------------------------------------------------------------------------------------
local function ensure_volume_envelopes(items)
  local need = {}
  for _, it in ipairs(items) do
    local take = reaper.GetActiveTake(it)
    if take and not reaper.GetTakeEnvelopeByName(take, "Volume") then need[#need + 1] = it end
  end
  if #need == 0 then return end
  local prev = {}
  for i = 0, reaper.CountSelectedMediaItems(0) - 1 do prev[#prev + 1] = reaper.GetSelectedMediaItem(0, i) end
  reaper.Main_OnCommand(40289, 0) -- unselect all items
  for _, it in ipairs(need) do reaper.SetMediaItemSelected(it, true) end
  reaper.Main_OnCommand(40693, 0) -- Take: Toggle take volume envelope
  reaper.Main_OnCommand(40289, 0)
  for _, it in ipairs(prev) do
    if reaper.ValidatePtr2(0, it, "MediaItem*") then reaper.SetMediaItemSelected(it, true) end
  end
end

-- an existing envelope may be bypassed / hidden: the points would then be written but not played
local function activate_envelope(env)
  local ok, ch = reaper.GetEnvelopeStateChunk(env, "", false)
  if not ok then return end
  local nch = ch:gsub("\nACT 0", "\nACT 1", 1):gsub("\nVIS 0", "\nVIS 1", 1)
  if nch ~= ch then reaper.SetEnvelopeStateChunk(env, nch, false) end
end

local function apply_plans(plans, kind, mode, set_name, proj)
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)

  local need_env = {}
  for _, p in ipairs(plans) do if #p.points > 0 then need_env[#need_env + 1] = p.A.item end end
  ensure_volume_envelopes(need_env)

  for _, p in ipairs(plans) do
    local item, take = p.A.item, p.A.take
    if reaper.ValidatePtr2(0, item, "MediaItem*") then
      reaper.SetMediaItemInfo_Value(item, "D_VOL", to_amp(p.item_db))
      local env = reaper.GetTakeEnvelopeByName(take, "Volume")
      if env then
        reaper.DeleteEnvelopePointRange(env, -1, p.A.len + 1)
        if #p.points > 0 then
          local sm = reaper.GetEnvelopeScalingMode(env)
          for _, pt in ipairs(p.points) do
            reaper.InsertEnvelopePoint(env, pt.t, reaper.ScaleToEnvelopeMode(sm, to_amp(pt.db)), pt.shape, pt.tension, false, true)
          end
          reaper.Envelope_SortPoints(env)
          activate_envelope(env)
        end
      end
      reaper.GetSetMediaItemInfo_String(item, "P_EXT:" .. EXT,
        string.format("%s|%s|%s|%s", set_name, p.cat or proj, kind, MODES[mode]), true)
      ITAG.set(item, false) -- new leveling: the envelope QC has to be checked again
      reaper.UpdateItemInProject(item)
    end
  end

  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock(string.format("%s: level %s (%s / %s, %d items)", SCRIPT_NAME,
    kind == "peak" and "peaks" or "loudness", set_name, proj, #plans), -1)
end

-- removes the take volume envelope of the active take from the item chunk (there is no API to delete
-- an envelope; emptying it would leave a 1-point envelope behind)
local function remove_take_volume_envelope(item)
  local ok, ch = reaper.GetItemStateChunk(item, "", false)
  if not ok then return false end
  local active = math.floor(reaper.GetMediaItemInfo_Value(item, "I_CURTAKE"))
  local out, depth, take_i, skip, removed = {}, 0, 0, 0, false
  for line in ch:gmatch("[^\r\n]+") do
    local l = line:match("^%s*(.-)%s*$")
    if skip > 0 then
      if l:sub(1, 1) == "<" then skip = skip + 1 elseif l == ">" then skip = skip - 1 end
    else
      if depth == 1 and (l == "TAKE" or l:match("^TAKE%s")) then take_i = take_i + 1 end
      if depth == 1 and take_i == active and (l == "<VOLENV" or l:match("^<VOLENV%s")) then
        skip, removed = 1, true
      else
        out[#out + 1] = line
        if l:sub(1, 1) == "<" then depth = depth + 1 elseif l == ">" then depth = depth - 1 end
      end
    end
  end
  if removed then reaper.SetItemStateChunk(item, table.concat(out, "\n"), false) end
  return removed
end

-- Reset: item volume back to 0 dB, take volume envelope removed, "leveled" mark cleared
local function reset_selected_items()
  local items = get_selected_audio_items()
  if #items == 0 then S.status = "No audio item selected."; return end
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local envs = 0
  for _, it in ipairs(items) do
    reaper.SetMediaItemInfo_Value(it, "D_VOL", 1)
    reaper.GetSetMediaItemInfo_String(it, "P_EXT:" .. EXT, "", true)
    ITAG.set(it, false)
    reaper.GetSetMediaItemInfo_String(it, ITAG.fkey, "", true)
    if remove_take_volume_envelope(it) then envs = envs + 1 end
    reaper.UpdateItemInProject(it)
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock(SCRIPT_NAME .. ": reset items", -1)
  S.status = string.format("Reset %d items: item volume 0 dB, %d volume envelopes removed.", #items, envs)
end

---------------------------------------------------------------------------------------------------
-- QC status
---------------------------------------------------------------------------------------------------
local function row_status(r, prm)
  prm = r.prm or prm -- Auto Analyze: each row has its own category settings
  if r.skip then return "SKIP", 0x999999FF end
  if r.loud == nil or r.loud <= -150 then return "SILENT", 0x999999FF end
  local _, target = effective_loud(prm, r.len or 0)
  r.target = target
  if r.peak > prm.peak + 0.05 then return "PEAK OVER", 0xFF6060FF end
  local d = r.loud - target
  if d > prm.hi + 0.05 then return "LOUD", 0xFFA040FF end
  if d < prm.lo - 0.05 then return "QUIET", 0x60A0FFFF end
  return "OK", 0x60D060FF
end

-- QC issues of the rows of one run: MUFFLED (HF value vs the median of the category, or absolute floor)
-- and CLIPPED (flat tops). Sets r.issues (text or nil), r.hf_med.
local ISSUE_COLOR = 0xE0C040FF
local MUFFLE_MIN_N = 4 -- files of a category needed for its median

local function median(l)
  table.sort(l)
  local n = #l
  if n % 2 == 1 then return l[(n + 1) // 2] end
  return (l[n // 2] + l[n // 2 + 1]) / 2
end

local function flag_issues(rows, oth, ignore_ok)
  local by = {}
  for _, r in ipairs(rows) do
    if not r.skip and r.hf then
      local k = r.cat or ""
      by[k] = by[k] or {}
      by[k][#by[k] + 1] = r.hf
    end
  end
  local med = {}
  for k, l in pairs(by) do if #l >= MUFFLE_MIN_N then med[k] = median(l) end end
  for _, r in ipairs(rows) do
    r.issues, r.hf_med, r.approved = nil, nil, nil
    if not r.skip then
      local list = {}
      local m = med[r.cat or ""]
      r.hf_med = m
      if oth.qc_muffled and r.hf and (r.hf < oth.muffle_abs or (m and r.hf < m - oth.muffle_db)) then
        list[#list + 1] = "MUFFLED"
      end
      if oth.qc_clipping and (r.clips or 0) >= math.max(1, oth.clip_events) then list[#list + 1] = "CLIPPED" end
      if #list > 0 then r.issues = table.concat(list, " + ") end
      ITAG.env(r, oth, ignore_ok)
    end
  end
end

local function issues_detail(r)
  local t = {}
  if r.issues and r.issues:find("MUFFLED") then
    t[#t + 1] = r.hf <= -100 and "MUFFLED nothing above 5 kHz"
      or string.format("MUFFLED HF %.0f dB%s", r.hf, r.hf_med and string.format(" (category %.0f)", r.hf_med) or "")
  end
  if r.issues and r.issues:find("CLIPPED") then
    t[#t + 1] = string.format("CLIPPED %d flat tops", r.clips or 0)
  end
  if r.issues and r.issues:find("LIFTED") then
    t[#t + 1] = string.format("LIFTED quiet parts %+.1f dB vs speech", r.qlift or 0)
  end
  if r.issues and r.issues:find("RESHAPED") then
    t[#t + 1] = string.format("RESHAPED %.1f dB gain spread on speech", r.qrange or 0)
  end
  return table.concat(t, " + ")
end

---------------------------------------------------------------------------------------------------
-- Background jobs (analysis runs over several defer cycles so the UI stays responsive / cancellable)
---------------------------------------------------------------------------------------------------
-- Auto: category of an item from its name. The most specific matching category wins
-- (most search terms, then longest); tie = two different categories equally specific.
local function match_score(q)
  local n, len = 0, 0
  for term in q:gmatch("%S+") do
    if term:sub(1, 1) ~= "-" then n = n + 1 end
    len = len + #term
  end
  return n * 1000 + len
end

local function assign_category(set, name)
  local best, best_s, tie = nil, -1, false
  for _, pn in ipairs(set.projections) do
    local q = set.params[pn].match
    if q:match("%S") and name_matches(name, q) then
      local s = match_score(q)
      if s > best_s then best, best_s, tie = pn, s, false
      elseif s == best_s then tie = true end
    end
  end
  return best, tie
end

local function all_audio_items()
  local list = {}
  for i = 0, reaper.CountMediaItems(0) - 1 do
    local item = reaper.GetMediaItem(0, i)
    local take = reaper.GetActiveTake(item)
    if take and not reaper.TakeIsMIDI(take) then list[#list + 1] = item end
  end
  return list
end

-- latest verdict of each item in the results table: true = out of spec, false = in spec
-- (status LOUD / QUIET / PEAK OVER, same as the Status column), absent = no data
-- (latest run of each item across the Level / Analyze / Analyze Full reports)
local function result_verdicts()
  local map, seq = {}, {}
  for _, R in pairs(S.res_store or {}) do
    for _, r in ipairs(R.rows) do
      if r.item and not r.skip and (r.seq or 0) >= (seq[r.item] or -1) then
        local st
        if R.kind == "level" then
          if r.postL then
            local qp = r.cprm or r.prm or R.prm
            st = row_status({ peak = r.postP, loud = r.postL, len = r.len, prm = qp }, qp)
          end
        else
          st = row_status(r, r.prm or R.prm)
        end
        if st then map[r.item] = (st == "LOUD" or st == "QUIET" or st == "PEAK OVER"); seq[r.item] = r.seq or 0 end
      end
    end
  end
  return map
end

-- kind: "level" (sub = "peak" | "loud"), "analyze" (sub = "max" | "full" | "auto"),
--       "auto" (level loudness, category per item). Auto modes take the category of each item from its name.
local function start_job(kind, sub)
  if S.job then return end
  local auto = kind == "auto" or (kind == "analyze" and sub == "auto")
  local items = get_selected_audio_items()
  local scope = "selected"
  if #items == 0 then
    if not auto then S.status = "No audio item selected."; return end
    items, scope = all_audio_items(), "project"
    if #items == 0 then S.status = "No audio item in the project."; return end
  end
  local skipped = 0
  local oos_note
  -- items adjusted by hand after their leveling are kept, unless the user ticked 'Include hand-edited' for this run
  if (kind == "level" or kind == "auto") and S.relevel and not S.incl_edited then
    local keep, ne = {}, 0
    for _, it in ipairs(items) do if ITAG.edited(it) then ne = ne + 1 else keep[#keep + 1] = it end end
    if ne > 0 then
      items = keep
      oos_note = string.format(" %d hand-edited items kept as they are (tick 'Include hand-edited' or right-click > Allow re-level).", ne)
      if #items == 0 then S.status = "Nothing to level:" .. oos_note; return end
    end
  end
  S.incl_edited = false -- a decision for one run only
  if (kind == "level" or kind == "auto") and not S.relevel then
    local keep = {}
    for _, it in ipairs(items) do if is_leveled(it) then skipped = skipped + 1 else keep[#keep + 1] = it end end
    items = keep
    if #items == 0 then S.status = string.format("All %d items are already leveled (tick 'Re-level Items').", skipped); return end
  elseif (kind == "level" or kind == "auto") and S.relevel_oos then
    -- re-level only the leveled items that the results table shows out of spec; never leveled = leveled
    local verdict = result_verdicts()
    local keep, in_spec, no_data = {}, 0, 0
    for _, it in ipairs(items) do
      if not is_leveled(it) then keep[#keep + 1] = it
      else
        local v = verdict[it]
        if v == true then keep[#keep + 1] = it
        elseif v == false then in_spec = in_spec + 1
        else no_data = no_data + 1 end
      end
    end
    items = keep
    if in_spec + no_data > 0 then
      oos_note = (oos_note or "") .. string.format(" Out of spec only: %d in spec kept as they are%s.", in_spec,
        no_data > 0 and string.format(", %d leveled without analysis data skipped (run Analyze first)", no_data) or "")
    end
    if #items == 0 then
      S.status = "Nothing to re-level:" .. (oos_note or ""):gsub(" Out of spec only:", "")
      return
    end
  end
  local J = {
    kind = kind, sub = sub, items = items, i = 1, t_start = reaper.time_precise(),
    prm = deep_copy(cur_params()), oth = deep_copy(S.specs.other), mode = S.mode,
    set_name = S.set_name, proj = S.proj,
    rows = {}, plans = {}, skipped = skipped, silent = 0, scope = scope, oos_note = oos_note,
  }
  if auto then
    if kind == "auto" then J.sub = "loud" end
    J.cats, J.ties, J.unassigned = {}, 0, 0
    J.set = deep_copy(cur_set())
    local keep = {}
    for _, it in ipairs(items) do
      local name = take_name(reaper.GetActiveTake(it))
      local cat, tie = assign_category(J.set, name)
      if cat then
        keep[#keep + 1] = it
        J.cats[#keep] = { name = cat, tie = tie }
        if tie then J.ties = J.ties + 1 end
      else
        J.unassigned = J.unassigned + 1
        J.rows[#J.rows + 1] = { item = it, name = name, skip = "no category matches this name", nocat = true }
      end
    end
    J.items = keep
    if #keep == 0 then
      S.status = string.format("Auto: none of the %d items matches a category of '%s' (check the Name match terms).", #items, S.set_name)
      return
    end
  end
  if (kind == "level" or kind == "auto") and J.oth.plan_chain then
    J.chain, J.phase, J.dry_list, J.di = {}, "chain_render", J.items, 1
  end
  S.job = J
  S.status = ""
end

-- writes the leveling of a level / auto job to the project (once)
local function job_apply(J)
  if J.applied then return end
  J.applied = true
  if #J.plans == 0 then return end
  if J.kind == "auto" then apply_plans(J.plans, "loud", J.mode, J.set_name, "auto categories")
  else apply_plans(J.plans, J.sub, J.mode, J.set_name, J.proj) end
end

---------------------------------------------------------------------------------------------------
-- Measure through the whole chain: REAPER's own dry run render (action 43349, "Dry run render project,
-- using the most recent render settings") with the render settings temporarily set to "selected media
-- items via master": each item is rendered alone through take FX, track FX, folders and the master.
-- Items are rendered with their own channel count (mono files as mono, so no +3 LU of a stereo render).
-- The user's render settings are restored right after. Results come in project item order.
---------------------------------------------------------------------------------------------------
local DRY_ACTION = "43349"
local DRY_BATCH  = 40 -- ~2 s fixed cost per dry run + ~0.2 s per item: big batches
local DRY_KEYS   = { lufs_m = "LUFSMMAX", lufs_s = "LUFSSMAX", lufs_i = "LUFSI", rms = "RMSMMAX" }
local DRY_PASSES = 4 -- leveling: correct, correct / give back what the limiters ate, again, verify
local CHAIN_EAT_TOL = 0.3 -- dB of a raise lost in the chain before it counts as limiting (soft knees, meter noise)
local RENDER_KEYS = { "RENDER_SETTINGS", "RENDER_BOUNDSFLAG", "RENDER_NORMALIZE", "RENDER_TAILFLAG", "RENDER_CHANNELS" }

local function dry_run_stats(items)
  local index = {}
  for i = 0, reaper.CountMediaItems(0) - 1 do index[reaper.GetMediaItem(0, i)] = i end
  -- groups by channel count, each in project order
  local groups, order = {}, {}
  for _, it in ipairs(items) do
    if index[it] then
      local take = reaper.GetActiveTake(it)
      local nch = take and take_channels(take) or 2
      nch = clamp(nch or 2, 1, 64)
      if not groups[nch] then groups[nch] = {}; order[#order + 1] = nch end
      groups[nch][#groups[nch] + 1] = it
    end
  end
  local map = {}
  if #order == 0 then return map end

  local saved = {}
  for _, k in ipairs(RENDER_KEYS) do saved[k] = reaper.GetSetProjectInfo(0, k, 0, false) end
  local prev = {}
  for i = 0, reaper.CountSelectedMediaItems(0) - 1 do prev[#prev + 1] = reaper.GetSelectedMediaItem(0, i) end
  reaper.PreventUIRefresh(1)
  reaper.GetSetProjectInfo(0, "RENDER_SETTINGS", 64, true)  -- selected media items via master
  reaper.GetSetProjectInfo(0, "RENDER_BOUNDSFLAG", 4, true) -- bounds: selected media items
  reaper.GetSetProjectInfo(0, "RENDER_NORMALIZE", 0, true)  -- no render normalization / limiting
  reaper.GetSetProjectInfo(0, "RENDER_TAILFLAG", 0, true)   -- no tail
  local err
  for _, nch in ipairs(order) do
    local list = groups[nch]
    table.sort(list, function(a, b) return index[a] < index[b] end)
    reaper.GetSetProjectInfo(0, "RENDER_CHANNELS", nch, true)
    reaper.Main_OnCommand(40289, 0)
    for _, it in ipairs(list) do reaper.SetMediaItemSelected(it, true) end
    -- REAPER sometimes returns the files without any measurement (intermittent): one more try, then an
    -- error. Never use the item's own values as if they came from the master.
    local res, ok
    for _ = 1, 2 do
      local _, stats = reaper.GetSetProjectInfo_String(0, "RENDER_STATS", DRY_ACTION, false)
      local cur
      res = {}
      for k, v in (stats or ""):gmatch("(%u+):([^;]*)") do
        if k == "FILE" then cur = { FILE = v }; res[#res + 1] = cur
        elseif cur then cur[k] = tonumber(v) or v end
      end
      ok = #res == #list
      for _, r in ipairs(res) do
        if not (r.PEAK or r.TRUEPEAK) or not (r.LUFSI or r.LUFSMMAX or r.RMSMMAX) then ok = false; break end
      end
      if ok or #res ~= #list then break end -- a wrong file count is a cancel, not worth a retry
    end
    if not ok then
      err = #res ~= #list and string.format("dry run returned %d results for %d items (cancelled?)", #res, #list)
        or "REAPER's dry run returned no peak / loudness statistics (twice)"
      break
    end
    for i, it in ipairs(list) do map[it] = res[i] end
  end
  for _, k in ipairs(RENDER_KEYS) do reaper.GetSetProjectInfo(0, k, saved[k], true) end
  reaper.Main_OnCommand(40289, 0)
  for _, it in ipairs(prev) do
    if reaper.ValidatePtr2(0, it, "MediaItem*") then reaper.SetMediaItemSelected(it, true) end
  end
  reaper.PreventUIRefresh(-1)
  if err then return nil, err end
  return map
end

---------------------------------------------------------------------------------------------------
-- Plan through the chain: each item is rendered through the whole chain (take FX, track FX, folders,
-- master: "selected media items via master") to a temporary float WAV, and the leveling is planned on
-- that audio instead of the raw item. An EQ that removes a plosive, a fader, a de-esser... are then seen.
-- The item is rendered CHAIN_G0 dB down (item volume) with its envelope off, so the limiters / clippers
-- of the chain don't work during the render: the plan sees the chain as it treats a normal level and
-- the limiters stay a safety net (what they do at the final level is checked by 'Measure via master').
---------------------------------------------------------------------------------------------------
local CHAIN_G0      = -18
local CHAIN_FORMAT  = "ZXZhdyAAAQ==" -- WAV 32-bit float
local CHAIN_RENDER  = 42230          -- File: Render project, using the most recent render settings, auto-close render dialog
local CHAIN_KEYS_S  = { "RENDER_FILE", "RENDER_PATTERN", "RENDER_FORMAT" }
local CHAIN_KEYS_N  = { "RENDER_ADDTOPROJ", "RENDER_SRATE", "RENDER_DITHER" }

local function chain_dir()
  local d = reaper.GetResourcePath() .. "/DM_DialogueLeveler_tmp"
  reaper.RecursiveCreateDirectory(d, 0)
  return d
end

local function env_set_active(item, active)
  local take = reaper.GetActiveTake(item)
  local env = take and reaper.GetTakeEnvelopeByName(take, "Volume")
  if not env or reaper.CountEnvelopePoints(env) == 0 then return nil end
  local _, ch = reaper.GetEnvelopeStateChunk(env, "", false)
  local was = ch:match("\nACT 1") ~= nil or ch:match("\nACT%s") == nil
  if was ~= active then
    if active then ch = ch:gsub("\nACT 0", "\nACT 1", 1) else ch = ch:gsub("\nACT 1", "\nACT 0", 1) end
    reaper.SetEnvelopeStateChunk(env, ch, false)
  end
  return was
end

-- renders the items through the chain; returns { [item] = file } or nil, error
local function chain_render(items)
  local index = {}
  for i = 0, reaper.CountMediaItems(0) - 1 do index[reaper.GetMediaItem(0, i)] = i end
  local groups, order = {}, {}
  for _, it in ipairs(items) do
    if index[it] then
      local take = reaper.GetActiveTake(it)
      local nch = clamp((take and take_channels(take)) or 2, 1, 64)
      if not groups[nch] then groups[nch] = {}; order[#order + 1] = nch end
      groups[nch][#groups[nch] + 1] = it
    end
  end
  local map = {}
  if #order == 0 then return map end

  local saved, saved_s = {}, {}
  for _, k in ipairs(RENDER_KEYS) do saved[k] = reaper.GetSetProjectInfo(0, k, 0, false) end
  for _, k in ipairs(CHAIN_KEYS_N) do saved[k] = reaper.GetSetProjectInfo(0, k, 0, false) end
  for _, k in ipairs(CHAIN_KEYS_S) do local _, v = reaper.GetSetProjectInfo_String(0, k, "", false); saved_s[k] = v end
  local prev = {}
  for i = 0, reaper.CountSelectedMediaItems(0) - 1 do prev[#prev + 1] = reaper.GetSelectedMediaItem(0, i) end
  -- items at the analysis level, envelope off
  local state = {}
  for _, it in ipairs(items) do
    state[it] = { vol = reaper.GetMediaItemInfo_Value(it, "D_VOL"), env = env_set_active(it, false) }
    reaper.SetMediaItemInfo_Value(it, "D_VOL", 10 ^ (CHAIN_G0 / 20))
  end

  reaper.PreventUIRefresh(1)
  local dir = chain_dir()
  reaper.GetSetProjectInfo(0, "RENDER_SETTINGS", 64, true)  -- selected media items via master
  reaper.GetSetProjectInfo(0, "RENDER_BOUNDSFLAG", 4, true)
  reaper.GetSetProjectInfo(0, "RENDER_NORMALIZE", 0, true)
  reaper.GetSetProjectInfo(0, "RENDER_TAILFLAG", 0, true)
  reaper.GetSetProjectInfo(0, "RENDER_ADDTOPROJ", 0, true)
  reaper.GetSetProjectInfo(0, "RENDER_SRATE", 0, true)
  reaper.GetSetProjectInfo(0, "RENDER_DITHER", 0, true)
  reaper.GetSetProjectInfo_String(0, "RENDER_FILE", dir, true)
  reaper.GetSetProjectInfo_String(0, "RENDER_PATTERN", "dmdl_$tracknumber_$itemnumber", true)
  reaper.GetSetProjectInfo_String(0, "RENDER_FORMAT", CHAIN_FORMAT, true)
  local err
  for _, nch in ipairs(order) do
    local list = groups[nch]
    table.sort(list, function(a, b) return index[a] < index[b] end)
    reaper.GetSetProjectInfo(0, "RENDER_CHANNELS", nch, true)
    reaper.Main_OnCommand(40289, 0)
    for _, it in ipairs(list) do reaper.SetMediaItemSelected(it, true) end
    local _, tg = reaper.GetSetProjectInfo_String(0, "RENDER_TARGETS", "", false)
    local files, seen, dup = {}, {}, false
    for f in (tg or ""):gmatch("[^;]+") do
      files[#files + 1] = f
      if seen[f] then dup = true end
      seen[f] = true
    end
    if #files ~= #list or dup then err = "can't name the render files of the items"; break end
    for _, f in ipairs(files) do os.remove(f) end -- no overwrite prompt
    reaper.Main_OnCommand(CHAIN_RENDER, 0)
    for i, it in ipairs(list) do
      if reaper.file_exists(files[i]) then map[it] = files[i] end
    end
  end
  -- everything back
  for it, s in pairs(state) do
    reaper.SetMediaItemInfo_Value(it, "D_VOL", s.vol)
    if s.env then env_set_active(it, true) end
  end
  for _, k in ipairs(RENDER_KEYS) do reaper.GetSetProjectInfo(0, k, saved[k], true) end
  for _, k in ipairs(CHAIN_KEYS_N) do reaper.GetSetProjectInfo(0, k, saved[k], true) end
  for _, k in ipairs(CHAIN_KEYS_S) do reaper.GetSetProjectInfo_String(0, k, saved_s[k] or "", true) end
  reaper.Main_OnCommand(40289, 0)
  for _, it in ipairs(prev) do
    if reaper.ValidatePtr2(0, it, "MediaItem*") then reaper.SetMediaItemSelected(it, true) end
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  if err then
    for _, f in pairs(map) do os.remove(f) end
    return nil, err
  end
  return map
end

-- analysis of an item from its render through the chain: same result as analyze_item, at the item's level
local function analyze_rendered(item, file, window_ms, want_tp, mono_dual, want_hf)
  local src = reaper.PCM_Source_CreateFromFile(file)
  if not src then return nil end
  local track = reaper.GetMediaItem_Track(item)
  local tmp = reaper.AddMediaItemToTrack(track)
  local tk = reaper.AddTakeToMediaItem(tmp)
  reaper.SetMediaItemTake_Source(tk, src)
  reaper.SetMediaItemInfo_Value(tmp, "D_POSITION", reaper.GetMediaItemInfo_Value(item, "D_POSITION"))
  local slen = reaper.GetMediaSourceLength(src)
  reaper.SetMediaItemInfo_Value(tmp, "D_LENGTH", slen > 0 and slen or reaper.GetMediaItemInfo_Value(item, "D_LENGTH"))
  local A = analyze_item(tmp, window_ms, want_tp, mono_dual, want_hf)
  reaper.DeleteTrackMediaItem(track, tmp)
  if not A then return nil, "the render can't be read (" .. file .. ")" end
  local mx = -200
  for i = 1, A.H do if A.pk[i] > mx then mx = A.pk[i] end end
  if mx <= -150 then return nil, string.format("the render is silent (%.2f s, kept for checking: %s)", slen, file) end
  os.remove(file)
  -- back to the item's own level and identity
  local take = reaper.GetActiveTake(item)
  local g, gp = -CHAIN_G0, 10 ^ (-CHAIN_G0 / 10)
  for i = 1, A.H do
    A.pk[i], A.tp[i] = A.pk[i] + g, A.tp[i] + g
    A.pw[i], A.kp[i] = A.pw[i] * gp, A.kp[i] * gp
    if A.hf then A.hf[i] = A.hf[i] * gp end
  end
  A.item, A.take, A.name = item, take, take_name(take)
  A.len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
  A.item_db = to_db(reaper.GetMediaItemInfo_Value(item, "D_VOL"))
  A.take_db = to_db(reaper.GetMediaItemTakeInfo_Value(take, "D_VOL"))
  local env = reaper.GetTakeEnvelopeByName(take, "Volume")
  A.env = (env and reaper.CountEnvelopePoints(env) > 0) and env or nil
  A.chain = true
  return A
end

local function chain_render_step(J)
  local last = math.min(J.di + DRY_BATCH - 1, #J.dry_list)
  local batch = {}
  for k = J.di, last do batch[#batch + 1] = J.dry_list[k] end
  local map, err = chain_render(batch)
  if not map then J.chain_error = err
  else for it, f in pairs(map) do J.chain[it] = f end end
  J.di = last + 1
end

-- true peak after the chain: REAPER's when available, otherwise ours shifted by the change of the sample peak
local function dry_true_peak(st, our_tp, our_pk)
  if st.TRUEPEAK then return st.TRUEPEAK end
  if st.PEAK and our_tp and our_pk then return our_tp + (st.PEAK - our_pk) end
  return our_tp
end

-- Analyze: replace the measurements of a batch of rows by the through-FX ones
local function dry_analyze_step(J)
  local rows = J.dry_list
  local last = math.min(J.di + DRY_BATCH - 1, #rows)
  local batch = {}
  for k = J.di, last do batch[#batch + 1] = rows[k].item end
  local map, err = dry_run_stats(batch)
  if not map then J.dry_error = err; J.di = #rows + 1; return end
  for k = J.di, last do
    local r = rows[k]
    local st = map[r.item]
    if st and r.M then
      local M = r.M
      local tp = dry_true_peak(st, M.tp, M.pk)
      if st.PEAK then M.pk = st.PEAK end
      M.tp = tp
      M.lufs_m = st.LUFSMMAX or M.lufs_m
      M.lufs_s = st.LUFSSMAX or M.lufs_s
      M.lufs_i = st.LUFSI or M.lufs_i
      M.rms = st.RMSMMAX or M.rms
      M.sample, M["true"] = M.pk, M.tp
      r.peak, r.loud, r.dry = M[r.cprm.peak_type], M[r.ltype], true
    end
  end
  J.dry_done = (J.dry_done or 0) + (last - J.di + 1)
  J.di = last + 1
end

-- Level: measure the leveled items through FX and correct their item volume
local function dry_correct_step(J)
  local plans = J.dry_list
  local last = math.min(J.di + DRY_BATCH - 1, #plans)
  local batch = {}
  for k = J.di, last do batch[#batch + 1] = plans[k].A.item end
  local map, err = dry_run_stats(batch)
  if not map then J.dry_error = err; J.di = #plans + 1; J.pass = DRY_PASSES + 1; return end -- stop: no end-of-pass on items not measured
  for k = J.di, last do
    local p = plans[k]
    local st = map[p.A.item]
    p.err = 0
    if st then
      local tp = dry_true_peak(st, p.post.tp, p.post.pk)
      local peak_now = (p.ptype == "true") and tp or (st.PEAK or p.post.pk)
      local cur
      if p.mtype == "sample" or p.mtype == "true" then cur = peak_now
      else cur = DRY_KEYS[p.mtype] and st[DRY_KEYS[p.mtype]] end
      local r = p.row
      if r then
        r.postP = peak_now
        local lk = DRY_KEYS[r.ltype]
        if lk and st[lk] then r.postL = st[lk] end
        r.dry = true
      end
      if cur and J.pass < DRY_PASSES then
        -- The item may go over the peak limit at its own output (an EQ / fader after it can bring the peak
        -- back down) as long as the master stays under the limit. What the chain's limiters do is checked
        -- by measuring: when a raise doesn't come out of the chain (the peak at the master rises less than
        -- the gain added), the limiters ate it; what they ate beyond 'Chain limiting' is given back.
        local own_pk = p.post[p.ptype] + p.corr
        local mc = math.abs(J.oth.dry_max_corr)
        local drive = math.max(0, J.oth.chain_drive or 0)
        local note = ""
        if p.last and p.corr - p.last.corr > 0.05 then
          local dc = p.corr - p.last.corr
          local eaten = dc - (peak_now - p.last.peak)
          if eaten > drive + CHAIN_EAT_TOL then
            p.chain_cap = p.corr - (eaten - drive)
            note = string.format(" The chain's limiters ate %.1f of the last %+.1f dB.", eaten, dc)
          end
        end
        p.last = { corr = p.corr, peak = peak_now }
        local why = {
          { "loudness target", p.target - cur },
          { "peak limit at the master", p.limit - peak_now },
          { "absolute ceiling at the item's own output", J.oth.ceiling - own_pk },
          { "max boost", J.oth.max_boost - (p.item_db + p.corr) },
          { "max chain correction", mc - p.corr },
        }
        if p.chain_cap then
          why[#why + 1] = { string.format("chain's limiters (Chain limiting %.1f dB)", drive), p.chain_cap - p.corr }
        end
        local by = why[1]
        for _, w in ipairs(why) do if w[2] < by[2] then by = w end end
        local e = clamp(p.corr + by[2], -mc, mc) - p.corr
        if math.abs(e) > 0.05 then p.err = e end
        if r then
          r.trace = r.trace or {}
          r.trace[#r.trace + 1] = string.format(
            "Pass %d: planned peak %.1f (%s), at the master peak %.1f / loud %.1f.%s\n   Correction %+.1f dB, limited by the %s.",
            J.pass, own_pk, p.A.chain and "through the chain" or "item alone", peak_now, cur, note, e, by[1])
        end
      end
      if r and cur and J.pass >= DRY_PASSES then
        r.trace = r.trace or {}
        r.trace[#r.trace + 1] = string.format("Check: at the master peak %.1f / loud %.1f (item volume %+.1f dB).",
          peak_now, cur, p.item_db + p.corr)
      end
      if r and cur then
        local lo = (p.mtype == "sample" or p.mtype == "true") and -0.5 or math.min(-0.5, (r.cprm and r.cprm.lo or -0.5) - 0.05)
        r.clamped = (p.target - cur) > -lo and p.err == 0
      end
    end
  end
  J.di = last + 1
  if J.di > #plans then
    -- end of a pass: apply the corrections in one undo point, then re-measure the corrected items
    local next_list = {}
    for _, p in ipairs(plans) do if (p.err or 0) ~= 0 then next_list[#next_list + 1] = p end end
    if #next_list > 0 then
      reaper.Undo_BeginBlock()
      reaper.PreventUIRefresh(1)
      for _, p in ipairs(next_list) do
        p.corr = p.corr + p.err
        J.corrected[p] = true
        if reaper.ValidatePtr2(0, p.A.item, "MediaItem*") then
          reaper.SetMediaItemInfo_Value(p.A.item, "D_VOL", to_amp(p.item_db + p.corr))
          if p.row then p.row.gain = p.item_db + p.corr end
        end
      end
      reaper.PreventUIRefresh(-1)
      reaper.UpdateArrange()
      reaper.Undo_EndBlock(string.format("%s: through-FX correction (pass %d, %d items)", SCRIPT_NAME, J.pass, #next_list), -1)
    end
    J.pass = J.pass + 1
    if #next_list == 0 or J.pass > DRY_PASSES then J.pass = DRY_PASSES + 1
    else J.dry_list, J.di = next_list, 1 end
  end
end

-- QC markers: a project marker on each out-of-spec item, named with its status
local QC_PREFIX = "QC "

local function qc_marker_list()
  local list, i = {}, 0
  while true do
    local ok, isrgn, pos, _, name, idx = reaper.EnumProjectMarkers3(0, i)
    if ok == 0 then break end
    if not isrgn and name:sub(1, #QC_PREFIX) == QC_PREFIX then list[#list + 1] = { pos = pos, idx = idx } end
    i = i + 1
  end
  return list
end

local function clear_qc_markers(ranges) -- ranges = { {s, e}, ... } or nil for all
  local n = 0
  for _, m in ipairs(qc_marker_list()) do
    local hit = not ranges
    if ranges then
      for _, rg in ipairs(ranges) do
        if m.pos >= rg[1] - 0.001 and m.pos <= rg[2] + 0.001 then hit = true; break end
      end
    end
    if hit and reaper.DeleteProjectMarker(0, m.idx, false) then n = n + 1 end
  end
  return n
end

local function marker_color(rgba)
  local r, g, b = (rgba >> 24) & 0xFF, (rgba >> 16) & 0xFF, (rgba >> 8) & 0xFF
  return reaper.ColorToNative(r, g, b) | 0x1000000
end

local function qc_markers(res)
  local ranges, marks = {}, {}
  for _, r in ipairs(res.rows) do
    if r.item and reaper.ValidatePtr2(0, r.item, "MediaItem*") then
      local s = reaper.GetMediaItemInfo_Value(r.item, "D_POSITION")
      ranges[#ranges + 1] = { s, s + reaper.GetMediaItemInfo_Value(r.item, "D_LENGTH") }
      local prm = r.prm or res.prm
      local st, col = row_status(r, prm)
      if r.nocat then
        -- Auto modes: the name matches no category of the set, the item was not checked / leveled
        marks[#marks + 1] = { pos = s, col = 0xD060D0FF,
          name = string.format("%sNO CATEGORY | no category of '%s' matches this name | %s", QC_PREFIX, res.set_name or "", r.name or "") }
      elseif st ~= "OK" and st ~= "SKIP" then
        local li = type_info(LOUD_TYPES, r.ltype or prm.loud_type)
        local pi = type_info(PEAK_TYPES, prm.peak_type)
        local what
        if st == "PEAK OVER" then
          what = string.format("%+.1f dB | %s %.1f (spec %.1f)", r.peak - prm.peak, pi.short, r.peak, prm.peak)
        elseif st == "SILENT" then
          what = "no signal"
        else
          what = string.format("%+.1f LU | %s %.1f (target %.0f, %+.0f/%+.0f)", r.loud - r.target, li.short, r.loud, r.target, prm.lo, prm.hi)
        end
        local cat = r.cat or res.proj
        marks[#marks + 1] = { pos = s, col = col,
          name = string.format("%s%s %s%s | %s | %s", QC_PREFIX, st, what,
            r.issues and (" | " .. issues_detail(r)) or "", cat or "", r.name or "") }
      elseif r.issues then
        -- level in spec, but the recording itself has a problem
        marks[#marks + 1] = { pos = s, col = ISSUE_COLOR,
          name = string.format("%s%s | %s | %s", QC_PREFIX, issues_detail(r), r.cat or res.proj or "", r.name or "") }
      end
    end
  end
  reaper.Undo_BeginBlock()
  clear_qc_markers(ranges)
  for _, m in ipairs(marks) do reaper.AddProjectMarker2(0, false, m.pos, 0, m.name, -1, marker_color(m.col)) end
  reaper.Undo_EndBlock("DM Dialogue Leveler: QC markers", -1)
  return #marks
end

---------------------------------------------------------------------------------------------------
-- Results kept per project (project ext state, saved with the project). One report per family:
-- "level" (every Level / Auto Level run), "analyze" (Analyze Max / Auto Analyze), "full" (Analyze Full).
-- A new run only replaces / adds the rows of its own items: the rest of the report is kept.
---------------------------------------------------------------------------------------------------
local RES_KEY  = "results"            -- legacy key (one result set); reports are in results_<family>
-- RES.fams, RES.label, RES.family(res), RES.load_key(key, byg), RES.show(fam): one local (main chunk has 200 max)
local RES = { fams = { "level", "analyze", "full" }, label = { level = "Level", analyze = "Analyze", full = "Analyze Full" } }
RES.skip = { item = true, take = true, env = true, A = true } -- fields not saved

function RES.family(res)
  if res.kind == "level" then return "level" end
  return res.sub == "full" and "full" or "analyze"
end

local function item_guid(it)
  if not (it and reaper.ValidatePtr2(0, it, "MediaItem*")) then return nil end
  local _, g = reaper.GetSetMediaItemInfo_String(it, "GUID", "", false)
  return g
end

-- Lua literal of a table of plain values; category settings (prm / cprm) are stored once in prms
local function ser(v, out, prms)
  local t = type(v)
  if t == "number" then
    if v ~= v then out[#out + 1] = "0/0"
    elseif v == math.huge then out[#out + 1] = "1/0"
    elseif v == -math.huge then out[#out + 1] = "-1/0"
    elseif math.type(v) == "integer" then out[#out + 1] = tostring(v)
    else out[#out + 1] = string.format("%.7g", v) end
  elseif t == "string" then
    out[#out + 1] = (string.format("%q", v):gsub("\\\n", "\\n")) -- one line (stored in the project file)
  elseif t == "boolean" then
    out[#out + 1] = v and "true" or "false"
  elseif t == "table" then
    out[#out + 1] = "{"
    for k, x in pairs(v) do
      local tk, tx = type(k), type(x)
      if (tk == "string" or tk == "number") and not RES.skip[k]
         and (tx == "number" or tx == "string" or tx == "boolean" or tx == "table") then
        out[#out + 1] = "["; ser(k, out); out[#out + 1] = "]="
        if tx == "table" and prms and (k == "prm" or k == "cprm") then
          local i = prms.idx[x]
          if not i then i = #prms.list + 1; prms.list[i] = x; prms.idx[x] = i end
          out[#out + 1] = "{__prm=" .. i .. "}"
        else
          ser(x, out, prms)
        end
        out[#out + 1] = ","
      end
    end
    out[#out + 1] = "}"
  else
    out[#out + 1] = "nil"
  end
end

local function save_results(fam, res)
  local key = RES_KEY .. "_" .. fam
  if not res then reaper.SetProjExtState(0, EXT, key, ""); return end
  local rows = {}
  for _, r in ipairs(res.rows) do
    local g = item_guid(r.item)
    if g then r.guid = g; rows[#rows + 1] = r end
  end
  local prms = { list = {}, idx = {} }
  local body, head, pl = {}, {}, {}
  ser(rows, body, prms)
  ser({ kind = res.kind, auto = res.auto, manual = res.manual, sub = res.sub, prm = res.prm, proj = res.proj,
        set_name = res.set_name, issues_on = res.issues_on, hf_on = res.hf_on, dry = res.dry }, head)
  ser(prms.list, pl)
  reaper.SetProjExtState(0, EXT, key, "return {head=" .. table.concat(head) .. ",prms=" .. table.concat(pl)
    .. ",rows=" .. table.concat(body) .. "}")
end

function RES.load_key(key, byg)
  local ok, s = reaper.GetProjExtState(0, EXT, key)
  if ok == 0 or not s or s == "" then return nil end
  local f = load(s, "results", "t", {})
  if not f then return nil end
  local okc, d = pcall(f)
  if not okc or type(d) ~= "table" or type(d.rows) ~= "table" or type(d.head) ~= "table" then return nil end
  local function fixp(t)
    if type(t) == "table" and t.__prm then return d.prms and d.prms[t.__prm] end
    return t
  end
  local rows = {}
  for _, r in ipairs(d.rows) do
    r.item = r.guid and byg[r.guid]
    if r.item then -- items deleted since are dropped
      r.prm, r.cprm = fixp(r.prm), fixp(r.cprm)
      if r.sub == nil then r.sub, r.auto = d.head.sub, d.head.auto or nil end -- saved by an older version
      rows[#rows + 1] = r
    end
  end
  if #rows == 0 then return nil end
  local res = d.head
  res.rows = rows
  if res.manual == nil then res.manual = not res.auto end
  S.results_id = S.results_id + 1
  res.id = S.results_id
  return res
end

-- the reports of the project in front; returns the one to show (the last one shown)
local function load_results()
  local byg = {}
  for i = 0, reaper.CountMediaItems(0) - 1 do
    local it = reaper.GetMediaItem(0, i)
    local g = item_guid(it)
    if g then byg[g] = it end
  end
  local store = {}
  for _, fam in ipairs(RES.fams) do store[fam] = RES.load_key(RES_KEY .. "_" .. fam, byg) end
  local legacy = RES.load_key(RES_KEY, byg) -- older versions: a single result set
  if legacy then
    local fam = RES.family(legacy)
    if not store[fam] then store[fam] = legacy; save_results(fam, legacy) end
    reaper.SetProjExtState(0, EXT, RES_KEY, "")
  end
  local _, view = reaper.GetProjExtState(0, EXT, RES_KEY .. "_view")
  if not store[view] then
    view = nil
    for _, fam in ipairs(RES.fams) do if store[fam] then view = fam; break end end
  end
  S.res_store, S.res_view = store, view
  return view and store[view] or nil
end

function RES.show(fam)
  S.res_view = fam
  S.results = fam and S.res_store[fam] or nil
  reaper.SetProjExtState(0, EXT, RES_KEY .. "_view", fam or "")
end

-- the new rows replace the rows of the same items in the report of their family, the others are kept
function RES.merge(old, new)
  S.res_seq = math.max((S.res_seq or 0) + 1, os.time() * 1000) -- order of the runs (latest verdict of an item)
  for _, r in ipairs(new.rows) do
    r.prm = r.prm or r.cprm or new.prm -- every row carries its own settings
    r.sub, r.auto, r.seq = new.sub, new.auto or nil, S.res_seq
  end
  new.manual = not new.auto
  if not old then return new end
  local fresh = {}
  for _, r in ipairs(new.rows) do if r.item then fresh[r.item] = true end end
  local rows = {}
  for _, r in ipairs(old.rows) do
    if not (r.item and fresh[r.item]) and r.item and reaper.ValidatePtr2(0, r.item, "MediaItem*") then
      r.prm = r.prm or r.cprm or old.prm
      rows[#rows + 1] = r
    end
  end
  for _, r in ipairs(new.rows) do rows[#rows + 1] = r end
  -- timeline order
  local pos = {}
  for _, r in ipairs(rows) do
    pos[r] = (r.item and reaper.ValidatePtr2(0, r.item, "MediaItem*")) and reaper.GetMediaItemInfo_Value(r.item, "D_POSITION") or math.huge
  end
  table.sort(rows, function(a, b) return pos[a] < pos[b] end)
  new.rows = rows
  -- the report keeps the columns of every kind of run still in it (Category column for the Auto rows)
  local auto, manual = false, false
  for _, r in ipairs(rows) do if r.auto then auto = true else manual = true end end
  new.auto, new.manual = auto, manual
  new.set_name = new.set_name or old.set_name
  new.issues_on = new.issues_on or old.issues_on
  new.hf_on = new.hf_on or old.hf_on
  return new
end

-- An Analyze run on items of the Level report updates their rows there (re-check after a manual fix):
-- final peak / loudness = the new measurement, gain = the item's volume now, QC issues refreshed.
-- Returns true when every measured item of the run was found in the Level report.
function RES.patch_level(res)
  local lv = S.res_store and S.res_store.level
  if not lv then return false end
  local by = {}
  for _, r in ipairs(lv.rows) do if r.item then by[r.item] = r end end
  local all, any = true, false
  for _, n in ipairs(res.rows) do
    local r = n.item and by[n.item]
    if not r then
      if not n.skip then all = false end
    elseif not n.skip and n.peak then
      any = true
      r.postP = n.peak
      if n.loud and (not r.ltype or n.ltype == r.ltype) then r.postL = n.loud end
      if reaper.ValidatePtr2(0, n.item, "MediaItem*") then r.gain = to_db(reaper.GetMediaItemInfo_Value(n.item, "D_VOL")) end
      r.issues, r.qlift, r.qrange, r.hf, r.hf_med, r.clips = n.issues, n.qlift, n.qrange, n.hf, n.hf_med, n.clips
      r.approved = n.approved
      r.dry, r.clamped, r.skip = res.dry, false, nil
      r.trace = r.trace or {}
      r.trace[#r.trace + 1] = string.format("Re-measured by Analyze on %s (manual changes included): peak %.1f / loud %.1f, item volume %+.1f dB.",
        os.date("%Y-%m-%d %H:%M"), n.peak, n.loud or -200, r.gain or 0)
    end
  end
  if any then
    lv.issues_on = lv.issues_on or res.issues_on
    lv.cells = nil -- the table is rebuilt with the new values
    save_results("level", lv)
  end
  return all and any
end

local function set_results(res)
  local fam = RES.family(res)
  S.res_store = S.res_store or {}
  -- the rows of this run only: RES.merge puts the earlier rows of the report into res.rows
  local fresh = { rows = res.rows, dry = res.dry, issues_on = res.issues_on }
  S.res_store[fam] = RES.merge(S.res_store[fam], res)
  save_results(fam, S.res_store[fam])
  -- re-check of leveled items while the Level report is shown: update it and keep it on screen
  -- (with this run's measurements only, never the older Analyze rows taken before the leveling)
  local keep = fam ~= "level" and S.res_view == "level" and RES.patch_level(fresh)
  RES.show(keep and "level" or fam)
  reaper.MarkProjectDirty(0) -- the reports are saved with the project
end

-- approve (on) or clear the approval (not on) of the envelope QC of these items, in every report,
-- and refresh their QC markers. Returns the number of items changed.
function ITAG.apply(items, on)
  local oth = S.specs.other
  local set, n = {}, 0
  reaper.Undo_BeginBlock()
  for _, it in ipairs(items) do
    if (ITAG.get(it) ~= nil) ~= on then ITAG.set(it, on); n = n + 1 end
    set[it] = true
  end
  local qrows = {}
  for _, fam in ipairs(RES.fams) do
    local R = S.res_store and S.res_store[fam]
    if R then
      local hit = false
      for _, r in ipairs(R.rows) do
        if r.item and set[r.item] and not r.skip then
          ITAG.env(r, oth)
          hit = true
          -- QC marker rows from the report shown (level rows: the final values)
          if R == S.results and (fam ~= "level" or r.postL) then
            qrows[#qrows + 1] = fam == "level"
              and { item = r.item, name = r.name, len = r.len, peak = r.postP, loud = r.postL, ltype = r.ltype, cat = r.cat,
                    prm = r.prm or r.cprm or R.prm, issues = r.issues, hf = r.hf, hf_med = r.hf_med, clips = r.clips,
                    qlift = r.qlift, qrange = r.qrange }
              or r
          end
        end
      end
      if hit then R.cells = nil; save_results(fam, R) end
    end
  end
  if oth.qc_markers and #qrows > 0 and S.results then
    qc_markers({ rows = qrows, prm = S.results.prm, proj = S.results.proj, set_name = S.results.set_name })
  end
  reaper.Undo_EndBlock(SCRIPT_NAME .. (on and ": approve envelope QC" or ": clear envelope QC approval"), -1)
  reaper.MarkProjectDirty(0)
  return n
end

local function finish_job(cancelled)
  local J = S.job
  S.job = nil
  local dt = reaper.time_precise() - J.t_start
  S.results_id = S.results_id + 1
  flag_issues(J.rows, J.oth, J.kind ~= "analyze") -- leveled again: earlier approvals no longer count
  local res = { kind = J.kind == "auto" and "level" or J.kind, auto = J.cats ~= nil, sub = J.sub, rows = J.rows,
                prm = J.prm, proj = J.proj, set_name = J.set_name, id = S.results_id,
                issues_on = J.oth.qc_muffled or J.oth.qc_clipping or J.oth.qc_env, hf_on = J.oth.qc_muffled }
  if cancelled then
    if J.applied then
      for _, p in ipairs(J.plans) do ITAG.stamp(p.A.item) end -- what the tool wrote, to notice manual edits
      S.status = "Through-FX correction cancelled: the leveling is applied, the corrections done so far are kept (undo to remove them)."
      set_results(res)
    else
      -- the table stays as it was before the run (no partial Analyze results)
      S.status = string.format("Cancelled after %d / %d items. Nothing was changed.", J.i - 1, #J.items)
    end
    return
  end
  local dry_txt = ""
  if J.oth.dry_run then
    if J.dry_error then
      dry_txt = " Through-FX measurement FAILED: " .. J.dry_error .. " (values are the item's own)."
    elseif J.kind == "analyze" then
      dry_txt = " Measured through the whole chain up to the master (dry run)."
    elseif J.corrected then
      local n = 0
      for _ in pairs(J.corrected) do n = n + 1 end
      dry_txt = string.format(" Through the chain up to the master (dry run): %d items corrected.", n)
    end
  end
  res.dry = J.oth.dry_run and not J.dry_error
  if J.kind == "level" or J.kind == "auto" then
    job_apply(J)
    for _, p in ipairs(J.plans) do ITAG.stamp(p.A.item) end -- what the tool wrote, to notice manual edits
  end
  if J.kind == "auto" then
    local per = {}
    for _, p in ipairs(J.plans) do per[p.cat] = (per[p.cat] or 0) + 1 end
    local nc = 0
    for _ in pairs(per) do nc = nc + 1 end
    S.status = string.format("Auto (%s, %s): leveled %d items in %d categories in %.1f s.%s%s%s%s",
      J.set_name, J.scope == "project" and "whole project" or "selection", #J.plans, nc, dt,
      J.unassigned > 0 and string.format(" %d without category (not touched).", J.unassigned) or "",
      J.ties > 0 and string.format(" %d matched 2 categories equally (check them).", J.ties) or "",
      J.skipped > 0 and string.format(" %d already leveled (skipped).", J.skipped) or "",
      J.silent > 0 and string.format(" %d silent (skipped).", J.silent) or "")
  elseif J.kind == "level" then
    job_apply(J)
    S.status = string.format("Leveled %d items (%s, %s / %s, mode %s) in %.1f s.%s%s",
      #J.plans, J.sub == "peak" and "peaks" or "loudness", J.set_name, J.proj, MODES[J.mode], dt,
      J.skipped > 0 and string.format(" %d already leveled (skipped).", J.skipped) or "",
      J.silent > 0 and string.format(" %d silent (skipped).", J.silent) or "")
  else
    local ok, measured = 0, 0
    for _, r in ipairs(J.rows) do
      if not r.skip then measured = measured + 1 end
      if row_status(r, J.prm) == "OK" then ok = ok + 1 end
    end
    res.dry = J.oth.dry_run and not J.dry_error
    local nm = J.oth.qc_markers and qc_markers(res) or nil
    S.status = string.format("Analyzed %d items in %.1f s: %d in spec, %d out of spec / silent%s.%s%s", measured, dt, ok, measured - ok,
      nm and string.format(" (%d QC markers)", nm) or "",
      (J.unassigned or 0) > 0 and string.format(" %d without category (not checked).", J.unassigned) or "",
      (J.ties or 0) > 0 and string.format(" %d matched 2 categories equally.", J.ties) or "")
  end
  -- leveling: QC markers from the final values (through the master when measured there)
  if (J.kind == "level" or J.kind == "auto") and J.oth.qc_markers then
    local qrows = {}
    for _, r in ipairs(J.rows) do
      if r.nocat then
        qrows[#qrows + 1] = { item = r.item, name = r.name, skip = r.skip, nocat = true }
      elseif not r.skip and r.postL then -- items not leveled keep their markers
        qrows[#qrows + 1] = { item = r.item, name = r.name, len = r.len, peak = r.postP, loud = r.postL, ltype = r.ltype,
                              cat = r.cat, prm = (r.cat and J.set and J.set.params[r.cat]) or J.prm,
                              issues = r.issues, hf = r.hf, hf_med = r.hf_med, clips = r.clips }
      end
    end
    local nm = qc_markers({ rows = qrows, prm = J.prm, proj = J.proj, set_name = J.set_name })
    S.status = S.status .. string.format(" %d QC markers.", nm)
  end
  local ni = 0
  for _, r in ipairs(J.rows) do if r.issues then ni = ni + 1 end end
  if ni > 0 then S.status = S.status .. string.format(" %d with QC issues (muffled / clipped / lifted / reshaped).", ni) end
  if J.chain then
    local nc = 0
    for _, r in ipairs(J.rows) do if r.chain then nc = nc + 1 end end
    S.status = S.status .. (J.chain_error and (" Plan through the chain FAILED (" .. J.chain_error .. "): planned on the raw items.")
      or string.format(" Planned through the chain: %d items.", nc))
    if J.chain_fail then
      S.status = S.status .. string.format(" %d planned on the raw item instead: %s.", J.chain_fail, J.chain_why or "?")
    end
  end
  S.status = S.status .. (J.oos_note or "") .. dry_txt
  if J.tm and (J.tm.render > 0 or J.tm.master > 0) then
    S.status = S.status .. string.format(" Time: analysis %.1f s%s%s.", J.tm.analysis,
      J.tm.render > 0 and string.format(", render through the chain %.1f s", J.tm.render) or "",
      J.tm.master > 0 and string.format(", measures at the master %.1f s", J.tm.master) or "")
  end
  set_results(res)
end

local function step_job()
  local J = S.job
  if not J then return end
  -- through-FX phases (one dry run batch per frame so the UI stays responsive)
  J.tm = J.tm or { render = 0, analysis = 0, master = 0 }
  local t0 = reaper.time_precise()
  if J.phase == "chain_render" then
    chain_render_step(J)
    J.tm.render = J.tm.render + reaper.time_precise() - t0
    if J.di > #J.dry_list then J.phase, J.dry_list, J.di = nil, nil, nil end
    return
  elseif J.phase == "dry_analyze" then
    dry_analyze_step(J)
    J.tm.master = J.tm.master + reaper.time_precise() - t0
    if J.di > #J.dry_list then finish_job(false) end
    return
  elseif J.phase == "dry_correct" then
    dry_correct_step(J)
    J.tm.master = J.tm.master + reaper.time_precise() - t0
    if J.pass > DRY_PASSES then finish_job(false) end
    return
  end
  local t_end = reaper.time_precise() + 0.035
  while J.i <= #J.items and reaper.time_precise() < t_end do
    local idx = J.i
    local item = J.items[idx]
    J.i = J.i + 1
    -- Auto: each item uses the settings of its own category
    local cat = J.cats and J.cats[idx]
    local prm = cat and J.set.params[cat.name] or J.prm
    local want_tp = (J.kind == "analyze") or prm.peak_type == "true"
    if reaper.ValidatePtr2(0, item, "MediaItem*") then
      local A, raw
      local cfile = J.chain and J.chain[item]
      if cfile then
        -- planned on the render through the chain; the recording QC (muffled / clipped) stays on the raw file
        local why
        A, why = analyze_rendered(item, cfile, prm.window, want_tp, J.oth.mono_dual, false)
        if not A then J.chain_fail, J.chain_why = (J.chain_fail or 0) + 1, why end
        if A and (J.oth.qc_muffled or J.oth.qc_clipping) then
          raw = analyze_item(item, prm.window, false, J.oth.mono_dual, J.oth.qc_muffled, true)
          if raw then set_activity(raw, J.oth.gate_db) end
        end
      elseif J.chain and not J.chain_error then
        J.chain_fail, J.chain_why = (J.chain_fail or 0) + 1, "REAPER wrote no render file"
      end
      if not A then A = analyze_item(item, prm.window, want_tp, J.oth.mono_dual, J.oth.qc_muffled) end
      local q = raw or A
      if A then
        if J.kind == "level" or J.kind == "auto" then
          local plan = plan_item(A, J.sub, J.mode, prm, J.oth)
          if plan.skip then
            J.silent = J.silent + 1
            J.rows[#J.rows + 1] = { item = item, name = A.name, skip = plan.skip, cat = cat and cat.name }
          else
            plan.A = A
            plan.cat = cat and cat.name
            plan.ptype, plan.corr = prm.peak_type, 0
            J.plans[#J.plans + 1] = plan
            plan.row = {
              item = item, name = A.name, preP = plan.preP, preL = plan.preL, ltype = plan.ltype,
              gain = plan.item_db, dips = plan.dips, postP = plan.postP, postL = plan.postL,
              clamped = plan.clamped, is_long = plan.is_long, padded = plan.padded,
              len = A.len, target = plan.target, limit = plan.limit, mtype = plan.mtype, smooth_n = plan.smooth_n,
              cat = cat and cat.name, tie = cat and cat.tie, peak_spec = prm.peak, peak_type = prm.peak_type, cprm = prm,
              hf = hf_level(q), clips = q.clips, chain = A.chain, qlift = plan.qlift, qrange = plan.qrange,
            }
            J.rows[#J.rows + 1] = plan.row
          end
        else
          set_activity(A, J.oth.gate_db)
          local g = current_gains(A)
          local M = measure(A, g, g)
          local lt = effective_loud(prm, A.len)
          local qlift, qrange
          if A.env then
            local br = J.oth.breaths ~= false and LEV.breaths(A, J.oth.breath_db) or nil
            qlift, qrange = LEV.env_qc(A, g, J.oth.qc_low_db, br)
          end
          J.rows[#J.rows + 1] = {
            item = item, name = A.name, len = A.len, M = M,
            peak = M[prm.peak_type], loud = M[lt], ltype = lt, padded = is_padded(lt, A.len),
            leveled = is_leveled(item),
            cat = cat and cat.name, tie = cat and cat.tie, prm = cat and prm or nil, cprm = prm,
            hf = hf_level(A), clips = A.clips, qlift = qlift, qrange = qrange,
          }
        end
      end
    end
  end
  J.tm.analysis = J.tm.analysis + reaper.time_precise() - t0
  if J.i > #J.items then
    if J.oth.dry_run then
      -- second phase: measure through the whole chain (master included) with REAPER's dry run
      if J.kind == "analyze" then
        J.dry_list = {}
        for _, r in ipairs(J.rows) do if r.M then J.dry_list[#J.dry_list + 1] = r end end
        if #J.dry_list > 0 then J.phase, J.di = "dry_analyze", 1; return end
      elseif #J.plans > 0 then
        job_apply(J)
        J.phase, J.di, J.pass, J.dry_list, J.corrected = "dry_correct", 1, 1, J.plans, {}
        return
      end
    end
    finish_job(false)
  end
end

---------------------------------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------------------------------
ctx = ImGui.CreateContext(SCRIPT_NAME)

local specs_dirty = false
local function mark_dirty() specs_dirty = true end
local function flush_specs()
  if specs_dirty then save_specs(S.specs); specs_dirty = false end
end

local function input_num(label, v, fmt, tip_key, step, width)
  ImGui.SetNextItemWidth(ctx, width or -1)
  local ch, nv = ImGui.InputDouble(ctx, label, v, step or 0, step and step * 5 or 0, fmt)
  long_tip(tip_key)
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then flush_specs() end
  if ch then mark_dirty(); return nv end
  return v
end

local function type_combo(id, list, cur, tip_key)
  local info = type_info(list, cur)
  ImGui.SetNextItemWidth(ctx, -1)
  local nv = cur
  if ImGui.BeginCombo(ctx, id, info.label) then
    for _, t in ipairs(list) do
      if ImGui.Selectable(ctx, t.label, t.id == cur) then nv = t.id end
    end
    ImGui.EndCombo(ctx)
  end
  long_tip(tip_key)
  if nv ~= cur then mark_dirty() end -- saved at the end of the frame, once the caller has stored nv
  return nv
end

local function label(txt, tip_key)
  ImGui.AlignTextToFramePadding(ctx)
  ImGui.Text(ctx, txt)
  long_tip(tip_key)
end
local function label_cell(txt, tip_key)
  ImGui.TableNextColumn(ctx)
  label(txt, tip_key)
end

local HELP = [[
WORKFLOW
 1. Select the items of the session (or a whole marker / region).
 2. Pick the Spec preset and the category: its values are loaded from the spec file.
    If the category has "Name match" terms they fill Custom Search automatically.
 3. Press Filter Takes: every selected item whose take name doesn't match is unselected.
 4. Pick the Mode and press Level Peaks or Level Loudness. One undo point for the whole batch.
 5. Analyze Max / Analyze Full to QC the result against the category's range, click a row
    to jump to the item, tick 'Out-of-spec only' to list just what needs a manual touch.

PRESETS & CATEGORIES
 More menu: new / duplicate / rename / delete preset.
 Right-click in the category list: add, duplicate, rename, move, delete.
 Everything is saved in DM_DialogueLeveler_Specs.toml next to the script (human editable).

Hover any label or field for about a second to get a detailed explanation.

NOTES
 * The tool owns the item volume and the take volume envelope: leveling resets both.
   Take volume, take FX and item fades are left untouched (take volume is accounted for).
 * 'Re-level Items' unticked = items already leveled by the tool are skipped.
 * Reset Items (or More > Reset selected items): item volume 0 dB + volume envelope removed.
]]

local function draw_menu()
  if not ImGui.BeginMenuBar(ctx) then return end
  if ImGui.BeginMenu(ctx, "More") then
    if ImGui.MenuItem(ctx, "New preset...") then S.popup = "set_new"; S.edit_name = "New preset" end
    if ImGui.MenuItem(ctx, "Duplicate preset...") then S.popup = "set_dup"; S.edit_name = S.set_name .. " copy" end
    if ImGui.MenuItem(ctx, "Rename preset...") then S.popup = "set_rename"; S.edit_name = S.set_name end
    if ImGui.MenuItem(ctx, "Delete preset '" .. S.set_name .. "'", nil, false, #S.specs.order > 1) then S.popup = "set_delete" end
    ImGui.Separator(ctx)
    if ImGui.MenuItem(ctx, "Save specs") then save_specs(S.specs); specs_dirty = false; S.status = "Specs saved." end
    if ImGui.MenuItem(ctx, "Reload spec file") then
      S.specs = load_specs(); validate_selection(); specs_dirty = false
      S.status = spec_error and "Spec file NOT loaded (see the error above)." or "Specs reloaded."
    end
    if ImGui.MenuItem(ctx, "Open spec file") then
      if not reaper.file_exists(SPEC_FILE) then save_specs(S.specs) end
      if reaper.CF_ShellExecute then reaper.CF_ShellExecute(SPEC_FILE)
      else os.execute('start "" "' .. SPEC_FILE .. '"') end
    end
    if ImGui.MenuItem(ctx, "Reset specs to defaults") then S.popup = "reset" end
    ImGui.Separator(ctx)
    if ImGui.MenuItem(ctx, "Reset selected items") then reset_selected_items() end
    if ImGui.MenuItem(ctx, "Select items leveled by the tool (in selection)") then
      local list = {}
      for _, it in ipairs(get_selected_audio_items()) do if is_leveled(it) then list[#list + 1] = it end end
      select_only(list); S.status = string.format("%d leveled items selected.", #list)
    end
    ImGui.EndMenu(ctx)
  end
  if ImGui.BeginMenu(ctx, "Dock") then
    local docked = ImGui.IsWindowDocked(ctx)
    if ImGui.MenuItem(ctx, docked and "Undock" or "Dock in REAPER docker") then S.dock_req = not docked end
    ImGui.EndMenu(ctx)
  end
  if ImGui.BeginMenu(ctx, "Help") then
    if ImGui.MenuItem(ctx, "How it works...") then S.popup = "help" end
    ImGui.MenuItem(ctx, SCRIPT_NAME .. " v" .. VERSION, nil, false, false)
    ImGui.EndMenu(ctx)
  end
  ImGui.EndMenuBar(ctx)
end

-- modal asking for a name. exists(name) -> true if taken. on_ok(name)
local function name_modal(id, prompt, exists, on_ok)
  if not ImGui.BeginPopupModal(ctx, id, true, ImGui.WindowFlags_AlwaysAutoResize) then return end
  ImGui.Text(ctx, prompt)
  if ImGui.IsWindowAppearing(ctx) then ImGui.SetKeyboardFocusHere(ctx) end
  ImGui.SetNextItemWidth(ctx, 300)
  local _, nm = ImGui.InputText(ctx, "##name", S.edit_name)
  S.edit_name = nm
  local trimmed = nm:match("^%s*(.-)%s*$")
  local valid = trimmed ~= "" and not exists(trimmed)
  if not valid and trimmed ~= "" then ImGui.TextColored(ctx, 0xFFA040FF, "This name already exists.") end
  ImGui.BeginDisabled(ctx, not valid)
  if ImGui.Button(ctx, "OK", 120) or (valid and ImGui.IsKeyPressed(ctx, ImGui.Key_Enter)) then
    on_ok(trimmed); save_specs(S.specs); save_ui_state(); ImGui.CloseCurrentPopup(ctx)
  end
  ImGui.EndDisabled(ctx)
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Cancel", 120) then ImGui.CloseCurrentPopup(ctx) end
  ImGui.EndPopup(ctx)
end

local function confirm_modal(id, text, on_ok)
  if not ImGui.BeginPopupModal(ctx, id, true, ImGui.WindowFlags_AlwaysAutoResize) then return end
  ImGui.Text(ctx, text)
  if ImGui.Button(ctx, "OK", 120) then on_ok(); save_specs(S.specs); save_ui_state(); ImGui.CloseCurrentPopup(ctx) end
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Cancel", 120) then ImGui.CloseCurrentPopup(ctx) end
  ImGui.EndPopup(ctx)
end

local POPUP_IDS = {
  help = "Help##dl", set_new = "New preset##dl", set_dup = "Duplicate preset##dl", set_rename = "Rename preset##dl",
  set_delete = "Delete preset##dl", reset = "Reset specs##dl",
  proj_add = "Add category##dl", proj_rename = "Rename category##dl", proj_dup = "Duplicate category##dl",
  proj_delete = "Delete category##dl",
}

local function draw_popups()
  if S.popup then
    if POPUP_IDS[S.popup] then ImGui.OpenPopup(ctx, POPUP_IDS[S.popup]) end
    S.popup = nil
  end

  ImGui.SetNextWindowSize(ctx, 640, 480, ImGui.Cond_FirstUseEver)
  if ImGui.BeginPopupModal(ctx, POPUP_IDS.help, true) then
    ImGui.Text(ctx, HELP)
    if ImGui.Button(ctx, "Close", 120) then ImGui.CloseCurrentPopup(ctx) end
    ImGui.EndPopup(ctx)
  end

  local function set_exists(n) return S.specs.sets[n] ~= nil end
  name_modal(POPUP_IDS.set_new, "New preset name:", set_exists, function(n)
    S.specs.sets[n] = { projections = { "Custom" }, params = { Custom = deep_copy(PARAM_DEFAULTS) } }
    S.specs.order[#S.specs.order + 1] = n
    S.set_name = n; validate_selection()
  end)
  name_modal(POPUP_IDS.set_dup, "Copy of '" .. S.set_name .. "', new name:", set_exists, function(n)
    S.specs.sets[n] = deep_copy(cur_set())
    S.specs.order[#S.specs.order + 1] = n
    S.set_name = n
  end)
  name_modal(POPUP_IDS.set_rename, "Rename preset '" .. S.set_name .. "' to:", set_exists, function(n)
    S.specs.sets[n] = S.specs.sets[S.set_name]; S.specs.sets[S.set_name] = nil
    for i, x in ipairs(S.specs.order) do if x == S.set_name then S.specs.order[i] = n end end
    S.set_name = n
  end)
  confirm_modal(POPUP_IDS.set_delete, "Delete preset '" .. S.set_name .. "'?", function()
    S.specs.sets[S.set_name] = nil
    for i, n in ipairs(S.specs.order) do if n == S.set_name then table.remove(S.specs.order, i) break end end
    S.set_name = S.specs.order[1]; validate_selection()
  end)
  confirm_modal(POPUP_IDS.reset, "Overwrite the spec file with the default presets?", function()
    spec_error, spec_warn = nil, nil
    S.specs = default_specs(); validate_selection()
  end)

  local set = cur_set()
  local target = (S.edit_target and set.params[S.edit_target]) and S.edit_target or S.proj
  local function proj_exists(n) return set.params[n] ~= nil end
  name_modal(POPUP_IDS.proj_add, "New category name:", proj_exists, function(n)
    set.params[n] = deep_copy(set.params[target] or PARAM_DEFAULTS); set.params[n].match = ""
    table.insert(set.projections, n)
    select_projection(n)
  end)
  name_modal(POPUP_IDS.proj_dup, "Copy of '" .. target .. "', new name:", proj_exists, function(n)
    set.params[n] = deep_copy(set.params[target])
    for i, x in ipairs(set.projections) do if x == target then table.insert(set.projections, i + 1, n) break end end
    select_projection(n)
  end)
  name_modal(POPUP_IDS.proj_rename, "Rename '" .. target .. "' to:", proj_exists, function(n)
    set.params[n] = set.params[target]; set.params[target] = nil
    for i, x in ipairs(set.projections) do if x == target then set.projections[i] = n end end
    if S.proj == target then S.proj = n end
  end)
  confirm_modal(POPUP_IDS.proj_delete, "Delete category '" .. target .. "'?", function()
    if #set.projections <= 1 then return end
    set.params[target] = nil
    for i, x in ipairs(set.projections) do if x == target then table.remove(set.projections, i) break end end
    validate_selection()
  end)
end

-- number of items of the project matching each category of the current preset.
-- Recomputed only when the project, the preset or a Name match changed (at most every 0.5 s).
local count_cache = { key = nil, t = 0, counts = {} }
local function category_counts()
  local set = cur_set()
  local parts = { reaper.GetProjectStateChangeCount(0), S.set_name }
  for _, pn in ipairs(set.projections) do parts[#parts + 1] = set.params[pn].match end
  local key = table.concat(parts, "\1")
  local now = reaper.time_precise()
  if key == count_cache.key or (count_cache.key and now - count_cache.t < 0.5) then return count_cache.counts end
  local names = {}
  for i = 0, reaper.CountMediaItems(0) - 1 do
    local take = reaper.GetActiveTake(reaper.GetMediaItem(0, i))
    if take then names[#names + 1] = take_name(take) end
  end
  local counts = {}
  for _, pn in ipairs(set.projections) do
    local q = set.params[pn].match
    if q:match("%S") then
      local n = 0
      for _, nm in ipairs(names) do if name_matches(nm, q) then n = n + 1 end end
      counts[pn] = n
    end -- no Name match: unknown (nil)
  end
  count_cache.key, count_cache.t, count_cache.counts = key, now, counts
  return counts
end

local function draw_projection_list(w, h)
  if not ImGui.BeginChild(ctx, "##proj", w, h, ImGui.ChildFlags_Border) then return end
  local list = cur_set().projections
  local counts = category_counts()
  local shown = 0
  for _, pn in ipairs(list) do if not S.only_session or counts[pn] ~= 0 then shown = shown + 1 end end
  local oc, ov = ImGui.Checkbox(ctx, "In session only", S.only_session)
  long_tip("only_session")
  if oc then S.only_session = ov; reaper.SetExtState(EXT, "only_session", ov and "1" or "0", true) end
  ImGui.SameLine(ctx)
  ImGui.TextDisabled(ctx, string.format("%d / %d", shown, #list))
  ImGui.Separator(ctx)
  local grey = ImGui.GetColor(ctx, ImGui.Col_TextDisabled)
  local move
  for i, pn in ipairs(list) do
    local n = counts[pn]
    if not (S.only_session and n == 0) then
    if n == 0 then ImGui.PushStyleColor(ctx, ImGui.Col_Text, grey) end
    local lbl = n and string.format("%s  (%d)##p%d", pn, n, i) or (pn .. "##p" .. i)
    local clicked = ImGui.Selectable(ctx, lbl, S.proj == pn, ImGui.SelectableFlags_AllowDoubleClick)
    if n == 0 then ImGui.PopStyleColor(ctx) end
    if clicked then
      select_projection(pn)
      -- double-click: select every item of the project that matches the category
      if ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left) then
        if cur_params().match:match("%S") then
          filter_takes(true)
        else
          S.status = "'" .. pn .. "' has no Name match terms: nothing to select."
        end
      end
    end
    long_tip("projections")
    if ImGui.BeginPopupContextItem(ctx) then
      S.edit_target = pn
      if ImGui.MenuItem(ctx, "Add category...") then S.popup = "proj_add"; S.edit_name = "" end
      if ImGui.MenuItem(ctx, "Duplicate...") then S.popup = "proj_dup"; S.edit_name = pn .. " copy" end
      if ImGui.MenuItem(ctx, "Rename...") then S.popup = "proj_rename"; S.edit_name = pn end
      if ImGui.MenuItem(ctx, "Move up", nil, false, i > 1) then move = { i, i - 1 } end
      if ImGui.MenuItem(ctx, "Move down", nil, false, i < #list) then move = { i, i + 1 } end
      ImGui.Separator(ctx)
      if ImGui.MenuItem(ctx, "Delete", nil, false, #list > 1) then S.popup = "proj_delete" end
      ImGui.EndPopup(ctx)
    end
    end -- shown
  end
  if ImGui.BeginPopupContextWindow(ctx, "##projctx", ImGui.PopupFlags_MouseButtonRight | ImGui.PopupFlags_NoOpenOverItems) then
    S.edit_target = S.proj
    if ImGui.MenuItem(ctx, "Add category...") then S.popup = "proj_add"; S.edit_name = "" end
    ImGui.EndPopup(ctx)
  end
  if move then
    list[move[1]], list[move[2]] = list[move[2]], list[move[1]]
    save_specs(S.specs)
  end
  ImGui.EndChild(ctx)
end

-- property grid: label on the left, control on the right
local label_w = 150 -- set per frame from the available width
local function grid_begin(id)
  -- label_w in the id: ImGui only reads a fixed column width when the table is created
  if not ImGui.BeginTable(ctx, id .. "_" .. label_w, 2, ImGui.TableFlags_SizingFixedFit | ImGui.TableFlags_NoSavedSettings) then return false end
  ImGui.TableSetupColumn(ctx, "l", ImGui.TableColumnFlags_WidthFixed, label_w)
  ImGui.TableSetupColumn(ctx, "v", ImGui.TableColumnFlags_WidthStretch)
  return true
end
local function grid_row(lbl, tip_key)
  ImGui.TableNextRow(ctx)
  ImGui.TableNextColumn(ctx); label(lbl, tip_key)
  ImGui.TableNextColumn(ctx)
end
local function section(title, tip_key)
  ImGui.Spacing(ctx)
  ImGui.SeparatorText(ctx, title)
  if tip_key then long_tip(tip_key) end
end
local function half_width()
  local spacing = ImGui.GetStyleVar(ctx, ImGui.StyleVar_ItemSpacing)
  return (ImGui.GetContentRegionAvail(ctx) - spacing) / 2
end

-- slider (Ctrl+click to type a value, it can then go beyond the slider range)
-- default value of a setting (right-click on a slider): the value of the built-in preset when the
-- current preset / category is one of them, otherwise the tool default.
-- key = the setting name (the sliders use it as their tooltip key).
local BUILTIN = default_specs()
local function default_for(key)
  if BUILTIN.other[key] ~= nil then return BUILTIN.other[key] end
  local set = BUILTIN.sets[S.set_name]
  local p = set and set.params[S.proj]
  if p and p[key] ~= nil then return p[key] end
  return PARAM_DEFAULTS[key]
end

-- slider (Ctrl+click to type a value, it can then go beyond the slider range; right-click = default)
local function slider(id, v, lo, hi, fmt, tip_key, width, is_int)
  ImGui.SetNextItemWidth(ctx, width or -1)
  local ch, nv
  if is_int then
    ch, nv = ImGui.SliderInt(ctx, id, math.floor(v + 0.5), lo, hi, fmt)
  else
    ch, nv = ImGui.SliderDouble(ctx, id, v, lo, hi, fmt)
  end
  long_tip(tip_key)
  if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then
    local d = default_for(tip_key)
    if type(d) == "number" and d ~= v then mark_dirty(); return d end -- saved at the end of the frame
    return v
  end
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then flush_specs() end
  if ch then mark_dirty(); return nv end
  return v
end
local function text_field(id, v, tip_key)
  ImGui.SetNextItemWidth(ctx, -1)
  local ch, nv = ImGui.InputText(ctx, id, v)
  long_tip(tip_key)
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then flush_specs() end
  if ch then mark_dirty(); return nv end
  return v
end
local function check(lbl, v, tip_key)
  local ch, nv = ImGui.Checkbox(ctx, lbl, v)
  long_tip(tip_key)
  if ch then mark_dirty(); return nv end -- saved at the end of the frame, once the caller has stored nv
  return v
end

-- left column: what the file must measure
local function draw_spec_sections(p)
  local pinfo = type_info(PEAK_TYPES, p.peak_type)
  local linfo = type_info(LOUD_TYPES, p.loud_type)
  section("Peak", "peak")
  if grid_begin("##g_peak") then
    grid_row("Measurement", "peak_type"); p.peak_type = type_combo("##ptype", PEAK_TYPES, p.peak_type, "peak_type")
    grid_row("Limit (max)", "peak");      p.peak = slider("##peak", p.peak, -24, 0, "%.1f " .. pinfo.unit, "peak")
    ImGui.EndTable(ctx)
  end

  section("Loudness", "loud")
  if grid_begin("##g_loud") then
    grid_row("Measurement", "loud_type"); p.loud_type = type_combo("##ltype", LOUD_TYPES, p.loud_type, "loud_type")
    grid_row("Target", "loud");           p.loud = slider("##loud", p.loud, -40, -6, "%.1f " .. linfo.unit, "loud")
    grid_row("Accepted range", "lo")
    local w = half_width()
    p.lo = math.min(0, slider("##lo", p.lo, -10, 0, "%.1f", "lo", w))
    ImGui.SameLine(ctx)
    p.hi = math.max(0, slider("##hi", p.hi, 0, 10, "%+.1f", "hi"))
    grid_row("Long files from", "long_len")
    p.long_len = math.max(0, slider("##longlen", p.long_len, 0, 10, p.long_len > 0 and "%.1f s" or "off", "long_len"))
    if p.long_len > 0 then
      local lli = type_info(LOUD_TYPES, p.long_type)
      grid_row("  Long: measurement", "long_type"); p.long_type = type_combo("##longtype", LOUD_TYPES, p.long_type, "long_type")
      grid_row("  Long: target", "long_target");    p.long_target = slider("##longtgt", p.long_target, -40, -6, "%.1f " .. lli.unit, "long_target")
    end
    grid_row("Name match", "match"); p.match = text_field("##match", p.match, "match")
    ImGui.EndTable(ctx)
  end
end

-- right column: how the envelope is drawn
local function draw_shape_sections(p)
  section("Envelope", "cycles")
  if grid_begin("##g_env") then
    grid_row("Cycles", "cycles");   p.cycles = slider("##cyc", p.cycles, 0, 10, "%d", "cycles", nil, true)
    grid_row("Window", "window");   p.window = clamp(slider("##win", p.window, 5, 500, "%.0f ms", "window"), 5, 2000)
    grid_row("Tension", "tension"); p.tension = clamp(slider("##ten", p.tension, 0, 1, "%.2f", "tension"), 0, 1)
    ImGui.EndTable(ctx)
  end

  section("Ride", "ride")
  if grid_begin("##g_ride") then
    grid_row("Enabled", "ride"); p.ride = check("##ride_on", p.ride, "ride")
    if p.ride then
      grid_row("Range", "ride_range");     p.ride_range = clamp(slider("##rrange", p.ride_range, 0, 10, "%.1f LU", "ride_range"), 0, 20)
      grid_row("Strength", "ride_amount"); p.ride_amount = clamp(slider("##ramount", p.ride_amount, 0, 100, "%.0f %%", "ride_amount"), 0, 100)
      grid_row("Max cut", "ride_cut");     p.ride_cut = clamp(slider("##rcut", p.ride_cut, 0, 20, "%.1f dB", "ride_cut"), 0, 30)
      grid_row("Max boost", "ride_boost"); p.ride_boost = clamp(slider("##rboost", p.ride_boost, 0, 6, "%.1f dB", "ride_boost"), 0, 6)
    end
    ImGui.EndTable(ctx)
  end

  section("Peak smoothing", "smooth")
  if grid_begin("##g_smooth") then
    grid_row("Enabled", "smooth"); p.smooth = check("##smooth_on", p.smooth, "smooth")
    if p.smooth then
      grid_row("Crest threshold", "smooth_crest"); p.smooth_crest = clamp(slider("##screst", p.smooth_crest, 0, 30, "%.1f dB", "smooth_crest"), 0, 40)
      grid_row("Strength", "smooth_amount");       p.smooth_amount = clamp(slider("##samount", p.smooth_amount, 0, 100, "%.0f %%", "smooth_amount"), 0, 100)
      grid_row("Max reduction", "smooth_max");     p.smooth_max = clamp(slider("##smax", p.smooth_max, 0, 12, "%.1f dB", "smooth_max"), 0, 12)
      grid_row("Ramp", "smooth_ramp");             p.smooth_ramp = clamp(slider("##sramp", p.smooth_ramp, 0.5, 20, "%.1f ms", "smooth_ramp"), 0.5, 50)
    end
    ImGui.EndTable(ctx)
  end
end

local TWO_COL_MIN_W = 560 -- below this the panel falls back to one column

local function draw_params_panel()
  local p = cur_params()
  ImGui.TextDisabled(ctx, "Sliders: Ctrl+click to type a value, right-click to reset to default.")
  local avail = ImGui.GetContentRegionAvail(ctx)
  if avail >= TWO_COL_MIN_W then
    label_w = math.floor(math.min(140, avail / 2 * 0.42))
    if ImGui.BeginTable(ctx, "##cols", 2, ImGui.TableFlags_SizingStretchSame | ImGui.TableFlags_BordersInnerV | ImGui.TableFlags_NoSavedSettings) then
      ImGui.TableNextColumn(ctx); draw_spec_sections(p)
      ImGui.TableNextColumn(ctx); draw_shape_sections(p)
      ImGui.EndTable(ctx)
    end
  else
    label_w = math.floor(math.min(150, avail * 0.42))
    draw_spec_sections(p)
    draw_shape_sections(p)
  end

  ImGui.Spacing(ctx)
  label_w = math.floor(math.min(150, avail * 0.3))
  if ImGui.CollapsingHeader(ctx, "Global settings (all presets)###global") then
    local o = S.specs.other
    if grid_begin("##g_glob") then
      grid_row("Percentile", "percentile");   o.percentile = clamp(slider("##percentile", o.percentile, 50, 100, "%.0f", "percentile"), 1, 100)
      grid_row("Max boost", "max_boost");     o.max_boost = clamp(slider("##max_boost", o.max_boost, 0, 36, "%.0f dB", "max_boost"), 0, 60)
      grid_row("Gate", "gate_db");            o.gate_db = clamp(slider("##gate_db", o.gate_db, -90, -20, "%.0f dB", "gate_db"), -120, 0)
      grid_row("Tolerance", "tolerance");     o.tolerance = clamp(slider("##tolerance", o.tolerance, 0, 3, "%.1f dB", "tolerance"), 0, 6)
      grid_row("LUFS-I dip above", "i_dip_above"); o.i_dip_above = clamp(slider("##i_dip_above", o.i_dip_above, 0, 12, "%.1f LU", "i_dip_above"), 0, 20)
      grid_row("Peak ceiling", "ceiling");    o.ceiling = clamp(slider("##ceiling", o.ceiling, -12, 0, "%.1f", "ceiling"), -60, 0)
      grid_row("Ramp", "ramp_ms");            o.ramp_ms = clamp(slider("##ramp_ms", o.ramp_ms, 0, 200, "%.0f ms", "ramp_ms"), 0, 1000)
      grid_row("Curve envelope", "curve_env"); o.curve_env = check("##curve", o.curve_env, "curve_env")
      grid_row("Max slope", "max_slope");     o.max_slope = clamp(slider("##max_slope", o.max_slope, 0.5, 10, "%.1f dB/10ms", "max_slope"), 0.1, 50)
      grid_row("Release", "release_mult");    o.release_mult = clamp(slider("##release_mult", o.release_mult, 1, 5, "x %.1f", "release_mult"), 1, 10)
      grid_row("Hysteresis", "hysteresis");   o.hysteresis = clamp(slider("##hysteresis", o.hysteresis, 0, 3, "%.1f dB", "hysteresis"), 0, 6)
      grid_row("Breaths", "breaths");         o.breaths = check("##breaths", o.breaths, "breaths")
      if o.breaths then
        grid_row("  Breath under", "breath_db"); o.breath_db = clamp(slider("##breath_db", o.breath_db, 6, 30, "%.0f dB", "breath_db"), 3, 60)
      end
      grid_row("Ride floor", "ride_floor_db"); o.ride_floor_db = clamp(slider("##ride_floor", o.ride_floor_db, 6, 40, "%.0f dB", "ride_floor_db"), 3, 60)
      grid_row("Hold tails", "hold_tails");   o.hold_tails = check("##holdtails", o.hold_tails, "hold_tails")
      if o.hold_tails then
        grid_row("  Word onset", "onset_db"); o.onset_db = clamp(slider("##onset_db", o.onset_db, -40, -6, "%.0f dB", "onset_db"), -60, 0)
      end
      grid_row("Peak dip max", "peak_max_db"); o.peak_max_db = clamp(slider("##peak_max_db", o.peak_max_db, 1, 12, "%.1f dB", "peak_max_db"), 0.5, 24)
      grid_row("Peak release", "peak_release_ms"); o.peak_release_ms = clamp(slider("##peak_release_ms", o.peak_release_ms, 5, 100, "%.0f ms", "peak_release_ms"), 1, 500)
      grid_row("Simplify", "simplify_db");    o.simplify_db = clamp(slider("##simplify_db", o.simplify_db, 0, 2, "%.2f dB", "simplify_db"), 0, 3)
      grid_row("Loudness keeps peak", "rms_keeps_peak"); o.rms_keeps_peak = check("##keeps", o.rms_keeps_peak, "rms_keeps_peak")
      grid_row("Mono as dual mono", "mono_dual"); o.mono_dual = check("##dual", o.mono_dual, "mono_dual")
      grid_row("QC markers", "qc_markers"); o.qc_markers = check("##qcmk", o.qc_markers, "qc_markers")
      grid_row("Detect muffled", "qc_muffled"); o.qc_muffled = check("##qcmuf", o.qc_muffled, "qc_muffled")
      if o.qc_muffled then
        grid_row("  Below category", "muffle_db"); o.muffle_db = clamp(slider("##mufdb", o.muffle_db, 2, 20, "%.0f dB", "muffle_db"), 0.5, 40)
        grid_row("  Or under", "muffle_abs"); o.muffle_abs = clamp(slider("##mufabs", o.muffle_abs, -70, -20, "%.0f dB", "muffle_abs"), -100, 0)
      end
      grid_row("Detect clipping", "qc_clipping"); o.qc_clipping = check("##qcclip", o.qc_clipping, "qc_clipping")
      if o.qc_clipping then
        grid_row("  Min flat tops", "clip_events"); o.clip_events = clamp(slider("##clipn", o.clip_events, 1, 20, "%d", "clip_events", nil, true), 1, 1000)
      end
      grid_row("Envelope QC", "qc_env"); o.qc_env = check("##qcenv", o.qc_env, "qc_env")
      if o.qc_env then
        grid_row("  Quiet parts under", "qc_low_db"); o.qc_low_db = clamp(slider("##qclow", o.qc_low_db, 10, 40, "%.0f dB", "qc_low_db"), 5, 60)
        grid_row("  Lifted above", "qc_lift_db"); o.qc_lift_db = clamp(slider("##qclift", o.qc_lift_db, 0.5, 12, "%.1f dB", "qc_lift_db"), 0, 30)
        grid_row("  Reshaped above", "qc_range_db"); o.qc_range_db = clamp(slider("##qcrange", o.qc_range_db, 2, 20, "%.1f dB", "qc_range_db"), 0, 40)
      end
      grid_row("Plan through the chain", "plan_chain"); o.plan_chain = check("##planchain", o.plan_chain, "plan_chain")
      grid_row("Measure via master", "dry_run"); o.dry_run = check("##dryrun", o.dry_run, "dry_run")
      if o.dry_run then
        grid_row("Max chain correction", "dry_max_corr"); o.dry_max_corr = clamp(slider("##drymax", o.dry_max_corr, 0, 24, "%.1f dB", "dry_max_corr"), 0, 48)
        grid_row("Chain limiting", "chain_drive"); o.chain_drive = clamp(slider("##drive", o.chain_drive, 0, 6, "%.1f dB", "chain_drive"), 0, 24)
      end
      ImGui.EndTable(ctx)
    end
  end
end

local function draw_preset_bar()
  label("Preset:", "preset"); ImGui.SameLine(ctx)
  local bw, sp = 62, 4
  local avail = ImGui.GetContentRegionAvail(ctx)
  ImGui.SetNextItemWidth(ctx, math.max(120, avail - 4 * (bw + sp)))
  if ImGui.BeginCombo(ctx, "##preset", S.set_name) then
    for _, n in ipairs(S.specs.order) do
      if ImGui.Selectable(ctx, n, S.set_name == n) then S.set_name = n; validate_selection(); save_ui_state() end
    end
    ImGui.EndCombo(ctx)
  end
  long_tip("preset")
  ImGui.SameLine(ctx, 0, sp)
  if ImGui.Button(ctx, "New", bw) then S.popup = "set_new"; S.edit_name = "New preset" end
  long_tip("preset")
  ImGui.SameLine(ctx, 0, sp)
  if ImGui.Button(ctx, "Copy", bw) then S.popup = "set_dup"; S.edit_name = S.set_name .. " copy" end
  long_tip("preset")
  ImGui.SameLine(ctx, 0, sp)
  if ImGui.Button(ctx, "Rename", bw) then S.popup = "set_rename"; S.edit_name = S.set_name end
  long_tip("preset")
  ImGui.SameLine(ctx, 0, sp)
  ImGui.BeginDisabled(ctx, #S.specs.order <= 1)
  if ImGui.Button(ctx, "Delete", bw) then S.popup = "set_delete" end
  ImGui.EndDisabled(ctx)
  long_tip("preset")
  ImGui.Spacing(ctx)
end

-- horizontal bar between the top and bottom parts, drag to resize
local function draw_splitter(h, h_min, h_max)
  local w = ImGui.GetContentRegionAvail(ctx)
  ImGui.InvisibleButton(ctx, "##split", math.max(1, w), 8)
  local active, hovered = ImGui.IsItemActive(ctx), ImGui.IsItemHovered(ctx)
  if active then
    local _, dy = ImGui.GetMouseDelta(ctx)
    S.top_h = clamp(h + dy, h_min, math.max(h_min, h_max))
  end
  if active or hovered then ImGui.SetMouseCursor(ctx, ImGui.MouseCursor_ResizeNS) end
  if ImGui.IsItemDeactivated(ctx) then reaper.SetExtState(EXT, "top_h", tostring(math.floor(S.top_h)), true) end
  local x1, y1 = ImGui.GetItemRectMin(ctx)
  local x2, y2 = ImGui.GetItemRectMax(ctx)
  local col = ImGui.GetColor(ctx, active and ImGui.Col_SeparatorActive or (hovered and ImGui.Col_SeparatorHovered or ImGui.Col_Separator))
  local my = math.floor((y1 + y2) / 2)
  ImGui.DrawList_AddRectFilled(ImGui.GetWindowDrawList(ctx), x1, my - 1, x2, my + 1, col)
end

-- vertical bar between the category list and the parameters, drag to resize
local function draw_vsplitter(h, w, w_min, w_max)
  ImGui.InvisibleButton(ctx, "##vsplit", 8, math.max(1, h))
  local active, hovered = ImGui.IsItemActive(ctx), ImGui.IsItemHovered(ctx)
  if active then
    local dx = ImGui.GetMouseDelta(ctx)
    S.left_w = clamp(w + dx, w_min, math.max(w_min, w_max))
  end
  if active or hovered then ImGui.SetMouseCursor(ctx, ImGui.MouseCursor_ResizeEW) end
  if ImGui.IsItemDeactivated(ctx) then reaper.SetExtState(EXT, "left_w", tostring(math.floor(S.left_w)), true) end
  local x1, y1 = ImGui.GetItemRectMin(ctx)
  local x2, y2 = ImGui.GetItemRectMax(ctx)
  local col = ImGui.GetColor(ctx, active and ImGui.Col_SeparatorActive or (hovered and ImGui.Col_SeparatorHovered or ImGui.Col_Separator))
  local mx = math.floor((x1 + x2) / 2)
  ImGui.DrawList_AddRectFilled(ImGui.GetWindowDrawList(ctx), mx - 1, y1, mx + 1, y2, col)
end

-- labels of the action column (the Level loudness label depends on the preset)
local function action_labels(p)
  local pl = p.peak_type == "true" and "Level True Peak" or "Level Peaks"
  local ll = "Level " .. type_info(LOUD_TYPES, p.loud_type).short
  if p.long_len > 0 and p.long_type ~= p.loud_type then ll = ll .. " / " .. type_info(LOUD_TYPES, p.long_type).short end
  if S.specs.other.rms_keeps_peak then ll = ll .. " + " .. type_info(PEAK_TYPES, p.peak_type).short end
  return pl, ll
end

-- width of the action column: the widest button label (or the Mode combo) + padding
local function actions_width()
  local pl, ll = action_labels(cur_params())
  local w = 0
  for _, t in ipairs({ pl, ll, "Auto Analyze (from name)", "Auto Level (from name)", "Mode: " .. (MODES[S.mode] or "") .. "    " }) do
    w = math.max(w, (ImGui.CalcTextSize(ctx, t)))
  end
  local fpx = ImGui.GetStyleVar(ctx, ImGui.StyleVar_FramePadding)
  local wpx = ImGui.GetStyleVar(ctx, ImGui.StyleVar_WindowPadding)
  return math.ceil(w + fpx * 2 + wpx * 2 + ImGui.GetStyleVar(ctx, ImGui.StyleVar_ScrollbarSize) + 8)
end

-- the action column at the right of the settings: mode, re-level and every button, stacked
local function draw_actions()
  ImGui.Text(ctx, "Mode:"); long_tip("mode"); ImGui.SameLine(ctx)
  ImGui.SetNextItemWidth(ctx, -1)
  if ImGui.BeginCombo(ctx, "##mode", MODES[S.mode]) then
    for i, m in ipairs(MODES) do
      if ImGui.Selectable(ctx, m, S.mode == i) then S.mode = i; save_ui_state() end
    end
    ImGui.EndCombo(ctx)
  end
  long_tip("mode")
  local rv, v = ImGui.Checkbox(ctx, "Re-level Items", S.relevel)
  long_tip("relevel")
  if rv then S.relevel = v; save_ui_state() end
  ImGui.BeginDisabled(ctx, not S.relevel)
  ImGui.Indent(ctx)
  local rv2, v2 = ImGui.Checkbox(ctx, "Out of spec only", S.relevel_oos)
  long_tip("relevel_oos")
  if rv2 then S.relevel_oos = v2; save_ui_state() end
  -- not saved, unticked again after each run: overwriting manual work is a decision for one run
  local rv3, v3 = ImGui.Checkbox(ctx, "Include hand-edited (next run)", S.incl_edited == true)
  if ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_AllowWhenDisabled) then
    ImGui.SetTooltip(ctx, "Items leveled by the tool and then adjusted by hand (item volume, take volume or volume envelope\n"
      .. "changed: 'EDITED' in the reports) are never re-leveled, so a new run doesn't undo your manual work.\n\n"
      .. "Tick to re-level them too in the next run (unticked again after it).\n"
      .. "For a few items: right-click their rows in the report > Allow re-level.")
  end
  if rv3 then S.incl_edited = v3 end
  ImGui.Unindent(ctx)
  ImGui.EndDisabled(ctx)

  local p = cur_params()
  local busy = S.job ~= nil
  local bw, bh = -1, 26
  local pl, ll = action_labels(p)
  ImGui.SeparatorText(ctx, "Analyze")
  ImGui.BeginDisabled(ctx, busy)
  if ImGui.Button(ctx, "Analyze Max", bw, bh) then start_job("analyze", "max") end
  long_tip("analyze_max")
  if ImGui.Button(ctx, "Analyze Full", bw, bh) then start_job("analyze", "full") end
  long_tip("analyze_full")
  if ImGui.Button(ctx, "Auto Analyze (from name)", bw, bh) then start_job("analyze", "auto") end
  long_tip("auto_analyze")
  ImGui.SeparatorText(ctx, "Level")
  if ImGui.Button(ctx, pl .. "###lvlpk", bw, bh) then start_job("level", "peak") end
  long_tip("level_peak")
  if ImGui.Button(ctx, ll .. "###lvlloud", bw, bh) then start_job("level", "loud") end
  long_tip("level_loud")
  if ImGui.Button(ctx, "Auto Level (from name)", bw, bh) then start_job("auto") end
  long_tip("auto")
  ImGui.SeparatorText(ctx, "Items")
  if ImGui.Button(ctx, "Filter Takes", bw, bh) then filter_takes() end
  long_tip("filter")
  if ImGui.Button(ctx, "Reset Items", bw, bh) then reset_selected_items() end
  long_tip("reset")
  ImGui.EndDisabled(ctx)
  ImGui.Spacing(ctx)
  ImGui.BeginDisabled(ctx, not busy)
  if ImGui.Button(ctx, "Cancel", bw, bh) then finish_job(true) end
  long_tip("cancel")
  ImGui.EndDisabled(ctx)
end

local function draw_controls()
  ImGui.SeparatorText(ctx, "Custom Search")
  long_tip("search")
  ImGui.SetNextItemWidth(ctx, -1)
  local ch, s = ImGui.InputText(ctx, "##search", S.search)
  long_tip("search")
  if ch then S.search = s end
  if ImGui.IsItemDeactivatedAfterEdit(ctx) then save_ui_state() end
end

-- top part: category list | settings | action column
local function draw_top()
  draw_preset_bar()
  local avail_w, avail_h = ImGui.GetContentRegionAvail(ctx)
  local sp = ImGui.GetStyleVar(ctx, ImGui.StyleVar_ItemSpacing)
  local aw = actions_width()
  local h_min, h_max = 120, avail_h - 140 -- keep room for the search field + a few result rows
  local h = clamp(S.top_h, h_min, math.max(h_min, h_max))
  local w_min, w_max = 120, avail_w - 260 - aw
  local lw = clamp(S.left_w or math.floor(avail_w * 0.3), w_min, math.max(w_min, w_max))
  draw_projection_list(lw, h)
  ImGui.SameLine(ctx, 0, 0)
  draw_vsplitter(h, lw, w_min, w_max)
  ImGui.SameLine(ctx, 0, 0)
  if ImGui.BeginChild(ctx, "##params", -(aw + sp), h, ImGui.ChildFlags_Border) then
    draw_params_panel()
    ImGui.EndChild(ctx)
  end
  ImGui.SameLine(ctx, 0, sp)
  if ImGui.BeginChild(ctx, "##actions", 0, h, ImGui.ChildFlags_Border) then
    draw_actions()
    ImGui.EndChild(ctx)
  end
  draw_splitter(h, h_min, h_max)
end

-- writes the result table (rows currently shown) to <project folder>/<project>_<kind>_<date>_<time>.csv
local function csv_field(s)
  s = tostring(s or "")
  if s:find('[,"\r\n]') then s = '"' .. s:gsub('"', '""') .. '"' end
  return s
end

local function export_csv(R)
  if not R or not R.cells then return end
  local _, proj_fn = reaper.EnumProjects(-1)
  local dir, base
  if proj_fn and proj_fn ~= "" then
    dir = proj_fn:match("^(.*)[\\/]") or reaper.GetProjectPath()
    base = (proj_fn:match("([^\\/]+)$") or "project"):gsub("%.[Rr][Pp][Pp]$", "")
  else
    dir, base = reaper.GetProjectPath(), "unsaved"
  end
  local kind = (R.kind == "level") and "Level" or "Analyze"
  if R.sub == "full" then kind = kind .. "Full" elseif R.auto then kind = "Auto" .. kind end
  local path = string.format("%s/%s_%s_%s.csv", dir, base:gsub('[<>:"/\\|%?%*]', "_"), kind, os.date("%Y-%m-%d_%H%M%S"))
  local f = io.open(path, "w")
  if not f then S.status = "CSV export failed: can't write " .. path; return end
  f:write("sep=,\n") -- tells Excel the separator whatever the system locale
  local head = { "Track", "Position" }
  for _, c in ipairs(R.cols) do head[#head + 1] = c end
  local out = {}
  for i, h in ipairs(head) do out[i] = csv_field(h) end
  f:write(table.concat(out, ","), "\n")
  local n = 0
  for idx, c in ipairs(R.cells) do
    if not (S.only_oos and not c.oos) then
      local it = R.rows[idx].item
      local trk, pos = "", ""
      if it and reaper.ValidatePtr2(0, it, "MediaItem*") then
        local tr = reaper.GetMediaItem_Track(it)
        if tr then _, trk = reaper.GetTrackName(tr) end
        pos = reaper.format_timestr_pos(reaper.GetMediaItemInfo_Value(it, "D_POSITION"), "", -1)
      end
      out = { csv_field(trk), csv_field(pos) }
      for i = 1, #R.cols do out[#out + 1] = csv_field(c[i] and c[i][1] or "") end
      f:write(table.concat(out, ","), "\n")
      n = n + 1
    end
  end
  f:close()
  S.status = string.format("%d rows exported to %s", n, path)
end

-- cheap fingerprint of the project's item selection, to notice changes made in the arrange view
local res_sel_sig
local function sel_signature()
  local n = reaper.CountSelectedMediaItems(0)
  if n == 0 then return "0" end
  return n .. ":" .. tostring(reaper.GetSelectedMediaItem(0, 0)) .. ":" .. tostring(reaper.GetSelectedMediaItem(0, n - 1))
end

local function draw_results()
  ImGui.Spacing(ctx)
  if S.job then
    local J = S.job
    local frac = (J.i - 1) / math.max(1, #J.items)
    local txt = string.format("%s  %d / %d", J.kind ~= "analyze" and "Leveling" or "Analyzing", J.i - 1, #J.items)
    if J.phase == "chain_render" then
      frac = (J.di - 1) / math.max(1, #J.dry_list)
      txt = string.format("Rendering through the chain  %d / %d", J.di - 1, #J.dry_list)
    elseif J.phase then
      frac = (J.di - 1) / math.max(1, #J.dry_list)
      txt = string.format("Measuring through the chain + master (dry run)%s  %d / %d",
        J.phase == "dry_correct" and string.format(", pass %d", math.min(J.pass, DRY_PASSES)) or "", J.di - 1, #J.dry_list)
    end
    ImGui.ProgressBar(ctx, frac, -1, 0, txt)
  elseif S.status ~= "" then
    ImGui.TextWrapped(ctx, S.status)
  end

  -- one report per family (Level / Analyze / Analyze Full): pick the one shown
  local nfam = 0
  for _, fam in ipairs(RES.fams) do if S.res_store and S.res_store[fam] then nfam = nfam + 1 end end
  if nfam > 1 then
    ImGui.AlignTextToFramePadding(ctx)
    ImGui.Text(ctx, "Report:")
    for _, fam in ipairs(RES.fams) do
      local F = S.res_store[fam]
      if F then
        ImGui.SameLine(ctx)
        if ImGui.RadioButton(ctx, string.format("%s (%d)##rv_%s", RES.label[fam], #F.rows, fam), S.res_view == fam) then
          RES.show(fam)
        end
      end
    end
    if ImGui.IsItemHovered(ctx) then
      ImGui.SetTooltip(ctx, "Each kind of run keeps its own report, saved with the project.\nA new run only updates the rows of the items it processed; the other rows are kept.")
    end
  end

  local R = S.results
  if not R or #R.rows == 0 then return end
  local prm = R.prm
  local pinfo = type_info(PEAK_TYPES, prm.peak_type)

  local rv
  rv, S.only_oos = ImGui.Checkbox(ctx, string.format("Out-of-spec only (%d)", R.n_oos or 0), S.only_oos or false)
  if ImGui.IsItemHovered(ctx) then
    ImGui.SetTooltip(ctx, "Shows only the items out of spec (LOUD / QUIET / PEAK OVER), the items with a recording issue (MUFFLED / CLIPPED) and the items whose name matches no category.\nClick a row to jump to its item, Ctrl+click to add / remove one, Shift+click to select a range.")
  end
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Clear QC markers") then
    reaper.Undo_BeginBlock()
    local n = clear_qc_markers(nil)
    reaper.Undo_EndBlock("DM Dialogue Leveler: clear QC markers", -1)
    S.status = string.format("%d QC markers removed.", n)
  end
  long_tip("qc_markers")
  ImGui.SameLine(ctx)
  ImGui.BeginDisabled(ctx, R.cells == nil)
  if ImGui.Button(ctx, "Export CSV") then export_csv(R) end
  ImGui.EndDisabled(ctx)
  if ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_AllowWhenDisabled) then
    ImGui.SetTooltip(ctx, "Writes the rows shown in the table to a CSV next to the project file\n(<project>_<Analyze|Level>_<date>_<time>.csv), with each item's track and position.\nWith 'Out-of-spec only' ticked, only those rows are exported.")
  end
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Clear results") then
    local fam = S.res_view
    S.res_store[fam] = nil
    save_results(fam, nil)
    local nxt
    for _, f in ipairs(RES.fams) do if S.res_store[f] then nxt = f; break end end
    RES.show(nxt)
    return
  end
  if ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, "Clears this report (" .. RES.label[S.res_view or "level"] .. ") only.") end
  ImGui.SameLine(ctx)
  local spec_txt = string.format("%s: %s %.1f / %s %.1f [%+.1f %+.1f]", R.proj, pinfo.short, prm.peak,
    type_info(LOUD_TYPES, prm.loud_type).short, prm.loud, prm.lo, prm.hi)
  if prm.long_len > 0 then
    spec_txt = spec_txt .. string.format(" | >=%.1fs %s %.1f", prm.long_len, type_info(LOUD_TYPES, prm.long_type).short, prm.long_target)
  end
  if R.auto and R.manual then
    spec_txt = "Auto + manual runs: each row uses its own settings (latest: " .. spec_txt .. ")"
  elseif R.auto then
    spec_txt = "Auto: category from each file name (preset " .. (R.set_name or "?") .. ")"
  end
  ImGui.TextDisabled(ctx, spec_txt)

  -- hand edits made in the arrange view: refresh the EDITED flags when the project changed (throttled)
  local sc, now = reaper.GetProjectStateChangeCount(0), reaper.time_precise()
  if R.edit_sc ~= sc and now - (R.edit_t or 0) > 0.5 then
    R.edit_sc, R.edit_t = sc, now
    local changed = false
    for _, r in ipairs(R.rows) do
      local e = ITAG.edited(r.item) or nil
      if e ~= r.edited then r.edited = e; changed = true end
    end
    if changed then R.cells = nil end
  end

  -- cell texts are built once per result set (also used to measure the column widths)
  if not R.cells then
    local ORANGE, RED, GREY = 0xFFA040FF, 0xFF6060FF, 0x999999FF
    local punit = pinfo.short .. " (" .. pinfo.unit .. ")"
    local function padded_tip(r)
      local lt = type_info(LOUD_TYPES, r.ltype)
      local win = (r.ltype == "lufs_s") and 3.0 or 0.4
      return string.format("This item (%.2f s) is shorter than the %s measurement window (%.1f s).\n"
        .. "The window is padded with silence, so the file reads about %.1f dB lower than it sounds "
        .. "and the target is often out of reach.\n\n"
        .. "For short files use LUFS-M, or the 'Long >= (s)' rule of the category (e.g. LUFS-M normally, LUFS-S from 3 s).",
        r.len or 0, lt.short, win, 10 * log10(math.max(1e-3, (r.len or win) / win)))
    end
    local function clamped_tip(r)
      local name = "Loudness"
      for _, t in ipairs(LOUD_TYPES) do if t.id == r.mtype then name = t.short end end
      for _, t in ipairs(PEAK_TYPES) do if t.id == r.mtype then name = t.short end end
      local post = ((r.sub or R.sub) == "peak") and r.postP or r.postL
      return string.format("Target not reached: %s %.1f instead of %.1f.\n"
        .. "Raising the gain further would push the peaks over the limit (%.1f %s), so the tool stopped there.\n\n"
        .. "The file is too peaky for this spec with gain only. Options: Envelope/Both mode with Ride to tame the peaks, "
        .. "a limiter in the chain, or check the measurement (see '(too short)' in the Metric column).%s",
        name, post or -200, r.target or 0, r.limit or 0, pinfo.unit,
        r.padded and "\n\nThis item IS padded: that's most likely the cause." or "")
    end
    local function metric_txt(r)
      local t = type_info(LOUD_TYPES, r.ltype).short
      if r.is_long then t = t .. " (long)" end
      local tip
      if r.dry then
        t = t .. " via master"
        tip = "Measured through the master: the track FX and the master chain are included, like the exported file."
      end
      if r.padded then
        t = t .. " (too short)"
        return t, ORANGE, padded_tip(r) .. (tip and "\n\n" .. tip or "")
      end
      return t, nil, tip
    end
    -- "Target" column: the row's loudness target and its accepted range, e.g. "-23 (-2/+3)"
    local function target_txt(r, p)
      local function n(v, sgn) return (string.format(sgn and "%+.1f" or "%.1f", v):gsub("%.0$", "")) end
      local _, tgt = effective_loud(p, r.len or 0)
      return string.format("%s (%s/%s)", n(tgt), n(p.lo, true), n(p.hi, true)), nil,
        string.format("Accepted range: %.1f to %.1f.", tgt + p.lo, tgt + p.hi)
    end
    if R.kind == "level" then
      if R.auto then
        R.cols = { "Take", "Category", "Pre Peak", "Pre Loud", "Item dB", "Dips", "Post Peak", "Post Loud", "Target", "Metric", "Status" }
      else
        R.cols = { "Take", "Pre " .. pinfo.short, "Pre Loud", "Item dB", "Dips", "Post " .. pinfo.short, "Post Loud", "Target", "Metric", "Status" }
      end
    elseif R.sub == "full" then
      R.cols = { "Take", "Peak", "TP", "RMS", "LUFS-M", "LUFS-S", "LUFS-I", "Len", "Loud vs target", "Status" }
    elseif R.auto then
      R.cols = { "Take", "Category", "Peak", "Loud", "Target", "Metric", "Peak vs limit", "Loud vs target", "Status" }
    else
      R.cols = { "Take", pinfo.short, "Loud", "Target", "Metric", "Peak vs limit", "Loud vs target", "Status" }
    end
    local full_hf = R.kind ~= "level" and R.sub == "full" and R.hf_on
    if full_hf then table.insert(R.cols, 8, "HF") end -- after LUFS-I
    if R.issues_on then R.cols[#R.cols + 1] = "Issues" end
    local function issues_tip(r)
      local t = {}
      if r.issues:find("MUFFLED") then
        t[#t + 1] = string.format("MUFFLED: energy above 5 kHz is %s%s.\n"
          .. "Thresholds: %.0f dB below the category median, or under %.0f dB.\n"
          .. "Dull / band-limited / over-cleaned file: check it by ear.",
          r.hf <= -100 and "absent (band-limited source)" or string.format("%.1f dB of the total", r.hf),
          r.hf_med and string.format(" (median of the category in this run: %.1f dB)", r.hf_med) or "",
          S.specs.other.muffle_db, S.specs.other.muffle_abs)
      end
      if r.issues:find("CLIPPED") then
        t[#t + 1] = string.format("CLIPPED: %d flat tops (runs of identical samples at the file's peak).\n"
          .. "Clipped at recording (maybe normalized afterwards). De-clip it (RX De-clip) or ask for a retake.", r.clips or 0)
      end
      if r.issues:find("LIFTED") then
        t[#t + 1] = string.format("LIFTED: the quiet parts (more than %.0f dB under the speech: breaths, air, word endings) "
          .. "get %+.1f dB more gain than the speech (limit %.1f dB).\n"
          .. "The level is in spec but the leveling brought up what should stay quiet: listen to it, try Ride / Hold tails settings.",
          math.abs(S.specs.other.qc_low_db), r.qlift or 0, S.specs.other.qc_lift_db)
      end
      if r.issues:find("RESHAPED") then
        t[#t + 1] = string.format("RESHAPED: the envelope moves the speech itself by %.1f dB (10th-90th percentile of its gain, limit %.1f dB).\n"
          .. "The level is in spec but the performance's own dynamics were changed a lot: listen to it.",
          r.qrange or 0, S.specs.other.qc_range_db)
      end
      if r.issues:find("LIFTED") or r.issues:find("RESHAPED") then
        t[#t + 1] = "Checked by ear and fine? Right-click the row > Approve envelope QC: it is no longer flagged until the item is leveled again."
      end
      return table.concat(t, "\n\n")
    end
    R.cells = {}
    R.hcap = nil -- row heights to recompute
    for _, r in ipairs(R.rows) do
      local c = { { r.name ~= "" and r.name or "(unnamed)" } }
      local function add(txt, col, tip) c[#c + 1] = { txt, col, tip } end
      if R.auto then
        if r.cat then
          add(r.cat, r.tie and ORANGE or nil, r.tie and "This name also matches another category just as specific: the first one in the list was used. Make the Name match terms more precise." or nil)
        else
          add("-", GREY)
        end
      end
      if R.kind == "level" then
        if r.skip then
          c.oos = r.nocat
          add(r.skip, GREY)
          for _ = #c + 1, #R.cols do add("") end
        else
          local ctip = r.clamped and clamped_tip(r) or nil
          local qp = r.cprm or r.prm or prm -- the row's own settings (its run, its category)
          local pover = r.postP > (r.peak_spec or qp.peak) + 0.05
          add(fmt_db(r.preP)); add(fmt_db(r.preL))
          add(fmt_delta(r.gain), r.clamped and ORANGE or nil, ctip)
          add(tostring(r.dips) .. ((r.smooth_n or 0) > 0 and string.format(" +%d pk", r.smooth_n) or ""), nil,
            (r.smooth_n or 0) > 0 and string.format("%d level move(s) + %d short peak dip(s) (peak limit and peak smoothing).", r.dips, r.smooth_n) or nil)
          add(fmt_db(r.postP), pover and ORANGE or nil,
            pover and string.format("Estimated peak after leveling is over the spec (%.1f %s). Run Analyze to check the real value.",
              r.peak_spec or qp.peak, type_info(PEAK_TYPES, qp.peak_type).unit) or nil)
          add(fmt_db(r.postL), r.clamped and ORANGE or nil, ctip)
          add(target_txt(r, qp))
          add(metric_txt(r))
          -- status from the final values (through the master when measured there), like Analyze
          local q = { peak = r.postP, loud = r.postL, len = r.len, prm = qp }
          local st, scol = row_status(q, qp)
          local stip
          if st == "PEAK OVER" then
            stip = string.format("Peak %.1f is over the spec %.1f.", r.postP, qp.peak)
          elseif st == "LOUD" or st == "QUIET" then
            stip = string.format("Loudness %.1f is outside the accepted range %.1f to %.1f (target %.1f %+.1f / %+.1f).",
              r.postL, q.target + qp.lo, q.target + qp.hi, q.target, qp.lo, qp.hi)
          end
          if stip and r.cat then stip = stip .. "\n\nCategory (from the file name): " .. r.cat .. ", with its own target and range." end
          if not r.dry then stip = (stip and stip .. "\n\n" or "") .. "Estimated by the tool (item level). Run Analyze to check." end
          if r.trace then stip = (stip and stip .. "\n\n" or "") .. "Correction through the chain:\n" .. table.concat(r.trace, "\n") end
          c.oos = st == "LOUD" or st == "QUIET" or st == "PEAK OVER"
          add(st, scol, stip)
        end
      elseif r.skip then
        c.oos = r.nocat
        add(r.skip, GREY)
        for _ = #c + 1, #R.cols do add("") end
      else
        local prm = r.prm or prm -- Auto Analyze: the row's own category
        local pinfo = type_info(PEAK_TYPES, prm.peak_type)
        local st, scol = row_status(r, prm)
        c.oos = st == "LOUD" or st == "QUIET" or st == "PEAK OVER"
        local dl = (r.loud and r.target and r.loud > -150) and (r.loud - r.target) or nil
        local stip
        if st == "PEAK OVER" then
          stip = string.format("%s %.1f is over the spec %.1f %s.", pinfo.short, r.peak, prm.peak, pinfo.unit)
        elseif st == "LOUD" or st == "QUIET" then
          stip = string.format("Loudness %.1f is outside the accepted range %.1f to %.1f (target %.1f %+.1f / %+.1f).",
            r.loud, r.target + prm.lo, r.target + prm.hi, r.target, prm.lo, prm.hi)
        end
        if stip and r.cat then stip = stip .. "\n\nCategory (from the file name): " .. r.cat .. ", with its own target and range." end
        if r.padded then stip = (stip and stip .. "\n\n" or "") .. padded_tip(r) end
        if R.sub == "full" then
          local M = r.M
          add(fmt_db(M.pk), prm.peak_type == "sample" and M.pk > prm.peak + 0.05 and RED or nil)
          add(fmt_db(M.tp), prm.peak_type == "true" and M.tp > prm.peak + 0.05 and RED or nil)
          add(fmt_db(M.rms)); add(fmt_db(M.lufs_m)); add(fmt_db(M.lufs_s)); add(fmt_db(M.lufs_i))
          if full_hf then
            add(r.hf and (r.hf <= -100 and "none" or string.format("%.1f", r.hf)) or "-",
              r.issues and r.issues:find("MUFFLED") and ISSUE_COLOR or nil,
              "Energy above 5 kHz vs total energy (dB), active parts only. Low = dull / muffled.")
          end
          add(string.format("%.2fs", r.len))
          add(fmt_delta(dl))
          add(st .. (r.padded and " (too short)" or "") .. (r.leveled and "  *" or ""), scol, stip)
        else
          add(fmt_db(r.peak)); add(fmt_db(r.loud))
          add(target_txt(r, prm))
          add(metric_txt(r))
          add(fmt_delta(r.peak - prm.peak)); add(fmt_delta(dl))
          add(st .. (r.leveled and "  *" or ""), scol, stip)
        end
      end
      if R.issues_on and not r.skip then
        -- approved envelope (LIFTED / RESHAPED checked by the user): a note instead of the flag
        local ok_txt = r.approved and "Approved by user" or nil
        local ok_tip = r.approved and string.format("Envelope QC (LIFTED / RESHAPED) checked and approved by the user on %s.\n"
          .. "Flagged again after the next leveling of this item, or right-click the row > Clear approval.", r.approved) or nil
        if r.issues then
          add(issues_detail(r) .. (ok_txt and (" + " .. ok_txt) or ""), ISSUE_COLOR,
            issues_tip(r) .. (ok_tip and ("\n\n" .. ok_tip) or ""))
        else
          add(ok_txt or "", ok_txt and 0x70C070FF or nil, ok_tip)
        end
        if r.issues then c.oos = true end
      end
      -- leveled by the tool then adjusted by hand: protected from the next runs
      if r.edited then
        for i, name in ipairs(R.cols) do
          if name == "Status" and c[i] then
            c[i][1] = c[i][1] .. "  EDITED"
            c[i][3] = (c[i][3] and (c[i][3] .. "\n\n") or "") .. "EDITED: adjusted by hand after its leveling (item volume, take volume or "
              .. "volume envelope). Not re-leveled by the next runs unless you decide it: 'Include hand-edited' or "
              .. "right-click > Allow re-level.\nThe values in this report are the ones of the last leveling / analysis: run Analyze to re-check."
          end
        end
      end
      R.cells[#R.cells + 1] = c
    end
    R.n_oos = 0
    for _, c in ipairs(R.cells) do if c.oos then R.n_oos = R.n_oos + 1 end end
    -- minimum width of each column = its widest content
    local padx = ImGui.GetStyleVar(ctx, ImGui.StyleVar_CellPadding)
    R.req = {}
    for i, name in ipairs(R.cols) do R.req[i] = ImGui.CalcTextSize(ctx, name) end
    for _, c in ipairs(R.cells) do
      for i = 1, #R.cols do
        local w = c[i] and c[i][1] ~= "" and ImGui.CalcTextSize(ctx, c[i][1]) or 0
        if w > R.req[i] then R.req[i] = w end
      end
    end
    for i = 1, #R.cols do R.req[i] = math.ceil(R.req[i] + 2) end -- content width (ImGui adds the cell padding)
  end

  -- every column at least its content, the free space shared evenly; horizontal scroll if it doesn't fit
  local avail_w, avail_h = ImGui.GetContentRegionAvail(ctx)
  local ncol = #R.cols
  local padx, pady = ImGui.GetStyleVar(ctx, ImGui.StyleVar_CellPadding)
  local total = 0
  for i = 1, ncol do total = total + R.req[i] end
  -- vertical scrollbar only takes room when the rows don't fit
  local row_h = ImGui.GetTextLineHeight(ctx) + pady * 2
  local nshown = S.only_oos and (R.n_oos or 0) or #R.cells
  local vbar = ((nshown + 1) * row_h + 4 > avail_h) and ImGui.GetStyleVar(ctx, ImGui.StyleVar_ScrollbarSize) or 0
  -- per column: cell padding on both sides + 1 px border; +2 for the outer borders
  local fixed = ncol * (padx * 2 + 1) + 2
  local free = avail_w - vbar - fixed - total
  local add_w = free >= 0 and math.floor(free / ncol) or 0
  -- too wide: cap the widest columns so the table fits the frame, their text wraps onto more lines
  -- (rows get taller, so count the vertical scrollbar in); horizontal scroll only if even that can't fit
  local cap, scroll_x = nil, false
  if free < 0 then
    vbar = ImGui.GetStyleVar(ctx, ImGui.StyleVar_ScrollbarSize)
    local room = avail_w - vbar - fixed
    local sorted = {}
    for i = 1, ncol do sorted[i] = R.req[i] end
    table.sort(sorted)
    local left = room
    for k = 1, ncol do
      local share = left / (ncol - k + 1)
      if sorted[k] > share then cap = math.floor(share); break end
      left = left - sorted[k]
    end
    local min_w = math.ceil(ImGui.CalcTextSize(ctx, "-00.0 dB") + 2)
    if cap and cap < min_w then cap = min_w; scroll_x = true end
  end
  local function col_w(i) return (cap and math.min(R.req[i], cap) or R.req[i]) + add_w end
  -- row heights with the wrapped columns (recomputed only when the cap changes)
  local line_h = ImGui.GetTextLineHeight(ctx)
  if R.hcap ~= (cap or 0) then
    R.hcap = cap or 0
    for _, c in ipairs(R.cells) do
      local h = line_h
      if cap then
        for i = 1, ncol do
          if R.req[i] > cap and c[i] and c[i][1] ~= "" then
            local _, th = ImGui.CalcTextSize(ctx, c[i][1], nil, nil, false, col_w(i))
            if th > h then h = th end
          end
        end
      end
      c.h = h
    end
  end

  local flags = ImGui.TableFlags_Borders | ImGui.TableFlags_RowBg | ImGui.TableFlags_ScrollY
              | ImGui.TableFlags_SizingFixedFit | ImGui.TableFlags_NoSavedSettings
  if scroll_x then flags = flags | ImGui.TableFlags_ScrollX end -- only when even wrapping can't fit
  -- the id changes with the widths so ImGui applies the new ones (it only reads them when a table is created)
  if ImGui.BeginTable(ctx, string.format("##res%d_%d_%d", R.id or 0, add_w, cap or 0), ncol, flags, 0, 0) then
    ImGui.TableSetupScrollFreeze(ctx, 1, 1)
    for i, c in ipairs(R.cols) do
      ImGui.TableSetupColumn(ctx, c, ImGui.TableColumnFlags_WidthFixed, col_w(i))
    end
    ImGui.TableHeadersRow(ctx)
    -- rows follow the project's item selection: a row is highlighted while its item is selected,
    -- and a selection made in the arrange view scrolls the table to the first selected row
    local sig = sel_signature()
    local scroll_pending = sig ~= res_sel_sig
    res_sel_sig = sig
    local ctx_menu = false
    for idx, c in ipairs(R.cells) do
      if S.only_oos and not c.oos then goto next_row end
      ImGui.TableNextRow(ctx)
      ImGui.TableNextColumn(ctx)
      local it = R.rows[idx].item
      local sel = it ~= nil and reaper.ValidatePtr2(0, it, "MediaItem*") and reaper.IsMediaItemSelected(it)
      -- the selectable spans the whole (possibly multi-line) row, the name is drawn over it so it can wrap
      local x0, y0 = ImGui.GetCursorScreenPos(ctx)
      local clicked = ImGui.Selectable(ctx, "##r" .. idx, sel, ImGui.SelectableFlags_SpanAllColumns, 0, c.h or line_h)
      -- right-click: menu on the selected items (a row outside the selection becomes the selection)
      if ImGui.IsItemClicked(ctx, ImGui.MouseButton_Right) then
        if not sel then focus_item(it); res_sel_sig = sel_signature() end
        ctx_menu = true
      end
      -- (no cursor restore after the text: the selectable already sized the row, and moving the
      -- cursor without submitting an item trips ImGui's boundary check)
      ImGui.SetCursorScreenPos(ctx, x0, y0)
      ImGui.PushTextWrapPos(ctx, 0)
      ImGui.Text(ctx, c[1][1])
      ImGui.PopTextWrapPos(ctx)
      if clicked then
        local mods = ImGui.GetKeyMods(ctx)
        local ctrl, shift = (mods & ImGui.Mod_Ctrl) ~= 0, (mods & ImGui.Mod_Shift) ~= 0
        local a = S.res_anchor
        if shift and a and reaper.ValidatePtr2(0, a, "MediaItem*") and it and reaper.ValidatePtr2(0, it, "MediaItem*") then
          -- Shift+click: the rows shown from the anchor (last plain / Ctrl click) to this one;
          -- Ctrl+Shift adds them to the selection, Shift alone replaces it
          local shown, pa, pb = {}, nil, nil
          for j, cj in ipairs(R.cells) do
            local ij = R.rows[j].item
            if (not S.only_oos or cj.oos) and ij and reaper.ValidatePtr2(0, ij, "MediaItem*") then
              shown[#shown + 1] = ij
              if ij == a then pa = #shown end
              if ij == it then pb = #shown end
            end
          end
          local range = {}
          if pa and pb then
            for k = math.min(pa, pb), math.max(pa, pb) do range[#range + 1] = shown[k] end
          else
            range[1] = it -- anchor hidden by the filter: just this row
          end
          if not ctrl then select_only(range)
          else for _, ij in ipairs(range) do reaper.SetMediaItemSelected(ij, true) end end
          reaper.UpdateArrange()
        elseif ctrl then
          -- Ctrl+click: add / remove this item from the selection
          if it and reaper.ValidatePtr2(0, it, "MediaItem*") then
            reaper.SetMediaItemSelected(it, not sel); reaper.UpdateArrange()
          end
          S.res_anchor = it
        else
          focus_item(it)
          S.res_anchor = it
        end
        res_sel_sig = sel_signature() -- our own click: don't scroll
        scroll_pending = false
      end
      if sel and scroll_pending then ImGui.SetScrollHereY(ctx, 0.5); scroll_pending = false end
      for i = 2, ncol do
        ImGui.TableNextColumn(ctx)
        local cell = c[i]
        if cell and cell[1] ~= "" then
          ImGui.PushTextWrapPos(ctx, 0) -- capped columns wrap inside their cell
          if cell[2] then ImGui.TextColored(ctx, cell[2], cell[1]) else ImGui.Text(ctx, cell[1]) end
          ImGui.PopTextWrapPos(ctx)
          if cell[3] and ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_DelayShort | ImGui.HoveredFlags_AllowWhenOverlappedByItem) then
            if ImGui.BeginTooltip(ctx) then
              ImGui.PushTextWrapPos(ctx, ImGui.GetFontSize(ctx) * 30)
              ImGui.Text(ctx, cell[3])
              ImGui.PopTextWrapPos(ctx)
              ImGui.EndTooltip(ctx)
            end
          end
        end
      end
      ::next_row::
    end
    ImGui.EndTable(ctx)
    if ctx_menu then ImGui.OpenPopup(ctx, "##resctx") end
  end
  -- right-click menu: envelope QC approval of the selected items (batch)
  if ImGui.BeginPopup(ctx, "##resctx") then
    local flagged, approved, edited = {}, {}, {}
    for _, r in ipairs(R.rows) do
      local it = r.item
      if it and reaper.ValidatePtr2(0, it, "MediaItem*") and reaper.IsMediaItemSelected(it) then
        if r.issues and (r.issues:find("LIFTED") or r.issues:find("RESHAPED")) then flagged[#flagged + 1] = it end
        if ITAG.get(it) then approved[#approved + 1] = it end
        if r.edited then edited[#edited + 1] = it end
      end
    end
    if ImGui.MenuItem(ctx, string.format("Allow re-level - %d hand-edited item%s", #edited, #edited == 1 and "" or "s"),
                      nil, false, #edited > 0) then
      reaper.Undo_BeginBlock()
      for _, it in ipairs(edited) do ITAG.stamp(it) end -- their state now counts as the tool's
      reaper.Undo_EndBlock(SCRIPT_NAME .. ": allow re-level of hand-edited items", -1)
      reaper.MarkProjectDirty(0)
      R.edit_sc = nil -- refresh the EDITED flags
      S.status = string.format("%d hand-edited items will be re-leveled by the next run (unless edited again).", #edited)
    end
    if ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_AllowWhenDisabled) then
      ImGui.SetTooltip(ctx, "These items were adjusted by hand after their leveling, so the runs leave them alone.\n"
        .. "Allow re-level: the next Level / Auto run levels them again like the others.")
    end
    ImGui.Separator(ctx)
    if ImGui.MenuItem(ctx, string.format("Approve envelope QC (LIFTED / RESHAPED) - %d item%s", #flagged, #flagged == 1 and "" or "s"),
                      nil, false, #flagged > 0) then
      local n = ITAG.apply(flagged, true)
      S.status = string.format("Envelope QC approved on %d items: no longer flagged until they are leveled again.", n)
    end
    if ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_AllowWhenDisabled) then
      ImGui.SetTooltip(ctx, "You listened to these items and the leveling is fine: LIFTED / RESHAPED is replaced by 'Approved by user'\n"
        .. "(also in the QC markers and the out-of-spec filter) until the item is leveled again.")
    end
    if ImGui.MenuItem(ctx, string.format("Clear approval - %d item%s", #approved, #approved == 1 and "" or "s"),
                      nil, false, #approved > 0) then
      local n = ITAG.apply(approved, false)
      S.status = string.format("Approval cleared on %d items: LIFTED / RESHAPED is flagged again.", n)
    end
    ImGui.EndPopup(ctx)
  end
end

local function loop()
  step_job()
  -- results of the project in front (also after switching project tabs)
  if not S.job then
    local proj = reaper.EnumProjects(-1)
    if proj ~= S.res_proj then S.res_proj = proj; S.results = load_results() end
  end

  if S.dock_req ~= nil then
    ImGui.SetNextWindowDockID(ctx, S.dock_req and -1 or 0)
    S.dock_req = nil
  end
  ImGui.SetNextWindowSize(ctx, 600, 880, ImGui.Cond_FirstUseEver)
  local visible, open = ImGui.Begin(ctx, SCRIPT_NAME .. " v" .. VERSION .. "###DMDL", true, ImGui.WindowFlags_MenuBar)
  if visible then
    draw_menu()
    if spec_error then
      ImGui.PushTextWrapPos(ctx, 0)
      ImGui.TextColored(ctx, 0xFF6060FF, spec_error)
      ImGui.PopTextWrapPos(ctx)
    elseif spec_warn then
      ImGui.TextColored(ctx, 0xFFA040FF, "Spec file loaded with warnings (hover for details)")
      if ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, spec_warn) end
      ImGui.SameLine(ctx)
      if ImGui.SmallButton(ctx, "OK##warn") then spec_warn = nil end
    end
    draw_top()
    draw_controls()
    draw_results()
    draw_popups()
    -- save pending changes once nothing is being edited (slider drags save on release)
    if specs_dirty and not ImGui.IsAnyItemActive(ctx) then flush_specs() end
    ImGui.End(ctx)
  end

  if open then
    reaper.defer(loop)
  else
    if S.job then finish_job(true) end
  end
end

reaper.atexit(function()
  flush_specs()
  save_ui_state()
end)

reaper.defer(loop)
