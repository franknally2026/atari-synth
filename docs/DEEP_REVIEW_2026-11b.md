# Deep review 2 — November 2026

Second full audit, on top of the first review (`DEEP_REVIEW_2026-11.md`) and the
P1–P6 proposals. Branch `review/deep-audit-2`.

**Method**

* **Static review.** Three independent read-throughs of all of `synth.asm`, one
  each for:
  * input / sequencer / voice allocation;
  * the sound engine;
  * display / PMG / disk I/O.

  Arithmetic routines (`scale_off`, `add_scaled16`, `dodge16`) were simulated
  exhaustively in Python with exact 6502 carry semantics. Every finding was then
  reproduced in the emulator before it was fixed.
* **Chaos fuzzer** (`tools/synthtest/fuzz.py`, new). Random real input (piano
  keys, Shift shortcuts, Tab, joystick incl. diagonals, console keys, disk keys)
  plus random parameter changes. It checks these invariants *every frame*:
  * code/table checksum;
  * every param in range;
  * voice levels and notes, gates, sequencer state;
  * SKCTL / IRQEN / AUDCTL;
  * stack depth.

  It also periodically quiesces and checks that everything goes silent: no stuck
  notes, no spurious retriggers. 15 seeds × 300–500 steps.
* **Mode matrix** (`review2.matrix_all_modes`). Every
  CLOCK × WAVEFORM × HPF × DRUM × DETUNE × GLIDE × ARP combination (384) is held
  and checked against the POKEY rules:
  * AUDCTL is exact;
  * no voice on a filter-clock or drum channel;
  * no poly waveform on a silent divider;
  * 16-BIT stays on 2 voices;
  * silence after release.
* **Frame budget.** A frame "overruns" when the CPU is not back in `wait_vbl` at
  the frame boundary. The emulator's call-graph profiler gives per-routine cycle
  costs.

## Findings and fixes

| # | Sev | Finding | Fix |
|---|-----|---------|-----|
| R1 | **high** | **The voice allocator stole gated voices.** Round-robin handed out the next voice even when the *other* owner was sounding it. A pattern step re-pitched a held live note (and a live note re-pitched a ringing sequencer tie). Reproduced in NORMAL, 16-BIT, HPF and unison. | `trig_live` / `trig_seq` tell the allocator which gate to avoid. It skips that voice (or pair) whenever another one exists. With a single voice/pair (HPF+DRUM, 16-BIT+DETUNE) the newest note still wins. |
| R2 | low | A joystick diagonal moved the selection **and** adjusted the newly selected param, every 4 frames while held. | A U/D move skips the L/R adjust in that pass. |
| R3 | low | The drum's level-15 peak lasted DRUM−1 frames; at DRUM 1 it was never emitted. | `drum_hit` loads `drum_dec+1` (drum_tick decrements in the same frame). |
| R4 | low | SELECT from stopped started the clock but not RHYTHM's beat counter, so RHYTHM was out of phase with the take. | Resets `dbeat_cnt` like START does. |
| R5 | low | Release started only after the leftover attack/decay count ran out: up to 16 frames (320 ms) of held level after key-up. | The gate-off frame sets `voice_count=1`. |
| R6 | low | After a full 16-step entry the write head wrapped to 0 and Backspace did nothing. | Head 0 with a 16-step loop deletes step 15. |
| R7 | low | `read_navkeys` read KBCODE up to 4 times, so a key change between reads could pair one key's base with another's Shift state. | Read once into `nav_kc`. |
| R8 | low | Page 6 was never cleared. A warm start or DOS menu could leave e.g. a stale `saved_flash` (spurious SAVED) or `nav_prev` (swallowed first key). | Page 6 is zeroed at start-up; `nav_prev` and `hint_pos` are initialised. |
| R9 | low | Shift+< CLEAR invalidated the head marker instead of erasing it, leaving a second ↓ arrow on screen. | Keep `prev_spos`; `seq_draw` erases the old head. |
| R10 | low | The key-indicator strip (scans 186–190) cut the bottom two rows off every piano key (the keys end at 187 since KBTOP moved). | Strip at 188–191, bar at 189–191. |
| R11 | low | The 16-BIT strike-through was invisible on the *focused* (inverse) label: a lit line on a lit background. | The strike is dark on an inverse label. |
| R12 | medium | A dead-divider dodge could land the base voice exactly on its unison partner (BUZZ, DETUNE ≥ 9, Q key: 29→30 vs partner 30), cancelling the detune. | Base (even) voices step sharper, partners flatter (8-bit and 16-bit). |
| R13 | medium | 15 KHZ used the NORMAL pitch table. 114/28 ≠ 4, so every note was ~30 cents flat. | New `chrom15` table (mean error −2.6 c over C2–E5). |
| R14 | **high** | **Frame overruns froze the music.** A page change took ~260k cycles in one pass (≈10 frames). A focus move redrew every label on the page (~90k). A new hint line was ~35k. During these the sequencer clock, arpeggiator, LFO and envelopes stalled, so flipping pages mid-pattern hiccupped. | Progressive redraw: panel cleared 20 lines a frame, one label a frame, one widget a frame. A focus move redraws only the old and new labels. The hint draws 6 characters a frame. A frame that draws a widget, the full grid or a focus move ends there, and a note-name change gets its own frame; the meters, hint and note catch up one frame later. **Measured: 0 overrun frames** in every scenario (page flips, focus scrolling, PRESET knob, CLOCK cycling, tempo-15 playback with drums + RHYTHM + ARP). The fuzzer, which changes several things per frame at random, went from 200–340 overrun frames per run to 0. |
| R15 | low | The sequencer gate could outlive the clock if anything stopped it without `seq_toggle_play`. No real input path does this, but the R1 allocator (which now avoids `seq_voice`) would leave such an orphaned note ringing. | `seq_tick` releases `seq_voice` whenever the clock is stopped (self-healing). |

