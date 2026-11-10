# Deep review 3 — November 2026

Third full audit, on `main` after the two earlier reviews
(`DEEP_REVIEW_2026-11.md`, `DEEP_REVIEW_2026-11b.md`) and the P1–P6 proposals.
Branch `review/deep-audit-3`. The improvement plan that follows from it is in
`ROADMAP.md`.

## 1. Method

* **Full read** of `synth.asm` (all 4,700 lines), looking for what two reviews
  and a fuzzer had not been built to see: things that happen *inside* a frame,
  state the tests always poke away, and transitions (a param changed while a
  note sounds).
* **Offline 6502 simulation** (`tools/offline/`, new). A small interpreter runs
  the real main loop from the shipping `synth.xex` with no emulator, feeds the
  keyboard / console / joystick reads from Python and logs every POKEY write
  with a cycle stamp. The emulator bridge shows the registers only at a frame
  boundary, so it cannot see two routines writing the same register in one
  frame; this can. It also runs from a true boot state and is fast enough to
  fuzz (thousands of frames a second with the display code stubbed).
  * It models the CPU and RAM only. It proves what the *program* writes and in
    which order, not how POKEY reacts. Every finding below is program logic
    (who writes which register, what a variable holds); none depends on the
    emulator's chip model.
* **Every finding was reproduced on the unfixed build first**, then fixed, then
  covered by a regression test in both layers where possible.
* **An independent audit of the test suite itself** (not the synth): which
  checks cannot fail, which test their own pokes, what is never exercised.

## 2. Findings and fixes

| # | Sev | Finding | Fix |
|---|-----|---------|-----|
| T1 | **medium** | **Step entry on a fresh boot never grew the loop.** Boot set `seq_len = 16` ("a full loop"), so `seq_step_write` never changed it: three notes entered after power-on looped with 13 rests, where the README says the loop grows with each step. Backspace on the empty boot pattern "deleted step 15" and left a 15-step loop. After CLEAR (`seq_len = 0`) it worked — and every step-entry test poked `seq_len = 0` first, so no test ever saw the boot value. | Boot sets `seq_len = 0`, the same empty state CLEAR produces (playback already treats 0 as 16). |
| T2 | **medium** | **A note already sounding on channel 3 or 4 when HP FILTER (or DRUM) was switched on stayed there.** `alim` keeps *new* notes off those channels, but nothing moved an existing one. Hold a key, turn HP FILTER up with the joystick: if the note was on voice 2 or 3 (one press in two) it went silent while its key was still "held" (the VU bar stayed up), and it stayed silent until the key was released. With DRUM it kept sounding between hits and was cut by each one. | `ch_evict` (from `mode_sync`): a voice on a channel HPF/DRUM now owns is stopped and its gate handed back. A held live key re-strikes on a free voice the next frame; the sequencer's next step takes a free voice. |
| T3 | low | **Two writers per channel, every frame.** The voice loop wrote channels 3/4 and then the HPF clock or the drum overwrote them later in the same frame. Measured on the unfixed build: with a drum hit ringing, `AUDC4` was written `$00` and then the drum level 88 CPU cycles later, 50 times a second (a 50 µs dropout in every frame of every drum hit). With T2's stranded note, `AUDF3` flipped between the note and the filter cutoff each frame (120 cycles), so the filter clock itself was disturbed. In 48 of 96 mode combinations at least one register took two values per frame. | `ch_owned`: the voice loop skips a channel whose owner writes it later in the frame. All 96 combinations now write each register with one value per frame. |
| T4 | low | DRUM switched to 0 while a hit rang left the last drum level on channel 4 for one more frame (follows from T3: the voice loop no longer zeroes it). | `drum_tick` silences the channel itself when DRUM goes to 0. |
| T5 | low | **A page flip plus a note change in the same frame overran the frame.** The panel-clear chunk (≈9k cycles), the new hint line (≈7k) and the note name + key indicator (≈7k) all ran in one pass: ≥27k cycles against ≈26k usable. Not caught by R14's overrun test because the sequencer does not change the *live* note. | During the clear/label phase only one extra job runs per frame: a note change takes the slot, otherwise the hint. Worst display frame in the fuzz is now ≈22k cycles. |
| T6 | low | **An overrun cost a whole extra frame.** `wait_vbl` waited for the *next* tick, so a pass 1 % over the frame idled the following 99 % too: tempo, envelopes and LFO lost a full tick. | `wait_vbl` compares with the tick the previous pass started on. After an overrun the next pass starts at once: a few ms of jitter instead of a lost tick. |
| T7 | hardening | `sq_adv` wrapped the play head only on `pos == len`. No input path can leave the head past a shortened loop today, but if one ever did it would walk to 255, reading (and in record, *writing*) page 6 as pattern data. | Wraps on `pos >= len`. |
| T8 | cosmetic | `gr8_init` wrote the two-byte display-list shadow with the VBI running: a VBI between the two writes shows one frame from a half-updated pointer (about 1 boot in 3,000). | The two writes follow a frame tick. |
| H1 | test infra | The disk round-trip test boots a second emulator, which reopened `shots/emu.log` for writing while the first emulator still appended to it, so the two streams interleaved and a start-up failure was reported only as "token-file not seen". | One log per emulator instance, a 30 s start-up wait, and an immediate error with the exit code if the emulator dies. |
| H2 | environment | Part-way through this review every new emulator instance began to **segfault at start-up inside the NVIDIA Vulkan driver** (`VULKAN_INTERNAL_QuerySwapchainSupport`; the emulator creates a GPU renderer even with `--headless`). This is the one failure in the baseline run (548/549). It is a driver/emulator problem, not the synth. | The harness retries once with Mesa's software Vulkan driver (`VK_LOADER_DRIVERS_SELECT=*lvp*`), which the tests are happy with. |

