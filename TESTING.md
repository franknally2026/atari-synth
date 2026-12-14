# Testing — atari-synth

Everything in this project is verified automatically, without real hardware and
without a human listener. This document describes **what** is tested, **how**
each layer works, **what tooling is available**, and how to extend it.

---

## The big picture

There are four verification layers (plus a CI workflow that runs layers 1 and
4 — see "Continuous integration" below):

| Layer | Tool | When | Needs emulator? | Checks |
|---|---|---|---|---|
| 1. Memory-map sanity | `tools/memcheck.py` | every build (wired into `build.sh`) | no | the binary can't corrupt itself at runtime |
| 2. Behavioural harness (legacy, unmaintained) | `tools/verify_synth.py` | historical only | yes (headless) | 103 register/RAM/UI checks across 26 sections |
| 3. Acoustic + timeline framework | `tools/synthtest/` | on demand / before commit | yes (headless) | 206 scenarios: real PCM sound analysis + frame-by-frame trajectories |
| 4. Offline simulation | `tools/offline/check.py` | after every build (`./build.sh check`, ~10 s) | **no** | 95 checks of the shipping `synth.xex` on a built-in 6502 interpreter: order of POKEY writes inside a frame, true boot state, one check per recent feature (incl. the paddle knob), input fuzz with per-frame invariants |

Plus one utility:

* `tools/shot.py` — boots `synth.xex` headless and writes a single screenshot
  (`tools/shot.py [out.png]`, default `shots/gr8_test.png`). Handy for a quick
  visual look at the UI without running any tests.

All emulator-based layers drive **AltirraSDL** headless over **AltirraBridge**
(JSON-IPC): they launch `AltirraSDL --bridge --headless`, read the bridge token
file from the emulator log, boot the synth, then poke/peek RAM, inject input,
step frames, take screenshots and record audio. No window ever opens; everything
works in CI.

**Which binary gets booted.** The shipping `synth.xex` runs with **all POKEY
IRQs off** (`IRQEN`/`POKMSK` = 0 — required on real hardware, where the OS
keyboard IRQ caused periodic clicks and a keyboard that stopped responding). But
AltirraSDL's cooked-key bridge only releases an injected key to `KBCODE` while
the keyboard IRQ is enabled (`IRQEN` bit 6). So `tools/synthtest` assembles its
own test binary, **`synth_emu.xex` + `synth_emu.lst`**, with
`mads synth.asm -d:EMU_KBD_IRQ=1` (keyboard IRQ on) and boots that. (`synth.asm`
includes the rest of the source from `src/*.asm`.) Its code
layout is identical to the shipping build apart from that one immediate operand,
and the matching listing keeps label addresses in sync. Both files are
gitignored build products; **never ship `synth_emu.xex`** (the keyboard IRQ
dead-keys real hardware). `tools/shot.py` and the legacy `tools/verify_synth.py`
still boot the shipping `synth.xex`.

### Prerequisites

* `mads` on PATH (to build `synth.xex` + `synth.lst`).
* The AltirraSDL fork built at `~/AltirraSDL/build/linux-release/` with the
  bridge enabled. The Python SDK is used straight from the repo
  (`~/AltirraSDL/src/AltirraSDL/AltirraBridge/sdk/python`); nothing to install.
* Python 3 with `numpy` (the DSP layer; `scipy` not required).
* For the acoustic scenarios: an AltirraSDL build that includes the
  `AUDIO_RECORD` bridge command (see "The emulator side" below). Without it the
  framework still runs — PCM scenarios are *skipped and reported*, not failed.
* `tools/synthtest` assembles `synth_emu.xex`/`synth_emu.lst` from `synth.asm`
  itself at the start of every run (so its label addresses always match the
  booted code). Still run `./build.sh` for the memcheck (layer 1) and for
  anything that boots the shipping `synth.xex` (`tools/shot.py`).

### Quick reference — running everything

Run from the repo root:

```sh
./build.sh                                 # assemble + memcheck (layer 1)
./build.sh check                           # ... + the offline check (layer 4, ~10 s)
python3 -m tools.synthtest.run             # layer 3: all scenarios (~11 min with audio)
python3 -m tools.synthtest.run sequencer   # only groups matching "sequencer"
python3 -m tools.synthtest.run --no-audio  # skip PCM capture (timeline only)
tools/shot.py                              # one screenshot of the booted UI
python3 tools/verify_synth.py              # layer 2: legacy, unmaintained (see below)
```

All test entry points exit non-zero on any failure (CI-friendly). Outputs land
in `shots/` (screenshots, `emu.log`) and `shots/audio/` (captured WAVs). Both
`shots/` and `synth.lst` are generated and **ignored by git**; only the release
binary `synth.xex` is tracked.

---

## Layer 1 — `tools/memcheck.py` (build-time memory-map sanity)

Runs inside `build.sh` after assembly; **fails the build** on any problem. It
needs no emulator: it parses the load segments out of `synth.xex` and the
label/EQU addresses out of `synth.lst`, so it tracks the build automatically.

It exists because this class of bug bit the project more than once (growing
descriptor tables silently clobbered the parameter tables via the `linetab`
scratch area and froze the synth). It checks:

1. **No loaded segment sits inside a runtime-write region** — the regions the
   program overwrites after load: the 8 KB framebuffer (`clear_fb` zeroes
   `FB1..FB1+$1FFF`), the two 192-byte `linetab_lo/hi` tables, the preset bank
   (4 × 21 bytes at `$6180`) and the PM graphics area.