Comment fixes: the "tuned for 15 kHz" note on the NORMAL table, the NOTE-field
position, and the `X = 17` note on the PRESET widget.

## Checked and found correct (highlights)

* `dodge16`, `scale_off` and `add_scaled16` are exact over all inputs.
* Dead-divider bitmaps match the period rule for all 256 values.
* There is no reachable 8-bit AUDF wrap.
* Every POKEY write lands in `$D200–$D207` for every voice/mode.
* The display list is 192 lines in one 1 KB block. Every framebuffer write
  stays within its line, and the DLI preserves A and picks the right band.
* PMG positions are correct for all labels and all 16 steps.
* CIO use is correct (IOCB fields, status handling, EOF, write-protect → ERROR),
  and POKMSK/IRQEN are restored after SIO.
* The fuzzer found no code corruption, no out-of-range state and no stuck notes.
  The full suite passes 553/553.
* **Residual:** in the fuzzer's most extreme case (several params poked in the
  same frame as a focus move, with ARP + DETUNE + deep LFO running), 2 single
  overrun frames in ~3,300. Ordinary input changes at most one thing per frame
  and measures 0.
  The stack never goes deeper than `$EE`.

## Known limitations (documented, not changed)

* **8-bit DETUNE is coarse.** One AUDF step is 57–89 c at the default octave, so
  DETUNE 1–8 rounds to no offset on most keys there. The partner is then muted,
  but the note still uses 2 voices. 16-BIT detune is fine.
* **The 8-bit dodge can be up to ~1 semitone on some BUZZ notes.** This is a
  resolution limit; the 16-bit dodge is inaudible.
* **8-bit LFO is quantised** to whole AUDF steps (small DEPTH is inaudible at
  the default octave).
* **The title band can go black during disk I/O.** CRITIC skips the OS
  colour-shadow copy; it recovers by itself.
* **TIE steps right after START or a CLOCK change are silent** until the next
  struck step (nothing is sounding to tie to).

## Harness notes

* `Synth.settle_display()` waits for the progressive redraw to finish. Use it
  before reading the screen after a page, focus, CLOCK or preset change.
* The bridge queues injected keys and can deliver a backlog late. Call
  `s.drain()` before stages that must start with no key down.