T1, T2, T3 and T5 are user-visible. None of them is a crash or memory fault.

## 3. Checked and found correct

* **No race between the main loop and the interrupts.** The only interrupt code
  is the DLI (saves A, touches `COLPF2` only) and the OS VBI (touches its own
  shadows). `NMIEN` is enabled after `VDSLST` is set. The main loop writes no
  OS shadow after init and no hardware register the VBI also writes.
* **Timers can never be 0** (which would wrap to a 255-frame stall): every
  reload is ≥ 1 and the fuzz checks all six every frame.
* **No write outside owned RAM** with the display code running (offline fuzz
  with a write guard on everything except page 6, the framebuffer, linetab +
  preset bank, the PM area, the three zero-page pointers and the OS shadows the
  program sets).
* **No stray POKEY writes**: only `$D200`–`$D208`, `SKRES` and `SKCTL = 3`.
* **Stack is level** at every frame boundary.
* **Pitch tables.** `chrom16`: all 65 entries are the best divider (max error
  2.0 cents). `chromatic` and `chrom15`: every entry is within 4 cents of the
  best divider the 8-bit register allows (two entries are the second-best
  neighbour by under 3 cents; left alone). One entry was 20 cents worse than
  its neighbour (`chromatic[57]`, `$03` -> `$04`); it is above the highest note
  NORMAL can reach, so this is tidiness, not an audible fix.
* **Dead-divider bitmaps** match the period rule for all 256 values (now a test).
* **Keyboard tables** (`key_scan`, shortcut codes) match the POKEY key matrix
  from the hardware manual.
* The committed `synth.xex` matched a fresh build of the source.

## 4. The test suite itself

An independent read of `tools/synthtest` found that several checks could not
fail or tested their own pokes. Fixed here:

* Step entry is now tested from a real boot, through the console keys (T1).
* `input.py`: "GLIDE not struck in NORMAL" asserted `!= 0xFF`, which could not
  fail after R11 made the strike a dark line. Now `not in (0x00, 0xFF)`.
* `review2.py`: a matrix bucket that was collected but never reported is removed.
* `fuzz.py`:
  * AUDCTL is compared exactly (it accepted any HPF bits);
  * 16-BIT gates are limited to voices 0–1;
  * new invariant: no note on a channel the HP filter or drum owns;
  * the code checksum covers every loaded byte (it stopped short of half the
    dead-divider tables and the end of the high segment) plus `linetab`;
  * the stack floor is `$E0`, not `$A0`.
* New tests for things nothing covered: the pitch tables against equal
  temperament, the BUZZ bitmaps, DECAY timing, the second filter clock (`AUDF4`).

Still open (listed with fixes in `ROADMAP.md` C2/C3): the "no collapse" check
only looks at the peak; "silence after chaos" silences the synth itself first;
tie re-strikes are invisible at ATTACK 0; `capture()` can return an empty clip
that passes silence checks; scenarios leak state into each other; hard-coded
addresses.

## 5. For the real machine

Nothing in this review depends on chip behaviour, but two fixes change what
POKEY is sent, so they are worth a listen on hardware (the emulator is not the
reference):

