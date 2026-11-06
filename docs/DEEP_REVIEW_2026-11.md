# Deep review — November 2026

Branch: `review/deep-audit` (off `main` after PR#8).
Scope: the whole of `synth.asm` (engine, input, display, memory map), the docs, and
the synthtest suite. Every finding below was traced in the source. The status
column shows what this branch does about it.

Legend: **FIXED** = changed on this branch, with a regression test ·
**DOCS** = docs corrected to match the code · **PROPOSED** = needs your decision.

---

## A. Correctness bugs

| # | Severity | Bug | Where | Status |
|---|----------|-----|-------|--------|
| A1 | **critical** | On the frame CLOCK switches to 16-BIT, `vlimit` was still 4 (it is computed at the top of the frame, before `update_input`/`preset_tick` change the mode). So `update_sound`'s 16-bit path ran voices 2 and 3 with Y = 8 and 12 and wrote **past the audio registers**: `AUDCTL`, `STIMER`, `SKRES`, `POTGO`, **`SKCTL = 0`** (POKEY keyboard scan/reset) and **`IRQEN = nhi`** (stray IRQ enables, which is the hard-lock risk the init comment warns about). **Verified in the emulator:** on old `main`, SKCTL reads `$EC` (a voice's AUDC value) on the switch frame, then `$03` again one frame later. The per-frame `SKCTL=$03` rewrite added in PR#8 is what heals it, which makes this the likely root cause of the "16-BIT wedges the keyboard" bug that the rewrite fixed. The `IRQEN` store is plain in the code, but the emulator reports IRQEN unchanged, so it is unconfirmed there. The test `review2026.a1_*` samples every frame of the switch: it fails on `main` and passes on this branch. | main loop / `update_sound` | **FIXED**: new `mode_sync` runs at the top of the frame *and again* after the input handlers, so the arp, the sequencer and `update_sound` always see this frame's limits. |
| A2 | high | With **HP FILTER** on, channel 3 becomes the filter clock, but the allocator still gave notes to voice 2, so **every 3rd or 4th note was silent**. Only voice 0 was filtered; voices 1 and 3 played unfiltered, so the timbre jumped from note to note. | `tn_alloc`, `us_loopdone` | **FIXED**: per-frame `alim` (allocator limit). With HPF on, voices 0 and 1 are both high-passed (ch1←ch3, ch2←ch4) and ch3/ch4 are silent clocks. HPF+DRUM leaves voice 0 only. |
| A3 | high | **ARP chopped sequencer playback**: with ARP>0 and no key held, `arp_tick` released `held_voice` every frame, so every step became a 1-frame pluck. | `arp_tick` | **FIXED** by A5 (separate gates). |
| A4 | high | **Drum key `1` with ARP on** arpeggiated a garbage pitch (`octave_base + $FD` wraps). | `arp_tick` | **FIXED** |
| A5 | high | The **live key and the sequencer shared one voice gate** (`held_voice`). Holding a note during playback was cut at the next rest step, and pressing a key released the sequencer's current note. | `trigger_voices`, `seq_tick`, `update_sound` | **FIXED**: the sequencer now owns `seq_voice`; the live key owns `held_voice`. The tangled "who owns the gate while the clock runs" rule is gone. |
| A6 | high | **8-bit vibrato wrapped AUDF** on high notes (AUDF 2 − 7 → 251, an octave-plus jump down at every vibrato trough). The stress suite documented this as accepted behaviour. | `us_emit8` | **FIXED**: saturating `add_clamp`, plus pitch-scaled offsets (B2). |
| A7 | high | **Drum key `1` corrupted the display**: the NOTE field showed a bogus name, and `key_indicator` read `key_xind_*` at index 253 (past the table), drawing a bar at a random x and possibly spilling into the next scan lines. | `draw_note`, `key_indicator` | **FIXED**: shows `DRM`, no bar. |
| A8 | high (visible) | `clr_knob_box` cleared one column too far left and **erased the last letter of 9-character labels**: "LFO DEPT", "HP FILTE" (visible in `shots/01_initial.png`). | `clr_knob_box` | **FIXED** |
| A9 | medium | **Shift/Ctrl+Tab flipped pages 50× a second**, and Shift+Return saved every frame. The edge test compared the raw `nav_prev` with the bare base code, which never matches while a modifier is held. | `read_navkeys` | **FIXED** (and Shift+Tab is now "previous page"). |
| A10 | medium | **GLIDE forced mono voice 0 in 16-BIT** even though glide is inert (and struck through) there, so 16-bit lost its second voice for nothing. | `trigger_note` | **FIXED**: glide path is 8-bit only. |
| A11 | medium | **DETUNE made successive notes out of tune.** Each voice had a fixed offset (0, d, 2d, 3d AUDF units), and with one key at a time notes rotate through voices. PAD (detune 6) put every 4th note ~1.7 semitones flat in octave 2. | `update_sound` | **FIXED**: DETUNE is now true **unison**. Each note sounds on a voice pair; the second voice is pulled flat by an amount proportional to pitch. |
| A12 | medium | **Boot sound ≠ INIT preset**: the PRESET cell shows "INIT", but the boot defaults used SQUARE where INIT is PURE, so re-selecting INIT changed the sound. | init | **FIXED**: boot loads slot 0. |
| A13 | medium | **Preset bank at `$0700` overwrote DOS 2.x's FMS code**, so a RESET (warm start → `DOSINI`) jumped into garbage. | `preset_bank` | **FIXED**: moved to `$6180` (just above `linetab`). |
| A14 | medium | Real-time take, then stop-while-armed and step-enter one note → `seq_len` became 1 and the other 15 recorded steps were unreachable. | `seq_tick` | **FIXED**: a real-time take on an empty loop pins the length to 16. |
| A15 | low | Stale `prev_held` across an ARP on/off toggle: the same key would not re-trigger until a different key was played. | `trigger_voices` | **FIXED** |
| A16 | low | One-frame click on ch3 with HPF on (voice 2 wrote an audible AUDC3 before it was overwritten). | | **FIXED** by A2. |
| A18 | high (musical) | **BUZZ was silent on the Q-key C at the default octave** (and AUDF 14/44). The 4-bit poly repeats every 15 clocks, and a NORMAL-mode channel ticks every (AUDF+1)·28 clocks, so whenever AUDF+1 is a multiple of 15, every tick samples the same poly bit and the output is constant. In 15 kHz mode the same happens when AUDF+1 is a multiple of 5. The old fixed-size vibrato happened to hide it whenever LFO DEPTH was > 0. | `us_emit8` | **FIXED**: per-mode "dead divider" bitmaps; BUZZ steps one AUDF unit off a dead divider. (16-bit BUZZ not covered; see limitations.) |
| A17 | latent | Code and data below the display list had grown to within ~9 bytes of `$3C00`, so the next feature would collide with the dlist. | memory map | **FIXED**: the pitch tables moved after the display list, and the unused `wave_names` table was removed. Now ~230 B are free below `$3C00` and ~240 B above the post-dlist block. |

