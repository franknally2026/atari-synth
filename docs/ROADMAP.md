# Roadmap — what to improve, add and change

Written after the third deep review (`DEEP_REVIEW_2026-11c.md`), when the
engine had no known open bugs. Items are grouped by theme and ordered inside
each group by value for effort. Each has the reason, a concrete design that
fits the existing code, a size estimate and the risk.

**Status (2026-11-10):** the items marked **DONE** below were implemented right
after the review, in the same branch; what each one became is described in
`DEEP_REVIEW_2026-11c.md` section 7. Everything else is still open.

Sizes: **S** = an evening (under ~60 bytes of code or one Python file),
**M** = a weekend, **L** = a multi-week feature.

Budgets every item has to live inside:

| Resource | Today | Note |
|---|---|---|
| Low code block `$2000`–`$3BFF` | ~800 bytes free | the sequencer, drums, LFO and NOTE-field code moved to the feature segment |
| High segment `$6200`–`$67FF` | ~260 bytes free | |
| Feature segment `$7000`– | 2.2 KB used; free up to the OS screen memory | new code goes here |
| Work variables | page 6: 12 bytes free; `V2` (`$6800`): ~170 bytes free | |
| Frame time | typical pass ~3k cycles (8k on a metronome click), heaviest display frames ~21k of ~26k usable | PAL, GR.8 DMA on |
| POKEY channels | 4 (2 in 16-BIT) | HP FILTER takes ch3 (+ch4), DRUM takes ch4 |

---

## 0. Do first — close out what is already built

| # | Item | Why | Size |
|---|---|---|---|
| 0.1 | **Real-hardware retest** of everything since PR #8 | Three reviews of engine changes have only run in the emulator. The checklist is in `DEEP_REVIEW_2026-11.md` §E (16-BIT keyboard, disk presets) plus the short list in `DEEP_REVIEW_2026-11c.md` §5. Anything that disagrees with the emulator should be checked against the POKEY/ANTIC documentation before the synth is changed. | S (your time) |
| 0.2 | **Push `main`** (and this branch) once `gh auth login` works | `main` is 9+ commits ahead of `origin/main`; the only copy of two reviews' work is this machine. | S |
| 0.3 | Drop the per-frame `SKRES`/`SKCTL` write if 0.1 shows 16-BIT is stable without it | It was added for a bug whose real cause (A1) is fixed. Harmless, but it hides whether A1 was the whole story. | S |
| 0.4 | Stop tracking generated artefacts — **DONE** (`shots/`, `synth.lst` ignored and removed from the index; no `docs/img/` yet, the README links no screenshots) | A full test run rewrites ~550 files under `shots/` and `synth.lst`; every run dirties the tree and bloats history. Keep `synth.xex` (the release), ignore `shots/` and `synth.lst`, keep a handful of curated screenshots under `docs/img/` for the README. | S |

---

## A. Playing and recording — the biggest musical wins

### A1. Quantise real-time recording to the *nearest* step — **DONE**
**Now:** an onset is latched and written at the *next* clock tick. Play exactly
on the beat and half your notes land one step late (pressing 1 frame after the
tick waits a whole step). The one-step lead-in hides it for the first note only.

**Design:** at the onset, look at `seq_timer`. More than half the step interval
left → the tick just passed → write the note into the step that *just played*
(`seq_pos − 1`, wrapped at the loop length) immediately; otherwise latch as
today. Ties need no change (they are written at ticks). About 30 bytes in
`seq_tick`. Tests: the timing scenarios that script key frames need their
expected steps re-derived.