2. **Runtime-write regions don't overlap each other.**
3. **Loaded XEX segments don't overlap each other.**
4. **The ANTIC display list stays within one 1 KB block** (ANTIC's DL counter
   is 10-bit; crossing the boundary wraps it and corrupts the screen).
5. **Packed RAM variables don't overrun their neighbours** in zero page /
   page 6 — multi-byte arrays (`voice_*[4]`, `seq_notes[16]`,
   `prev_disp[NPARAM]`, ZP pointers…) are checked against the next symbol.
   When you add a new array, add its size to the `SIZES` dict in `memcheck.py`.

It always prints the resulting memory map (loaded ranges, runtime regions,
dlist block) so you can eyeball the layout even on success. The build currently
has five loaded segments: the run address, main code + tables at `$2000`, the
display list / text / pitch tables at `$3C00`, the high segment at `$6200` and
the feature segment at `$7000`.

---

## Layer 2 — `tools/verify_synth.py` (legacy behavioural harness)

The original single-file harness: boots the synth once and runs **26 numbered
sections / 103 checks**, printing `PASS`/`FAIL` per check and exiting non-zero
on any failure. It reads POKEY's *write-register state* via the bridge's
`pokey()` snapshot and the program's own work variables in RAM, and inspects
the GR.8 framebuffer for UI checks. Screenshots of each stage land in `shots/`.

Coverage (section numbers as printed):

| # | What |
|---|---|
| 1 | boot defaults (curparam/wave/volume/octave/note) + true silence at rest |
| 2 | cooked-key notes → correct AUDF/AUDC on the allocated channel; note-name glyph renders |
| 3–5 | joystick param navigation; VOLUME adjust + clamp 0..15 |
| 6–7 | WAVEFORM cycling; CLOCK 3-mode → AUDCTL `$00`/`$01`/`$78` + clamp |
| 8 | round-robin voice allocation incl. wrap (5th note → voice 0) |
| 9 | 4 voices on 4 channels simultaneously (true polyphony at the register level) |
| 10, 12–14 | ADSR: onset enters ATTACK from 0; attack→peak→sustain hold; release monotonic to idle; release rate law |
| 11 | ADSR param adjust + clamp via joystick (table-driven) |
| 15 | GR.8 UI plumbing: SDLSTL→dlist, dlist within 1 KB, SDMCTL, colours, linetab 4K split, keyboard/title pixels, dynamic redraw of value cell + knob pointer |
| 16 | WAVEFORM selector box + CLOCK toggle glyphs track state |
| 17–18 | LFO clamp + AUDF vibrato wobble; DETUNE clamp + per-voice spread `+0/+3/+6/+9` |
| 19 | octave sign/digit text rendering (`+2`, `-2`, ` 0`) |
| 20 | arpeggiator clamp + chord cycling 24/28/31/36 |
| 21 | OPTION console key = sustain pedal |
| 22 | 16-bit mode register layout (joined pair `$3C/$0D`, output on the high channel, AUDCTL `$78`) |
| 23 | 2-page panel switch + label redraw |
| 24 | step sequencer: transport, playback, audibility, record, write head + arrow, step entry, loop length, wrap |
| 25 | per-voice VU meters track envelope levels pixel-exactly |
| 26 | real-time recording: lead-in, held note → one strike + ties, rests preserved, playback pitch fidelity, tie sustains without re-attack |

**Status: legacy, not maintained.** All coverage now lives in
`tools/synthtest/` (layer 3), which migrated these checks onto a reusable
framework and added the two things this file can't do: whole-trajectory
assertions and real audio analysis. Expect failures if you run it: it boots the
**shipping** `synth.xex` (keyboard IRQ off), so its cooked-key checks can't
inject keys; it predates the 3-page UI reorg (section 23 checks the old 2-page
layout); and several sections encode engine behaviour that has since changed
(e.g. section 17–18's fixed per-voice detune spread — DETUNE is now a unison
pair; the old LFO/attack timings). Kept only as a historical reference.

---

## Layer 3 — `tools/synthtest/` (acoustic + timeline framework)

The main test framework. Born from a bug the register peeks missed: a
sequencer step *looked* fine (AUDF/AUDC correct at the sampled instant) but the
envelope collapsed to near-silence one frame after attack. The framework
therefore verifies the synth **by what it sounds like and by its whole
trajectory**, not by single-instant register snapshots.

### Two verification modes

1. **Acoustic (PCM + DSP).** The `AUDIO_RECORD` bridge command taps POKEY's
   mixed output into a 44.1 kHz mono 16-bit WAV — works headless. The DSP layer
   then measures: fundamental pitch (Hz, sub-sample autocorrelation), framewise
   pitch tracks, spectra and timbre descriptors, RMS/ADSR envelopes, vibrato
   rate/depth, detune beat frequency, note onsets/rhythm, and true silence.
   This is the only way to verify things registers cannot express — e.g. the
   real output frequency in 16-bit mode, that the four waveforms are genuinely
   distinct timbres, or that the displayed note name equals the note you hear.

2. **Timeline (deterministic).** `Synth.timeline(frames)` samples POKEY
   registers + per-voice envelope levels/phases **every frame** and the
   scenarios assert on the whole trajectory: "a held note's level never
   collapses after onset", "the envelope steps exactly every (rate+1) frames",
   "AUDF glides monotonically through intermediates". Fast, exact, and needs no
   audio support in the emulator.