## B. Sound-engine improvements

| # | Change | Why |
|---|--------|-----|
| B1 | **ATTACK 0 = instant.** ATTACK n = one level every n frames. | The fastest attack used to ramp 1 level/frame (200 ms at VOL 10), so nothing could sound percussive. Old ATTACK 0 ≡ new ATTACK 1. |
| B2 | **New LFO**: an 8-bit phase accumulator with a 16-step rate table (~0.2 Hz … ~10.5 Hz), independent of DEPTH. Vibrato is **scaled to the note's pitch** in 8-bit mode (16-bit already did this). | The old triangle counter coupled speed to depth: full depth could not go faster than ~1.8 Hz, too slow for a vibrato. A fixed AUDF offset was ~1 semitone on low notes but 4+ semitones on high notes. |
| B3 | **Unison detune** (see A11): detune ∝ pitch (≈0–3 %), and it works with GLIDE (voices 0+1 glide together), with the sequencer, with ARP, and in 16-bit. | A real "fat" sound instead of out-of-tune notes. |
| B4 | **Glide** moves by max(1, distance/8) per step, and is **legato**: a sounding voice slides without restarting its envelope. | An octave glide at the bottom used to crawl one AUDF unit at a time (~2 s even at GLIDE 1), and every glided note dipped to 0 and clicked. |
| B3a | Unison partner is **muted when its scaled detune rounds to 0** (high notes / small DETUNE). | Two channels at the identical pitch can sit out of phase and cancel in POKEY's summed output. A test caught a preset dropping to near-silence. |
| B6 | **VU meters have ballistics**: they move at most one level per frame. | Meters draw pixel by pixel. With instant attack, a 0→12 jump (×2 in unison) overran the frame and slipped the sequencer and arp clocks by one frame per step. The timing tests caught this. |
| B5 | **RHYTHM locks to the sequencer** while a pattern plays (it counts sequencer steps and restarts on START). | It free-ran on its own timer and drifted against the pattern. |

## C. Usability

| # | Change |
|---|--------|
| C1 | **Shift+Tab** = previous page. |
| C2 | Step entry (SELECT armed, clock stopped): **Space** enters a REST, **Backspace** deletes the last step. A new hint line `SPACE=REST   BACKSPACE=UNDO` appears in that mode. Before this, step entry had no way to enter a rest at all. |

## D. Docs (from a full docs-vs-code audit)

* Guides + README recommend **16-BIT + HP FILTER/GLIDE**, which cannot work (both are inert in 16-bit). Fixed.
* README/guides claim re-arming SELECT **overdubs** onto a previous take. It does not: arming clears the pattern. Overdub works *within* one armed session. Fixed the wording (see PROPOSED P2).
* 16-bit trade-offs (HPF/GLIDE/DRUM/RHYTHM inert, struck through) and the DRUM voice reservation were undocumented. Fixed.
* Shift shortcuts are drawn *inverse and underlined*, not "instead of underlined". Fixed.
* Memory map in README out of date (code end, glyph/text block after the dlist, free page-6 bytes, preset bank). Fixed.
* TESTING.md / synthtest README: test binary is `synth_emu.xex` built with `EMU_KBD_IRQ=1`; scenario count; missing `input.py` entry; `shots/` is tracked, not ignored. Fixed.
* Stale comments inside `synth.asm` (old layouts, "17 params", prev_disp range). Fixed.