1. DRUM 8, RHYTHM 15, TEMPO 12, no notes: the drum should sound the same or
   slightly cleaner than before (T3 removed a 50 Hz dropout).
2. Hold a key, select HP FILTER (`H`) and turn it up from OFF with the arrows:
   the note must keep sounding (re-struck once) and become thinner. Before, it
   went silent about every second try (T2).
3. Power on, SELECT, START, play three keys, SELECT, START: a 3-step loop (T1).

## 6. Verification

* `./build.sh` (assemble + `memcheck`).
* `python3 tools/offline/check.py` — 16 checks, ~10 s, no emulator: boot state,
  step entry, channel ownership, the 96-combination write survey, 4 fuzz seeds.
  On the unfixed build the same script reports T1, T2 and T3.
* `python3 -m tools.synthtest.run` — the emulator suite, with the new
  `scenarios/review3.py` (T1–T8) registered last.

## 7. Features built after the review

The first batch of `ROADMAP.md` was implemented on the same branch, on top of
the fixes above (which had passed the full emulator suite, 586/586, first).

| Roadmap | What was built | Where |
|---|---|---|
| B6 | **TEMPO is a BPM clock.** A 16-bit phase accumulator; the 16 knob positions are 30–200 BPM and the cell shows the BPM. A step is a sixteenth note = 750/BPM frames. | `tempo_tick`, `draw_bpm` |
| A1 | **Recording lands on the nearest step.** An onset in the first half of a step interval is written to the step that just played; in the second half it is latched for the next tick. | `seq_onset` |
| A2 | **Count-in and metronome.** SELECT from stopped counts in one bar (4 clicks) before step 0; while armed, a click on every beat. Clicks use the console speaker (`CONSOL` bit 3), no POKEY channel. | `click`, `seq_tick` |
| A3 | **Drum lane.** A second 16-step lane, so a step holds a note and a drum; shown as a second grid row (S / K / H). | `seq_drum`, `seq_drumrow` |
| A4 | **Three drum sounds**: snare (key 1, the original), kick (key 4, a falling pure tone), hat (key 8, short white noise). | `drum_hit_id`, `drum_tick` |
| B1 | **LFO DEST** (PITCH / VOLUME / FILTER) and **LFO SHAPE** (TRIANG / SQUARE / RAMP / RANDOM). | `lfo_tick`, `mk_vctl`, `hpf_cutoff` |
| B2 | **PITCH ENV**: a new note starts up to 15 steps sharp and falls one step a frame. | `pe_start`, `pe_apply8/16` |
| B3 (part) | Presets hold 21 params; the disk file is `SYN2` (88 bytes); a `SYN1` file still loads. Patterns are still not saved. | `dld_spread` |
| D1 | **Paddle 0 as a knob** for the selected param (acts only when the pot moves). | `paddle_tick` |
| D3 | **Envelope picture** on the Voice page. | `env_draw`, `line_to` |
| D4 | Unshifted **`<` / `>`** step OCTAVE from anywhere. | `nav_more` |
| D6 | The **NOTE field** shows the sounding note: the live key as struck, else the sequencer's note. | `calc_dnote` |
| D7 | The focus bar waits for its label after a page change. | `pmg_tick` |
| C1 (part) | Source split into `synth.asm` + `src/*.asm` (the split itself was verified byte-identical before any feature went in); a third code segment at `$7000`; a second variable page `V2` at `$6800`. | |
| C2 | Tests take every address from the listing (`A.<name>`); 187 literal page-6 addresses were replaced mechanically. | `harness.py` |
| C4 | A CI workflow (build, memory check, offline check). **Not run yet.** | `.github/workflows/ci.yml` |

Behaviour that changed on purpose (and the tests that were rewritten for it):

* **Tempo values mean something else.** TEMPO 8 was 18 frames a step and is now
  110 BPM (6.8 frames). Old patches and habits play faster at the same number.
  Tests that asserted `(16-TEMPO)*2+2` frames now assert `750/BPM`.
* **SELECT from stopped waits a bar** (it used to start after one step).
* **A recorded drum key goes to the drum lane**, not into the note lane as `$FD`.
  A `$FD` step already in a pattern still plays the snare.
* **Parameter numbers**: TEMPO / DRUM / RHYTHM moved from 16–18 to 19–21.
* **Keys 4 and 8** are drum keys (they did nothing before); unshifted `<` / `>`
  change the octave.

To hear on the real machine (none of this has been): the count-in and metronome
clicks (the emulator's console-speaker model is approximate), the kick and hat,
tremolo and the filter sweep, and a paddle in port 1.