### Architecture

```
tools/synthtest/
├── run.py        entry point + filtering + summary  (python3 -m tools.synthtest.run)
├── harness.py    Synth: builds synth_emu.xex, emulator lifecycle + all test primitives
├── scenario.py   Timeline, Reporter, assert_* helpers, combo-matrix generator
├── dsp.py        PCM analysis (numpy): pitch, spectrum, envelope, modulation…
├── notes.py      pitch maths; predicts the Hz POKEY *should* emit
└── scenarios/    one module per feature area; registered in __init__.py
```

**`harness.py` — the `Synth` class.** One booted emulator per test run
(context manager). The vocabulary every scenario uses:

| Helper | Purpose |
|---|---|
| `A.<name>` | address / value of **any** label or equate, read from the test build's listing (`A.seq_voice`, `A.NPARAM`, `A.update_sound` …). There is no hand-kept address table any more: a variable that moves in the source moves in the tests too |
| `get/set(name, idx)` | work variables by their short test names (`VARS[name]` resolves through `A`). `set("seq_timer", 1)` — the old "step on the next frame" poke — is translated to `fire_step()` |
| `get_param(i)` / `PARAM_VARS` / `P(name)` | panel parameter by index, in visual order; `P("tempo")` gives a parameter's panel index by its test name |
| `label_addr(name)` | the older spelling of `A.<name>` (same lookup) |
| `fire_step()` | make the tempo clock tick on the next frame |
| `wait_count_in()` | after SELECT arms from stopped: step frames until the one-bar count-in is over (raises if it never ends) |
| `step_frames(tempo)` | frames per sequencer step at a TEMPO value = 750 / BPM (a float; steps fall on floor or floor + 1 frames) |
| `settle_display()` | wait until the progressive redraw has caught up; **raises** if the panel never settles |
| `pokey()/chan(n)/audctl()/nactive()` | POKEY **write-register state** via the bridge (never `peek($D2xx)` — see gotchas) |
| `audio_state()` / `channel_freq_hz(v)` | decoded POKEY snapshot with the **actual audible Hz** the emulator is emitting per channel (ilmenit/AltirraSDL#71). For joined 16-bit pairs the audible Hz is reported on the high channel of the pair (ch2 / ch4); `channel_freq_hz()` resolves the join |
| `play(key)` / `drain()` | cooked-key press with queue drain + key-down scan |
| `frozen(label)` | patch a routine's entry with `$60` (RTS) to freeze it, restore on exit — *the* way to hold a voice, since the cooked bridge KEY can't sustain a key |
| `held_key(semitone)` | hold a note through the **real trigger path** (freeze `read_keyboard`, set `note_idx`) so octave/arp/engine behave exactly as for a live key |
| `hold_voice(...)` / `reset_voices()` | set/clear voice state directly for deterministic starts |
| `step_seq(pattern, tempo)` | load a 16-step pattern and start the clock |
| `timeline(frames, extra=[...])` | frame-by-frame capture → `Timeline` |
| `capture(name, frames)` | record PCM → `dsp.Clip` (auto-retries truncated WAVs — a known tap glitch) |
| `recording(name)` / `audio_available()` | raw AUDIO_RECORD control / capability probe |
| `cell/glyph/px/fb_addr` | GR.8 framebuffer + ROM-font inspection for UI checks |
| `screenshot/key/joy/consol/frame/peek/poke` | thin bridge passthroughs |

**`scenario.py`.** A scenario is just `def my_scenario(s, rep)` — the "DSL" is
deliberately thin. It provides:

* `Timeline` — trajectory queries: `max_level`, `min_level_after_onset` (the
  direct guard against the attack-then-collapse bug class), `audf_span`,
  `sustained_level`, `active_count`, per-frame `var(...)`.
* `Reporter` — grouped PASS/FAIL collection, printed live, summarised at exit.
* Acoustic/timeline assertion helpers, each expressing one intent:
  `assert_audible_sustained`, `assert_silent`, `assert_pitch_hz` (cents
  tolerance), `assert_octave_up`, `assert_engine_faithful` (measured pitch ==
  divider→Hz prediction — a true engine check), `assert_modulated`
  (vibrato present/absent + rate band), `assert_timbre` (tonal/noise),
  `assert_no_collapse`, `spectral_fingerprint`/`assert_fingerprint_close`.
* The **effect-combination matrix**: `CURATED_PRESETS` (hand-picked musical
  patches, including the original user-reported `SUS=3 + LFO=7 + ARP=2` case)
  and `all_pairs(DEFAULT_AXES)` — a greedy **pairwise** cover over the effect
  axes (wave, octave, clock mode, sustain, LFO depth, detune), so every
  value-pair of any two axes appears in at least one tested combo with far
  fewer rows than the full product.

**`dsp.py`.** Pure numpy analysis of captured WAVs: `pitch` (FFT
autocorrelation with central-lobe rejection, subharmonic guard and parabolic
refinement), `pitch_track`/`median_pitch`/`distinct_pitches`, `spectrum` +
`spectral_features` (centroid, flatness, rolloff85, odd/even harmonic ratio),
`envelope` + `adsr` segmentation, `modulation` (LFO/vibrato rate+depth with a
real-presence test), `beat_freq` (detune beating), `onsets` /
`inter_onset_intervals` (rhythm with hysteresis against POKEY square-wave RMS
ripple), `fall_time`, `has_tone_at`/`spectral_peaks` (chord checks),
`rms`/`peak`/`is_silent`.

**`notes.py`.** Predicts the frequency POKEY *should* emit: PAL clock maths
(`f = clock / (2*(DIVIDER+1))` on the 64 kHz / 15 kHz / 1.79 MHz clocks),
equal-temperament references, the `cents` error helper, and — crucially — the
chromatic AUDF tables are **parsed out of the source itself** (`synth.asm` and
the `src/*.asm` files it includes), so the
predictions can never drift from the source of truth. `displayed_note(idx,
mode)` mirrors `draw_note`'s labelling so "label == what you hear" is testable.
Run `python3 -m tools.synthtest.notes` for a quick mode→pitch self-report.

**`run.py`.** Boots once, runs every registered scenario, prints a grouped
summary with a failure list, and exits non-zero on any failure. Positional
args filter by module/function-name substring; `--no-audio` (or a build
without `AUDIO_RECORD`) skips PCM scenarios and lists them as SKIPPED.
A scenario that raises is recorded as a failure, not a crash of the run.

### Scenario catalogue (what is actually tested)

Registered in `scenarios/__init__.py` as `(callable, needs_audio)` — 206
scenarios, several hundred individual checks. Param/page coverage tracks the
current 3-page layout (Page 1 Voice = params 0–11, Page 2 FX/Patch = 12–18,
Page 3 Sequencer = 19–21) and the GLIDE/RHYTHM/ARPEGGIO names. By module:

**`bridge.py` — the AltirraBridge contract this framework depends on:**
`AUDIO_STATE` schema (top-level flags, 4 channels, all expected per-channel
fields); idle channels report `freq_hz=None`; per-channel `clock` label tracks
mode (NORMAL→`64kHz`, 15K→`15kHz`); `freq_hz / period_cycles` are
self-consistent with the PAL POKEY clocks; engine fidelity in 8-bit modes
asserted directly from reported Hz (no PCM, sub-1¢ tolerance); the
ilmenit/AltirraSDL#72 JOY-burst-then-KEY regression (12 and 50 consecutive
`JOY` commands — KEY must still register).