## E. Proposals P1–P6 — DONE (branch `feature/p1-p6-proposals`)

All six were approved and implemented on a follow-up branch. Regression tests:
`tools/synthtest/scenarios/proposals.py`.

* **P1 — GRIT replaces PURE.** PURE (`$E0`) was the same pure-tone distortion as
  SQUARE (`$A0`). Slot 1 is now **GRIT**, POKEY's 5-bit poly (`$20`), with a new
  irregular-pulse icon. Like BUZZ, it goes silent (or turns into a plain square)
  when the channel period is a multiple of the poly length (31 clocks), so a
  `grit_dead` bitmap steps it off `(AUDF+1)%31==0` in NORMAL/15 KHZ. The factory PAD
  preset moved from slot 1 to SQUARE, so it sounds exactly as before.
  * **Found on the way: 16-BIT BUZZ was silent on notes 3, 15 and 27** (A18 only
    fixed the 8-bit modes). A joined pair underflows every N+7 clocks, so BUZZ is
    dead iff `(N+7)%15==0` and GRIT iff `(N+7)%31==0` (note 33). New `dodge16`
    checks the *final* 16-bit divider each frame (after vibrato/detune) using
    256≡1 (mod 15) and 256≡8 (mod 31) and moves a dead one to N+1. It's inaudibly
    flat, and the measured output is now audible.
* **P2 — Non-destructive arm + CLEAR.** SELECT keeps the pattern. Armed from stopped, it
  starts the clock from step 0. Armed while the loop plays, it punches in without
  restarting. Step entry appends after the last step. **Shift+`<`** (the
  Atari CLEAR key) wipes the pattern and loop length; the transport keeps its state.
* **P3 — OCTAVE capped at +0 in NORMAL/15 KHZ.** One clamp in `mode_sync` covers the
  knob, preset loads and a CLOCK change away from 16-BIT. The factory LEAD preset
  stored OCTAVE +1 in NORMAL, so it now stores +0 (an octave lower than before).
  16-BIT keeps the full ±2.
* **P5 — Disk presets.** With PRESET selected, **Shift+S** writes `D:SYNTH.PRE`
  (`SYN1` + the 72-byte bank) and **Shift+G** reads it back and applies the
  selected slot. It uses CIO on IOCB #1. Sound is silenced for the blocking I/O,
  and POKMSK/IRQEN are restored afterwards (SIO borrows them). A missing file or a
  bad header shows `ERROR` and leaves the bank untouched. Loaded values are
  clamped to each parameter's range. An EOF status on a read that still
  delivered every byte is accepted (some DOSes do that).
* **P6 — Colour.** DLI bands are back: blue title, green panel, neutral keyboard.
  The DLI picks its band from `VCOUNT` instead of a per-frame counter, so an
  overrunning frame can't shift the colours. PMG: players 0+1 (quad width, one bit
  per character cell) put an orange bar under the focused label, sized to the
  label. Player 2 is a blue playhead over the playing step on the Sequencer page.
  GTIA keeps COLPF1's luminance on hi-res pixels and takes the player's hue, so the
  text stays readable. PM area `$6800` (single-line); new code lives in a high
  segment at `$6200` because the `$2000` block is full.

### P4 — real-hardware retest (needs you)

A1 (the 16-bit frame writing SKCTL=0 / IRQEN) is the likely real cause of the
old "16-BIT wedges the keyboard" bug. The per-frame `SKRES`/`SKCTL` rewrite added
back then is still in place. Please run this on the real Atari with the
**shipping** `synth.xex` (not `synth_emu.xex`):

1. Boot, play a few notes (keyboard alive).
2. Select CLOCK (`C`) and switch NORMAL → 15 KHZ → 16-BIT → NORMAL ten times
   quickly with the arrow keys, playing a note after each switch.
3. Stay in **16-BIT** for at least 2 minutes: play, change params with letter
   shortcuts and Shift shortcuts (`Shift+W`, `Shift+T`), Tab through the pages,
   start/stop the sequencer.
4. In 16-BIT, hold a note while switching CLOCK away and back.
5. With PRESET selected, try **Shift+S** / **Shift+G** with and without a disk in
   the drive (also checks the keyboard after SIO).

If the keyboard never stops responding, the per-frame `SKRES`/`SKCTL` write can be
dropped in a later clean-up. (It's harmless, so it stays until you confirm.) If it
*does* wedge, note the step and whether OPTION/START still work (console keys
don't go through the keyboard scan).

## F. Verification

* `./build.sh` (assembles and runs `memcheck`) must pass.
* Full synthtest suite (with audio): baseline on `main` vs this branch. Tests whose
  *expected behaviour* changed on purpose are updated (each listed in the commit message),
  and every fix in A/B/C gets a regression scenario in `scenarios/review2026.py`.