### A2. Metronome and count-in on the console speaker — **DONE** (needs a listen on real hardware)
**Why:** there is no audible beat while recording, so the first take is guesswork.
**Design:** GTIA's console speaker (`CONSOL` bit 3) is a free fifth "voice": toggling
it a few times makes a click and costs no POKEY channel. Click on every 4th step
while armed; when SELECT starts the clock from stopped, play a 4-click count-in
instead of the silent one-step lead-in. ~40 bytes. Needs a real-hardware listen
(the emulator's speaker model is approximate).

### A3. A separate drum lane — **DONE**
**Now:** a step is one byte: a note *or* a drum hit *or* a tie. Recording a note
over a drum step erases the drum, so a pattern can never have a beat under a
melody on the same step — the first thing anyone tries.
**Design:** a second 16-byte lane `seq_drum` (bit per step is enough; a byte per
step leaves room for A4). `$FD` in the note lane goes away; the grid draws the
drum glyph on a second row (there is room under the step row). Disk format
bumps to `SYN2` (see B3). Page 6 has the 16 bytes only after C1.

### A4. Three drum sounds on the drum lane — **DONE** (snare / kick / hat on keys 1 / 4 / 8)
Kick / snare / hat from the one drum channel: per-sound `AUDF`, distortion and
decay, plus a fast downward pitch sweep for the kick (pure-tone distortion with
`AUDF` rising a few steps per frame). A small table, ~60 bytes. Keys `1` `4` `8`
are free on the top row (4 and 8 are the gaps in the piano layout).

### A5. Swing and per-step accent — **DONE** (SWING param, `Shift+N`; OPTION marks an accent while armed)
* **Swing:** lengthen even steps and shorten odd ones by `SWING` frames
  (`seq_timer` reload ± n). One param, ~15 bytes.
* **Accent:** hold OPTION while entering/recording a step to mark it; an accented
  step plays at `VOLUME`, the others at `VOLUME − 3`. Needs a bit per step
  (free in the A3 drum-lane byte).

### A6. Pattern transpose from the keyboard — **DONE** (key `X`, `XPOSE nn` badge)
While the pattern plays and record is *not* armed, a "TRANSPOSE" toggle makes a
key press shift the whole pattern to that root instead of playing a live note
(`seq_xpose` added in `sq_playnote`). The classic way to turn one bar into a song.

### A7. More patterns and chaining — **L**
Four patterns A–D (4 × 32 bytes with the drum lane), select with Shift+1..4,
chain mode plays them in order. Needs RAM outside page 6 (fine: `$6180` area
has room after C1's tidy-up) and the `SYN2` disk format.

### A8. Arpeggiator: latch, more modes, tempo sync — **M**
* **Latch** (a toggle): the arp keeps running after key-up until the next key.
  POKEY's keyboard reports one key at a time, so true chord arps are impossible;
  latch plus *adding* notes by pressing them one after another (a 4-note
  buffer) gets close.
* **Modes:** up/down ping-pong, random (POKEY `RANDOM` at `$D20A`), 2-octave range.
* **Sync:** an ARP RATE that counts sequencer ticks instead of frames, so arps
  lock to the pattern exactly as RHYTHM already does.

### A9. MIDI song player — **DONE** (`SONG` / `BASS`, `docs/MIDI_PLAYER.md`)

A lead part on the voice engine (every knob shapes it live), a fixed-sound bass
on its own channel, the drum lane along with it; songs on disk in a menu
(`D:*.SNG`); `tools/midi2song.py` converts MIDI files with a tuning / clash
check and envelope-aware articulation; songs default to 16-BIT. Next: the
mixed clock mode (B4) so songs get drums in tune, a second lead voice for
chords, the bass on the VU meters, more demo songs on the ATR (C8).

---

## B. Sound

### B1. LFO destinations and shapes — **DONE** (LFO DEST, LFO SHAPE)
**Now:** one triangle LFO, pitch only.
**Design:** `LFO DEST` param: PITCH / VOLUME (tremolo: subtract the scaled offset
from the level before the `AUDC` write) / FILTER (add it to the `AUDF3` cutoff
value — an HP sweep, the most "synth" sound POKEY can make). `LFO SHAPE`:
triangle / square / ramp / random-hold — the phase accumulator already exists,
only the phase→value mapping changes. Two params fit page 1 (it has 4 of 12
slots used).

### B2. Pitch envelope — **DONE** (PITCH ENV; fixed fall of one step a frame)
A decaying pitch offset applied at note-on (`PITCH ENV` amount, shared decay
rate with DECAY). Gives plucks, zaps and a usable tom/kick on the melody
voices. Reuses `scale_off`/`add_clamp`; ~40 bytes.

### B3. Disk format: patterns on disk — **DONE** (`SYN3` = bank + loop length, SWING, both lanes; `SYN2` and `SYN1` still load; the in-place write risk is documented, not removed)
The file today is `SYN1` + the 72-byte preset bank. Add a version byte and a
length, store the pattern(s) and loop length, and keep reading `SYN1`. Lets a
disk hold a *song*, not just four sounds. Also: write to `D:SYNTH.PRE` only after
a successful open of a temp name, or at least document that a failed write can
leave a truncated file.

### B4. A mixed clock mode — **DONE as MIXED = 16-bit melody + drum** (2026-12-14)

CLOCK `MIXED` (AUDCTL `$50`): channels 1+2 a 16-bit pair on 1.79 MHz (tuned like
16-BIT, down to A0 for songs), channel 4 the drum, channel 3 idle. The planned
8-bit bass was measured first and dropped: on the 15 kHz clock every demo
song's bass had notes 12–32 cents off (13–82 % of its notes over 5 cents), and
re-pitching a whole song to suit the 8-bit dividers didn't get any under the
bar. Songs with a groove (`KING`, `TURCA`) play melody + drums in MIXED,
melody + bass in 16-BIT.

### B5. Engine tick at 100 Hz — **L, needs hardware proof first**
Envelopes, glide and LFO step at 50 Hz, so ATTACK 1 is already 20 ms per level
and fast vibrato is visibly stepped. Running `update_sound` twice a frame (a
second call triggered when `VCOUNT` passes mid-screen, polled from the display
code, *not* an IRQ — POKEY timer IRQs are off for good reason on the real
machine) halves every step. Costs ~2×1.5k cycles a frame and makes the display
code's timing matter; prototype behind an assembly flag and measure.

### B6. Tempo in BPM with a fractional clock — **DONE** (16 tempos, 30–200 BPM)
The step interval is `(16−TEMPO)×2+2` frames: only 16 tempos, spaced unevenly
(88, 94, 100, 107 … 375, 500, 750 steps/min). Replace the frame counter with a
16-bit phase accumulator (`seq_phase += bpm_inc`; step on carry): any tempo,
shown as BPM, and swing (A5) becomes a phase offset. ~25 bytes; every timing
test's expected interval changes, so do it together with A1.

### B7. NTSC support — **DONE, offline-checked only** (frame skipping 5/6 + an NTSC 16-bit table; 8-bit modes stay 16 cents sharp)
The tables and tempo assume PAL (1.773447 MHz, 50 Hz). On NTSC everything is
16 cents sharp and 20 % fast. Detect with GTIA `PAL` (`$D014`) at boot; scale the
tempo/LFO/envelope reloads by 6/5 (or use B6's accumulator with a different
increment) and switch to a second `chrom16` table (130 bytes) — the 8-bit tables
are too coarse for 16 cents to matter. State "PAL only" on the title screen
until then.

### B8. Stereo POKEY — **L, optional**
Detect a second POKEY at `$D210`; use it for 4 more voices or, cheaper and
nicer, for unison: partner voices go to the right chip, so DETUNE becomes a
wide stereo chorus and stops costing polyphony. Only worth it if you own or
plan to target a stereo machine.

---

## C. Code health

### C1. Split the source and reclaim memory — **mostly done** (source split into `src/*.asm`; a third code segment and a second variable page added; the table move and page-6 repack are still open)
* `synth.asm` is 5,000 lines in one file. Split with `icl` into `equates`,
  `engine`, `seq`, `input`, `display`, `tables`, `disk`. No behaviour change;
  the listing-based tooling keeps working.
* The two code segments are nearly full and the preset bank + PM area sit in the
  middle of the free space. Move the low block's *tables* (≈1 KB: param
  descriptors, text, icons) above the display list or into `$7000+`, which frees
  about 1 KB of contiguous code space under `$3C00`.
* Page 6: about 20 bytes are marked "free, old …" between live variables.
  Repack them (the test harness must stop hard-coding addresses first — C2).

### C2. Tests read addresses from the listing — **DONE** (`A.<name>`, `P("param")`; `settle_display()` raises on timeout, `drain()` still does not)
`harness.py` has a hand-kept `VARS` table and the scenarios poke ~35 literal
addresses (`0x06B7`, `0x06DD`, …). None is wrong today, but a moved variable
would turn a "reset" poke into silent corruption of a neighbour, which is how the
`porta_timer` test-isolation bug happened. `Synth.label_addr()` already parses
the listing for code labels; extend it to equates and replace every literal.
Also make `settle_display()` and `drain()` raise on timeout instead of falling
through.

### C3. Fix the weak tests found in this review — **M**
An audit of the suite (`DEEP_REVIEW_2026-11c.md` §4) found checks that cannot
fail or that test their own pokes. The ones not fixed in this review, most
valuable first:
1. "No near-silence collapse" only checks the peak level — the original
   sequencer bug would pass it. Assert the level over the whole hold.
2. "Silence after chaos" zeroes the voices itself before checking. Remove the
   pokes; wait for the release.
3. "Tied note sustains, no re-strike" cannot see a re-strike when ATTACK is 0.
   Count `voice_phase` returning to ATTACK instead.
4. Tuning tests compare the engine with the tables parsed from `synth.asm`, so a
   mistyped table byte passes. (This review added `review3.t7`, which checks the
   tables themselves against equal temperament; the acoustic tests can now be
   tightened from 50–80 cents to ~15.)
5. `capture()` returns a short or empty clip after three failed attempts, which
   makes "is silent" checks pass. Raise instead.
6. Disk round trip: "selected slot applied live" is true from boot. Scribble on
   the live params before loading.
7. Scenarios leak state (preset slot 0 is overwritten by three of them). Give
   `run.py` a `reset()` between scenarios — with the re-boot helper added in
   this review it costs ~1 s each — so order and `run <name>` filters stop
   mattering.

### C4. Continuous integration — **written, not yet run** (`.github/workflows/ci.yml`)
A GitHub Actions job that assembles (`mads`), runs `memcheck` and runs
`tools/offline/check.py`. All three need no emulator and finish in under a
minute, so every push is checked. The emulator suite stays a local pre-merge
step (it needs a patched AltirraSDL build).

### C5. Grow the offline simulator into a unit-test layer — **M**
`tools/offline/sim6502.py` (new in this review) runs the real main loop without
an emulator, thousands of frames a second. It already checks intra-frame POKEY write order
and fuzzes input. Next steps, each small:
* direct unit tests of the pure routines (`scale_off`, `add_scaled16`,
  `dodge16`, the allocator) over their whole input space;
* a cycle model with page-cross and ANTIC DMA costs, then a **frame-budget
  test per display path** that fails the build when a routine grows past its
  slot (today's check is the emulator's "PC is in `wait_vbl` at the frame end");
* record/playback property tests ("whatever is recorded plays back the same
  notes on the same steps") over random input.

### C6. Rebuild AltirraSDL to get `POKEY_TRACE` — **S**
The installed emulator binary is from June; the source tree beside it already
has a POKEY bus-write trace and cycle stepping, which the SDK exposes but the
binary rejects. With them the emulator suite can assert write order on the real
chip model, not only in the offline simulation.

### C7. Release packaging — **S**
A bootable `.atr` (DOS + `SYNTH.XEX` + a `SYNTH.PRE` with extra sounds), a version
string on the title row, a `CHANGELOG.md`, and tagged releases.

### C8. Ship a bootable ATR — **DONE** (user idea, 2026-12-14)

`synth.atr` boots straight into the synth: **Altirra DOS** (permissive
licence, assembled from the Altirra source; MyDOS was dropped because no
licence statement for 4.5x could be found, Atari DOS 2.5 isn't licensed for
redistribution) with the synth as `AUTORUN.SYS`, the eight demo songs and a
licence file. `tools/mkatr.py` writes the image (pure Python, the layout of
Altirra's `mkfsdos2`); `./build.sh atr` builds it. Next: a `SYNTH.PRE` with
nicer factory patches on the disk.

---

## D. Interface

| # | Item | Why / design | Size |
|---|---|---|---|
| D1 **DONE** | **Paddle as a real knob** | `POT0` gives 0–228: map it to the selected param (a knob you can sweep while playing with the other hand), or to pitch bend. Read `PADDL0` shadow; ~30 bytes. The most "instrument-like" addition for the least code. | S |
| D2 **DONE** | **Help screen** on the HELP key (XL/XE) or `?` | All keys on one screen; the hint line can only show one line of context. Uses the progressive redraw that exists. | M |
| D3 **DONE** | **Envelope picture** | Draw the ADSR shape next to the four knobs when one of them changes: 4 line segments, cheap, and it explains the knobs better than numbers. | S |
| D4 **DONE** | **Octave keys** | `<` / `>` (unshifted) step OCTAVE without leaving the current param — today it takes Shift+O then arrows then back. | S |
| D5 | **Name the presets / more slots** | 8 slots, 5-letter names edited with the keyboard, stored in `SYN2`. | M |
| D6 **DONE** | **Note name follows the sound** | The NOTE field shows only the live key and only updates on a key change (it is stale after an OCTAVE or CLOCK change while holding). Redraw on those too; show the sequencer's note when no key is down. | S |
| D7 **DONE** | **Focus bar waits for its label** | After a page change the orange focus bar appears a few frames before the label it sits under is drawn. Hide it until `rd_lbl` passes that label. | S |
| D9 **DONE (first pass)** | **Sound examples for the README** | Screenshots + an animated sequencer GIF are in (`tools/readme_shots.py` → `docs/img/`). Next: 4–6 short demos (factory PAD / LEAD / ARP, a DETUNE chorus, a 16-BIT vs NORMAL comparison, a full beat with swing + accents). Capture them with the harness's `capture()` (`AUDIO_RECORD` → WAV), encode with `ffmpeg` to small `.ogg`/`.mp3` in `docs/audio/`, and link them from a "Hear it" section. GitHub doesn't play committed audio inline; for an inline player, render an `.mp4` (sequencer GIF frames + the WAV via `ffmpeg`) and attach it through the GitHub web editor (that uploads it — a manual, opt-in step). A real-hardware recording would be the most honest demo. | S–M |
| D8 **DONE (first pass)** | **Colour and polish** | Title-bar gradient kernel with a beat pulse, a DLI colour band per panel row, red hint strip, shaded key fronts, lit piano key (player 3). ~2,800 cycles a frame. Still open: a shaded GTIA logo header, filled knobs, coloured playhead/accents, the sequencer's note on missiles when a live key is also down. Needs a look on a real PAL TV. | M |

---

## Suggested order (what is left)

1. **0.1–0.4** — real-hardware retest (now including the count-in clicks, the
   three drum sounds, the paddle and the LFO destinations), push. (0.4, stop
   tracking artefacts, is done.)
2. **C3** — the weak tests listed there; **C4** — run the CI workflow once and fix
   whatever the hosted runner disagrees with.
3. **A5 + A6** — swing, accent, pattern transpose: small, and the BPM clock makes
   swing a phase offset.
4. **B3 (rest)** — save the pattern (both lanes) in the `SYN2` file.
5. **A8** — arpeggiator latch / modes / tempo sync, plus a **chord mode** (one key
   plays a triad: the keyboard reports one key at a time, so chords need help).
6. **D2, D5** — help screen, preset names.
7. Then by taste: **B4** (mixed clock mode), **A7** (patterns), **B7** (NTSC),
   **B5/B8** only with a hardware prototype first.