**`core.py` — engine + UI fundamentals (timeline level, no audio needed):**
boot defaults & silence; cooked-key → channel/pitch mapping; round-robin voice
allocation incl. wrap; the `'1'` drum key is reachable via a *real* keypress;
4-voice polyphony; ADSR over a timeline (attack→peak→sustain hold, monotonic
release to idle); the founding regression — a sequencer step must sustain, not
collapse; GR.8 UI sanity (dlist install, SDMCTL, dynamic redraw); param
navigation order + clamp for a representative spread; multi-page panel
navigation + label redraw; the CLOCK toggle and per-param value cells draw in
their own slots (no cross-param bleed — the "R08L" regression net);
WAVEFORM/CLOCK switch glyphs; VU meters.

**`acoustic.py` — "does it actually sound right" (PCM):** silence really is
silent; NORMAL-clock pitch is engine-faithful; displayed label == heard note
(NORMAL + 16-bit); 15 kHz mode in tune; the OCTAVE *knob* shifts pitch one
octave through the real trigger path; VOLUME scales RMS; ATTACK/RELEASE rates
audibly change envelope timing; LFO RATE scales vibrato speed; the arpeggiator
audibly cycles several pitches; a simultaneous C/E/G chord presents three
distinct tones in the mix; octave doubling; semitone == +100 cents (16-bit);
16-bit real output pitch (registers can't tell you this); the four waveforms
are distinct timbres (SQUARE pure tone, GRIT not the square's spectrum, BUZZ
richer, NOISE noisier);
vibrato present at depth 15 / absent at 0; detune produces audible beating.
Plus the `clock_switch_voice_wrap` regression: a stale `last_voice` from a
4-voice NORMAL session must wrap when 16-bit drops the limit to 2 (used to
silence the note and corrupt voice RAM).

**`sequencer.py`:** START transport; arming SELECT keeps the pattern and
starts the clock; a 16-step pattern visits all steps and triggers each note;
step-entry recording grows the loop length; playback wraps within the
*recorded* length; real-time record (SELECT): after the one-bar count-in a note
struck in the last count-in step lands on step 0, a held
note records as one strike + `$FE` ties; existing notes keep playing while armed
and a later pass overdubs without erasing them (within one armed session); a
tapped `'1'` records a drum-**lane** step and leaves the note lane alone (a held
`'1'` is one hit, not ties); rest
steps release the note; ties play back as one sustained note with no re-attack
blips (timeline); step-grid glyphs and the play-head marker; a recorded pattern
(melody, held note, drums) is audibly played back (PCM), and an armed-but-empty
pattern stays silent.

**`arpmodes.py`:** ARPMODE param (default/clamp/label/page); each mode's
*ordered* pattern — UP `[24,28,31,36]`, DOWN reversed, MINOR (minor 3rd), OCT
(note+octave); UP/DOWN are exact reverses; modes are acoustically distinct
(MINOR ≠ UP; OCT shows both octave tones in the spectrum); the TEMPO
joystick-adjust regression (param_lo/hi off-by-one used to write stray RAM).

**`portamento.py`:** the GLIDE param (page 2, FX/Patch) — default/clamp/nav/label;
AUDF ramps monotonically old→new through intermediate steps; **acoustic
flagship** — the pitch audibly *glides* through ≥4 intermediate notes and rises
toward the target; higher GLIDE = slower glide (frames-to-target); GLIDE 0 =
instant, polyphonic.

**`drum.py`:** param default/clamp/nav/label (DRUM and RHYTHM live on page 3,
the Sequencer page); an old-style `$FD` step in the note lane still fires a
channel-4 hit; the `'1'` key fires a live hit (and does nothing with DRUM off);
in step entry a drum key records a drum-lane step (a rest in the note lane) that
fires on playback; with DRUM on, melody notes never take
voice 3 (channel 4 is reserved); RHYTHM param + free-running auto-beat
(more frequent at higher values, off at 0); the hit decays monotonically from
~15 to silence at the fixed noise
pitch; DRUM 0 silences a ringing hit; the hit is acoustically a decaying
broadband noise burst (with register fallback if the tap glitches); higher
DRUM rings longer; the drum coexists with melodic voices (chord tone still in
the spectrum while ch4 rings).

**`hpfilter.py`:** the HP FILTER param on page 2, the FX/Patch page
(default/clamp/label); HPF>0 sets AUDCTL bit 2 with channel 3 as the *silent*
cutoff clock at `(16-HPF)*4` (with DRUM off the engine also sets bit 1 and uses
channel 4 to filter voice 1 — covered by `review2026.a2_hpf_every_note_sounds`);
**acoustic flagship** — the low fundamental disappears from the spectrum and
the centroid rises; higher HPF = brighter; cleanly disabled in 16-bit mode
(channel 3 is a joined pair there).

**`presets.py`:** PRESET param; selecting each slot live-loads its factory
patch (values verified against the source's factory bank); the 4 factory
patches are distinct signatures; FIRE saves the current sound into
the slot and survives a switch-away-and-back; presets are acoustically
different (INIT's plain tone vs LEAD's high-passed square — a flatness gap).

**`stress.py` — boundaries, thrashing, conflicting effects, integrity:**
lowest/highest table notes + the chromatic clamp at idx 64; a deep LFO on a
high note never wraps 8-bit AUDF (the vibrato is scaled to the note and
clamped) and switching it off restores the exact note AUDF; clock-mode
thrashing every frame with voices live, then a fresh note still sounds; a note
held across a clock change re-triggers in the new mode;
portamento+arp coexist; the mega-stack (BUZZ+detune+LFO+HP+pedal) stays
audible with no level collapse; degenerate patterns (all-drum fires, all-tie
strikes nothing, all-rest silent); extreme ADSR (sus=0 blip, atk=15 crawl);
machine-gun retriggering cycles all voices then everything falls silent;
changing OCTAVE never repitches already-ringing voices; portamento is a clean
no-op in 16-bit; drum + HP filter share channels 3/4 cleanly; sequencer + arp
simultaneously stays audible and shuts off to silence; and the integrity
guarantee — after a chaos burst (notes+arp+drum+seq+mode flips+effects),
switching everything off returns **true PCM silence**.

**`quantitative.py` — exact measurements and property sweeps:** full-range
16-bit tuning sweep, every sampled note <5 cents from its designed pitch;
octave-doubling across the whole keyboard (<20 cents); RMS strictly monotonic
over **all 16** volume levels with level 0 silent; the envelope steps exactly
every `(rate+1)` frames for ATTACK and RELEASE at several rates; sustain ==
`min(sus, volume)` and tracks *live* changes to either; LFO AUDF swing
monotonic in depth and `≈ 2*(depth>>1)` at depth 14; the measured detune beat
matches the Hz predicted from the actual AUDF spread; waveform harmonic
identity (SQUARE odd-dominant, GRIT ≠ SQUARE, BUZZ/NOISE poly distortions).

**`timing.py` — the synth plays at the tempo we designed:** sequencer
inter-onset interval measured **from the rendered audio** matches
`step_frames(tempo)` = 750 / BPM frames per step at two tempos (and in the right
ratio); the step interval is checked against 750 / BPM on the frame timeline;
arp steps every `16-arp_rate` frames exactly; the RHYTHM auto-beat hits every
`(16-RHYTHM)` steps of the tempo clock.

**`workflow.py` — end-to-end user flows with checkpoints:** record a melody →
play it back → exact pitches re-trigger; one pattern mixing melody + a drum
step plays both; preset round-trip (save, perturb, reload — the saved params
restore; the PRESET selector itself is not stored; the scenario still sets the
18 panel indices 0–14 and 16–18, so of the 21 saved params TEMPO / DRUM / RHYTHM
at 19–21 are not part of its signature); every
factory preset renders an audible sustained sound (regression net); **capture
determinism** — the same patch captured twice gives the same pitch/RMS/centroid
within documented tolerances, so quantitative checks aren't chasing tap noise;
and a full user session (build patch A → save → record+play pattern B → load a
different factory patch C ≠ A → reload the slot D ≈ A acoustically — the
round-trip preserves the *sound*, not just the RAM bytes).

**`input.py` — the laptop-play controls (run near the end; they poke
`cur_param`/VOLUME and overwrite preset slot 0):** Up/Down auto-repeat; Tab page
flip; arrow keys mirror the joystick; plain-letter and Shift+letter shortcuts
jump to their params; inert params are struck through in 16-bit; preset names
and the `SAVED` flash; Return saves the selected preset.

**`review2026.py` — one regression per fix from the November-2026 deep review
(`docs/DEEP_REVIEW_2026-11.md`), registered last, 18 scenarios:** switching
CLOCK to 16-BIT leaves `SKCTL`/`IRQEN` untouched (A1, runs last); with HP
FILTER every note sounds (A2); live key and sequencer have separate gates (A3/A5);
the drum key is never arpeggiated (A4); vibrato never wraps on high notes (A6/B2);
the NOTE field shows `DRM` for the drum key (A7); 9-letter labels keep their
last letter (A8); GLIDE is ignored in 16-bit and both voices are used (A10);
DETUNE unison pairs with an in-tune base voice (A11/B3); the preset bank is
clear of DOS at `$6180` (A13); a step-entry edit after a real-time take keeps
the 16-step loop (A14); BUZZ steps off its silent dividers, e.g. the Q-key C (A18);
ATTACK 0 is instant (B1); LFO RATE is independent of
DEPTH (B2); GLIDE crosses big leaps quickly and is legato (B4); RHYTHM locks to
the sequencer steps (B5); Shift+Tab goes to the previous page (C1); Space/
Backspace enter a rest / undo in step entry (C2).

**`proposals.py` — the P1–P6 proposals (`docs/DEEP_REVIEW_2026-11.md` section E),
registered after `review2026`, 9 scenarios:** GRIT drives distortion `$20`, is
audible and is not SQUARE's spectrum (P1); the `grit_dead` bitmap matches
`(AUDF+1)%31==0` and AUDF 30 is never emitted (P1); in 16-BIT the dead BUZZ notes
3/15/27 and GRIT note 33 move to N+1 and are audible (P1); SELECT keeps the
pattern, appends step entry after it, and punches in on a running loop without
restarting it (P2); Shift+`<` CLEAR wipes the pattern but not the transport (P2 —
the bridge has no `<` key, so the test briefly points the key compare at J);
OCTAVE is capped at +0 in NORMAL/15 KHZ but not 16-BIT (P3); disk save/load with
no `D:` device flashes `ERROR`, leaves the bank alone and restores POKMSK (P5); a
full disk round trip in a **private** emulator with the Altirra host device
installed as `D:` (`fakedisk`) — file is `SYN3` + the 84-byte bank + the 34-byte pattern block, a
scribbled bank and pattern come back (P5); DLI bits on scanlines 7/123, player DMA + priority, the focus
bar's position/width per label, and the playhead tracking `seq_pos` (P6).

Emulator quirk: AltirraSDL's host device joins paths with a Windows `\` on Linux, so
a saved file lands next to the mapped folder as `<dir>\synth.pre`; the round-trip
scenario moves it into the folder before loading.

**`review2.py` — the second deep review (`docs/DEEP_REVIEW_2026-11b.md`), registered
last, 14 scenarios:**
* R1: a held live note keeps its voice and pitch while a pattern plays (NORMAL,
  16-BIT, HPF, unison).
* R2: a joystick diagonal adjusts nothing.
* R3: the drum peak is emitted (DRUM 1 / 4).
* R4: SELECT restarts RHYTHM.
* R5: release starts within 2 frames of key-up even mid-decay.
* R6: Backspace after a full 16-step entry.
* R9: CLEAR leaves exactly one head arrow.
* R10: the key indicator doesn't clip the keys.
* R11: the strike is visible on a focused label.
* R12: a dodged divider never lands on its unison partner.
* R13: the 15 KHZ table is in tune.
* R14: **zero frame overruns** during page flips, focus scrolling, PRESET-knob
  loads and CLOCK cycling while a tempo-14 pattern plays.
* R15: a stopped clock never leaves the sequencer's note ringing.
* `matrix_all_modes`: the **384-combination mode matrix** (POKEY register rules,
  ~8 minutes).

Display tests must call `s.settle_display()` before reading the screen: page
changes now draw progressively over several frames. It raises a `HarnessError`
if the panel never finishes redrawing.

**`review3.py` — the third deep review (`docs/DEEP_REVIEW_2026-11c.md`), registered
last, 8 scenarios:**
* T1: **re-boots the emulator**, checks the boot defaults with nothing poked, then
  reaches step entry with the real console keys (SELECT, START) and checks that
  three notes make a 3-step loop and Backspace empties it again.
* T2 / T3: HP FILTER or DRUM switched on under a held note moves the note to a
  free voice; the sequencer's note is released; both filter clocks carry the cutoff.
* T4: a ringing drum hit is the only writer of channel 4 (checked by freezing
  `drum_tick` and seeing that `AUDC4` keeps its value); DRUM off mid-hit silences
  the channel in the same frame.
* T5: a play head past the loop end wraps.
* T6: an overrunning pass does not also waste the next frame (the main loop's
  `jsr update_display` is detoured through a ~1.3-frame delay).
* T7: the three pitch tables against equal temperament; the three dead-divider
  bitmaps against the poly-period rule.
* T8: DECAY timing.

**`features.py` — the features added after the third review (`docs/ROADMAP.md`),
registered last (after `review3`), 10 scenarios:**
* F1: TEMPO is a BPM clock — `bpm_tab` runs 30…200 BPM (110 at the default 8)
  and the number of steps played in 7.5 s is BPM / 2 (a step = a sixteenth note).
* F2: SELECT from stopped counts in one bar with clicks; the metronome clicks
  while armed.
* F3: real-time recording lands a note on the **nearest** step.
* F4: the drum lane — a step holds a note **and** a drum; old `$FD` steps in the
  note lane still play.
* F5: the three drum sounds — snare (`1`), kick (`4`), hat (`8`).
* F6: LFO SHAPE and LFO DEST.
* F7: PITCH ENV — a new note starts sharp and falls onto pitch.
* F8: unshifted `<` / `>` step OCTAVE; the NOTE field shows what sounds.
* F9: the envelope picture on the Voice page; the focus bar waits for its label.
* F10: a `SYN1` preset file (18 params a slot) loads into the 21-param bank.
* F11: SWING — off-beat steps come late, on-beat steps stay on the grid.
* F12: accents — OPTION marks a step while armed; unmarked steps play 3 levels
  down; the mark is drawn inverse on the drum row.
* F13: TRANSPOSE mode (`X`) — a key re-roots the playing pattern; the `XPOSE nn`
  badge.
* F14: colour — where the display list carries DLIs, and (from a screenshot,
  needs the Python `PIL` module) the title gradient, the panel bands, the hint
  strip, the shaded key fronts and the lit piano key; the beat pulse.
* F15: the help page — `?` shows the key list, a key goes back to the panel.
* F16: a `SYN2` file loads the bank and leaves the pattern; a damaged `SYN3`
  pattern block is made safe; a file of another length is refused.

The paddle knob cannot be driven through the emulator bridge; it is covered by
the offline check below.

### Offline simulation (`tools/offline/`)

`python3 tools/offline/check.py [--seeds N] [--frames N]` runs the **shipping**
`synth.xex` (not the test build) on `sim6502.py`, a small 6502 interpreter with
the keyboard, console and joystick reads fed from Python. No emulator, ~10 s.

It exists because the emulator bridge shows POKEY's registers only at a frame
boundary. Two routines writing the same register inside one frame (the voice
loop and the drum, the voice loop and the filter clock) are invisible there;
the simulation logs every write with a cycle stamp. `./build.sh check` runs it
right after the build. It makes 95 checks:
* boot state and step entry from boot;
* HP FILTER / DRUM switched on under a sounding note;
* a 96-combination survey: no audio register takes two values in one frame, no
  write to any other POKEY register;
* one check (or a few) per recent feature: steps per 15 s == BPM at several
  TEMPO values; the count-in (4 clicks, nothing recorded) and the console-speaker
  click itself (toggles `CONSOL` bit 3, parks it at 8, bits 0–2 always 0); the
  metronome while armed and its silence when disarmed; nearest-step recording;
  the drum lane in step entry, Backspace and playback; the three drum sounds and
  the old `$FD` note-lane step; LFO DEST (PITCH / VOLUME / FILTER) and LFO SHAPE
  (SQUARE / RAMP / RANDOM); PITCH ENV; the **paddle knob** (no paddle / jitter
  leaves the value alone, full right = maximum, full left = 0, each parameter's
  range respected); the `<` / `>` octave keys; the `SYN1` → 21-param spread; the
  envelope picture; the NOTE field; the focus bar waiting for its label;
* the **song player**: a song's patch and groove, lead and bass notes in score
  order with onsets on the score's ticks (within a frame), the bass channel's
  divider and level, all 24 clock / DRUM / HP FILTER / BASS combinations with
  the bass channel as designed and one writer per register, OCTAVE moving the
  lead, the note lane silent under a song, the count-in, and a damaged song
  with no waits (32 events a tick at most);
* an input fuzz (keys, Shift shortcuts, arrows, console, joystick) with
  invariants every frame: ranges, timers never 0, AUDCTL and filter clocks
  exact, a held key audible on a channel it owns, silence after release, a level
  stack, and (with the display code running) no write outside the RAM the
  program owns.

It models the CPU and RAM only, so it says what the program writes, not how the
chips respond. Chip behaviour stays with the emulator suite and the real machine.

**`fuzz.py` — chaos fuzzer (not part of `run`).**
`python3 -m tools.synthtest.fuzz --seed N --steps N` drives random real input and
random param changes. It checks these invariants every frame:
* code checksum;
* param / voice / gate / sequencer ranges;
* SKCTL / IRQEN / AUDCTL;
* stack depth.

Every 150 steps it quiesces and checks for stuck notes or spurious retriggers.
It also reports frame overruns. Deterministic per seed.

**`combos.py` — the combination matrix:** curated musical presets (pad, lead,
fat-arp, buzzy, and the original user case `sus3+lfo7+arp2`) each audible and
sustained; the automated **pairwise** matrix driven through the real trigger
path — every combo must stay audible and non-collapsing; specific stacks
(arp+vibrato+detune; 16-bit+LFO+detune in tune; effects on a real chord keep
≥2 of its 3 tones); and the timeline no-collapse guard over stacked effects,
which runs even without audio support.

**Run one emulator at a time.** A full run takes about 45 minutes. Twice
(2026-12-14) the suite stopped answering at the same scenario while other
emulator instances were running on the machine (video recording, screenshot
runs); the same build in the same order passed when it ran alone. The emulated
machine is deterministic, so a fault in the synth would repeat every time:
this is the emulator / bridge under host load. If a run stalls, check for
other `AltirraSDL --bridge` processes, and stop leftovers with `kill -9` (the
headless emulator ignores SIGTERM).

### Continuous integration

`.github/workflows/ci.yml` (GitHub Actions, on push and pull request) builds the
MADS assembler from source, runs `./build.sh check` (assemble + memcheck + the
offline check) and then checks with `git diff --exit-code -- synth.xex` that the
committed `synth.xex` matches the source. It does not run the emulator suite
(`tools/synthtest` needs the patched AltirraSDL build and is run locally).
**The workflow has not been run yet**, so treat it as untested until its first
green run.

### Test-technique cheatsheet (how scenarios drive the synth)

These are the load-bearing tricks; reuse them rather than reinventing:

* **Hold a note** — the bridge `KEY` is *cooked*: key-down lasts ~1 frame, so a
  key can never be held. Either `frozen("trigger_voices")` + set voice state
  directly (engine renders it; good for steady captures), or
  `held_key(semitone)` (freezes `read_keyboard`, sets `note_idx`; exercises
  the real trigger path incl. octave/arp/porta).
* **Deterministic starts** — `reset_voices()` before key-driven tests; idle all
  voices and zero the LFO phase+offset (`$0665`/`$0668`) before pitch
  measurements (a residual LFO offset decays only slowly and skews AUDF).
* **Sequencer clock** — the tempo clock is a phase accumulator, not a frame
  counter: use `s.fire_step()` to make it tick on the next frame (old scenarios'
  `s.set("seq_timer", 1)` is translated to it), `s.step_frames(tempo)` for the
  expected step length, and `s.wait_count_in()` after arming with SELECT from
  stopped (the first 16 steps are the count-in and play/record nothing).
* **Addresses** — use `A.<label>` and `P("<param>")` rather than literal
  addresses or panel indices.
* **Clock-mode pokes** — set both `clock15` *and* `prev_clkm` (`$0689`): equal
  values suppress the engine's mode-change voice reset; unequal force it.
  Tests use each deliberately.
* **Capture hygiene** — `capture()` re-records up to 3× when the WAV comes back
  far shorter than requested (a known tap glitch late in long runs — real
  silence still yields a full-length near-zero file). Pitch from capture is
  rock-solid; RMS/centroid drift modestly between captures, so quantitative
  checks use ordering/tolerances that absorb it (see `capture_determinism`).
* **Low notes for modulation analysis** — detune/LFO measurements use idx 0
  (large AUDF) so one AUDF step is a small Hz change → clean slow beats and
  wobbles.

### Adding a test

1. Write `def my_scenario(s, rep):` in the matching `scenarios/*.py` (or a new
   module). Drive the `Synth`, record results via `rep.section(...)` +
   `rep.check(name, ok, detail)` or the `assert_*` helpers.
2. Register it in `scenarios/__init__.py` as `(my_scenario, needs_audio)` —
   set `needs_audio=True` only if it calls `capture()`.
3. **Leave the synth clean**: switch off every effect you enabled (arp, drum,
   HPF, porta, pedal, LFO incl. `$0665`/`$0668`), restore clock mode, stop the
   sequencer. Scenarios share one booted emulator; leaked state is the #1
   source of flaky downstream failures.
4. If the feature adds RAM variables: nothing to register — `A.<name>` reads
   them from the listing. Add a short name to `_VAR_SYMS` in `harness.py` only
   if you want `s.get()/s.set()` to know it, add a panel param to `PARAM_VARS`
   (in panel order), and add an array to `memcheck.py`'s `SIZES`. Consider an
   emulator-free check in `tools/offline/check.py` as well.
5. Run just your group while iterating: `python3 -m tools.synthtest.run mymodule`.

### Known gotchas (verified the hard way)

* **POKEY `$D200-$D208` are write-only** — reading them returns the paddle
  POTs. Always use the bridge's `pokey()` snapshot of write-register state.
* **AltirraSDL build requirement** — the framework hard-requires a bridge
  build that includes `AUDIO_STATE.freq_hz` (ilmenit/AltirraSDL#71) and the
  JOY-then-KEY fix (#72), i.e. commit `31bf4d9a` (PR #74) or later. `Synth.boot()`
  capability-probes both and fails fast if the binary is stale. (Historically,
  pre-#72 a burst of 12+ consecutive `JOY` commands silently broke all
  subsequent `KEY` injection — see `bridge.joy_burst_then_key_regression`
  for the regression coverage; with the fix this no longer constrains test
  ordering.)
* **Headless AltirraSDL ignores SIGTERM** — the harness uses `kill()`.
* **GPU driver crash at emulator start-up** — the emulator creates a Vulkan
  renderer even when headless. If it exits at start-up (seen: a crash inside the
  desktop GPU driver), the harness retries once with Mesa's software Vulkan
  driver (`VK_LOADER_DRIVERS_SELECT=*lvp*`); the tests need no GPU.
* **AUDIO_RECORD truncation** — see capture hygiene above.
* **MADS listing as symbol table** — `A.<name>`/`label_addr()` parse
  `synth_emu.lst` and `memcheck` parses `synth.lst`; if a label is missing, check it's a column-0 label (EQUs and
  labels have different listing formats — `memcheck.py` handles both).

### The emulator side of AUDIO_RECORD

`AUDIO_RECORD start path=<file> [raw] [stereo]` / `stop` / `status` is a bridge
command added to the AltirraSDL fork
(`src/AltirraSDL/source/bridge/bridge_commands_audio.cpp`). It attaches an
`ATAudioWriter` as an audio tap, capturing the mixed POKEY output
(pre-resample) to a 44.1 kHz mono 16-bit WAV — and because the tap is
independent of any output device, it works under `--headless`. It is compiled
only into the GUI `AltirraSDL` target (guard: `ALTIRRA_BRIDGE_AUDIO_REC`); the
`AltirraBridgeServer` target doesn't link `ATAudioWriter` and is unaffected.
