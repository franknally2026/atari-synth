# synthtest — acoustic + timeline test framework for atari-synth

A regression and feature-acceptance harness that verifies the synth **by what it
sounds like**, not just by what its registers say at one instant. Built because
point-in-time register peeks missed the sequencer near-silence bug: AUDF/AUDC
"looked fine" while the note collapsed to silence one frame after attack.

## Two layers

1. **Acoustic (PCM + DSP).** Records the real mixed POKEY output to a WAV via the
   `AUDIO_RECORD` bridge command and analyses it: fundamental pitch (Hz),
   timbre/spectrum (waveform identity), amplitude/ADSR envelope, vibrato rate &
   depth, detune beating, and true silence. This is the only way to confirm
   things registers can't — e.g. the **real output frequency in 16-bit mode**,
   and that an effect actually *sounds* the way it should.

2. **Timeline (deterministic).** Captures POKEY registers + per-voice envelope
   levels **every frame** and asserts on the whole trajectory (e.g. "a held
   note's level never collapses after onset"). No emulator audio needed; fast
   and precise. This is the direct guard against the sequencer-bug class.

Plus an **effect-combination matrix**: curated musical presets (including the
`SUS=3 + LFO=7 + ARP=2` case) and an automated **pairwise** cover of every
effect-pair, each asserted to stay audible and non-collapsing.

## Run

From the repo root:

```sh
python3 -m tools.synthtest.run             # everything (~11 min with audio)
python3 -m tools.synthtest.run sequencer   # only groups matching "sequencer"
python3 -m tools.synthtest.run --no-audio  # skip PCM capture (timeline only)
```

Assembles a test-only binary, `synth_emu.xex` + `synth_emu.lst`
(`mads synth.asm -d:EMU_KBD_IRQ=1`, i.e. with the keyboard IRQ enabled, which
AltirraSDL's cooked-key injection needs — the shipping `synth.xex` keeps
`IRQEN`=0), boots it once under headless AltirraSDL, runs every scenario (206),
prints a grouped PASS/FAIL summary, exits non-zero on any failure. WAVs land in
`shots/audio/`, screenshots in `shots/` (generated, ignored by git).

The emulator creates a Vulkan renderer even when headless; if it exits at
start-up because the GPU driver crashes, the harness retries once with Mesa's
software Vulkan driver.

The emulator-free companion is `tools/offline/check.py` (`./build.sh check`, 47
checks on the shipping `synth.xex`). The GitHub Actions workflow
`.github/workflows/ci.yml` runs that, not this suite — and has not been run yet.

## Layout

| File | Role |
|---|---|
| `notes.py` | pitch maths; AUDF/16-bit divider → Hz; parses the chromatic tables straight from the source (`synth.asm` + `src/*.asm`) |
| `dsp.py` | PCM analysis (FFT autocorrelation pitch, spectral timbre, RMS/ADSR envelope, vibrato, beat) |
| `harness.py` | `Synth`: builds `synth_emu.xex`, launch/boot/teardown, pokes/peeks, `play()`, `frozen()`, register/level `timeline()`, PCM `capture()`; `A.<name>` (any label/equate from the listing — no hand-kept address table), `P("tempo")` (a parameter's panel index), `fire_step()`, `wait_count_in()`, `step_frames(tempo)`, `settle_display()` (raises if the panel never settles) |
| `scenario.py` | `Timeline`, `Reporter`, `assert_*` acoustic/timeline helpers, combo-matrix generators |
| `scenarios/bridge.py` | AltirraBridge contract: `AUDIO_STATE` schema + idle + clock labels + `freq_hz/period_cycles` self-consistency, 8-bit engine fidelity from reported Hz (no PCM), and the `JOY`-burst-then-`KEY` regression for ilmenit/AltirraSDL#72 |
| `scenarios/core.py` | engine + UI behaviour (timeline-based): defaults, play, polyphony, ADSR, GR.8 UI, param nav/clamp, multi-page nav, selector/toggle glyphs, CLOCK toggle + value cells draw in-place (no cross-param bleed — "R08L" regression net), VU meters |
| `scenarios/acoustic.py` | real-sound checks: pitch, label==pitch, octave/semitone tuning, all 3 clock modes, OCTAVE knob, VOLUME, ADSR timing, LFO rate, arpeggiator, chords, timbre, vibrato, detune |
| `scenarios/sequencer.py` | transport, multi-step playback, step-entry + real-time record (after the count-in), ties, drum taps into the drum lane, loop length, PCM playback |
| `scenarios/arpmodes.py` | ARP modes (UP/DOWN/MINOR/OCT) patterns + acoustic; TEMPO-adjust regression |
| `scenarios/portamento.py` | the GLIDE param (page 2, FX/Patch): AUDF ramp, audible pitch slide, rate scaling, off=instant |
| `scenarios/drum.py` | drum voice (DRUM + RHYTHM on page 3, the Sequencer page): live '1'-key hit + drum-lane recording + RHYTHM auto-beat + old-style $FD note-lane trigger, channel-4 decay, noise timbre, decay scaling, coexists with melody |
| `scenarios/hpfilter.py` | high-pass filter (HP FILTER on page 2, FX/Patch): AUDCTL bit2 + ch3 cutoff clock, low-fundamental removal, cutoff scaling, 16-bit disable |
| `scenarios/presets.py` | patch presets: load on slot select, fire-to-save, factory bank, distinct patches, audibly different |
| `scenarios/stress.py` | unusual/widest scenarios: note-range extremes + clamp, deep LFO on high notes never wraps 8-bit AUDF, rapid clock-mode thrashing, conflicting effects (porta+arp, drum+HP, seq+arp, porta in 16-bit), mega-stack, degenerate sequencer patterns, extreme ADSR, octave-change-while-ringing, rapid retrigger, and the silence-after-chaos integrity guard |
| `scenarios/quantitative.py` | *exact* measurements & property sweeps: full-range 16-bit tuning (<5c), octave-doubling across the keyboard, loudness monotonic over all 16 levels, ADSR steps every (rate+1) frames, sustain=min(sus,vol) tracking, LFO depth scaling, detune beat frequency = AUDF-spread Hz, waveform harmonic identity (odd_even, GRIT ≠ SQUARE) |
| `scenarios/timing.py` | rhythm from the rendered audio (inter-onset interval = tempo) + step timing on the frame timeline (seq 750/BPM frames per step, arp 16-rate, drum-beat period) |
| `scenarios/workflow.py` | multi-stage / end-to-end: record→play→verify, melody+drum in one pattern, preset round-trip, factory golden (audible + brightness ordering), capture determinism, and a full user session (build→save→record→play→load→reload) with audio checkpoints |
| `scenarios/combos.py` | curated presets + pairwise matrix + stacked acoustic combos + held-note no-collapse |
| `scenarios/input.py` | laptop-play controls (run near the end): Up/Down auto-repeat, Tab page flip, arrow keys, plain + Shift letter shortcuts, 16-bit inert strike-through, preset names + `SAVED` flash, Return saves a preset |
| `scenarios/review2026.py` | 18 regressions for the 2026-11 deep review (`docs/DEEP_REVIEW_2026-11.md`), run last: 16-bit switch keeps SKCTL/IRQEN, HPF every note sounds, separate live/sequencer gates, drum key not arpeggiated + shows `DRM`, vibrato never wraps, long labels intact, GLIDE inert in 16-bit, unison DETUNE, preset bank clear of DOS, ATTACK 0 instant, LFO rate independent of depth, glide big-leap + legato, RHYTHM locked to the pattern, Shift+Tab, step-entry rest/undo, BUZZ dodges silent dividers |
| `scenarios/proposals.py` | the P1–P6 proposals, run after review2026: GRIT timbre + dead dividers (8-bit and 16-bit, BUZZ too), non-destructive SELECT arm + Shift+`<` CLEAR, OCTAVE cap in 8-bit modes, disk presets (error path + private-emulator round trip via the host device as `D:`), DLI bands + PMG focus bar / playhead |
| `scenarios/review2.py` | second deep review: allocator never steals a held voice, diagonal, drum peak, SELECT+RHYTHM, release onset, Backspace after 16 steps, CLEAR head, key indicator, focused strike, unison-safe dodge, 15 KHZ table, zero frame overruns, 384-combo mode matrix |
| `scenarios/review3.py` | third deep review (re-boots first): boot defaults + step entry from boot through the console keys, a held note leaves a channel HP FILTER / DRUM takes, one writer per channel, play-head wrap, overrun costs no tick, pitch tables vs equal temperament, dead-divider bitmaps, DECAY timing |
| `scenarios/features.py` | F1–F16 (F11 SWING, F12 accents, F13 TRANSPOSE, F14 colour: DLI bands, title gradient, key light, beat pulse, F15 help page, F16 older / damaged disk files; see TESTING.md), registered last (after review3): TEMPO as a BPM clock, one-bar count-in + metronome clicks, nearest-step recording, the drum lane (note + drum on one step; old `$FD` steps still play), the three drum sounds (1 snare / 4 kick / 8 hat), LFO SHAPE + LFO DEST, PITCH ENV, `<` / `>` octave keys + the NOTE field, envelope picture + focus bar waiting for its label, a `SYN1` file loading into the 21-param bank. (The paddle knob can't be driven through the bridge — it is covered by `tools/offline/check.py`.) |
| `scenarios/song.py` | the MIDI song player (registered last): SONG / BASS on the Sequencer page and the patch + groove a song brings, BASS OFF frees its channel, drums play along with the note lane silent, lead A4 + bass C3 at their pitches in 15 KHZ and 16-BIT, `D:SONG.SNG` written by `tools/midi2song.py` loaded with Return in a private emulator (host device as `D:`), and the `ERROR` path with no `D:` |
| `fuzz.py` | standalone chaos fuzzer with per-frame invariants (`python3 -m tools.synthtest.fuzz --seed N --steps N`) |

## Adding a test

A scenario is just `def my_scenario(s, rep): ...` that drives the `Synth` and
records checks via `rep.check(name, ok, detail)` or the `assert_*` helpers.
Register it in `scenarios/__init__.py` as `(my_scenario, needs_audio)`.

Addresses and indices come from the build, not from constants in the test:

```python
from ..harness import A, P

s.poke(A.seq_cnt, 0)              # any label or equate from the listing
n = A.NPARAM                      # equates work too
s.poke(A.cur_param, P("tempo"))   # a parameter's panel index, by test name
s.fire_step()                     # the tempo clock ticks on the next frame
s.wait_count_in()                 # after SELECT from stopped: skip the count-in
frames = s.step_frames(8)         # 750 / BPM frames per step (a float)
s.settle_display()                # raises if the panel never settles
```

(`s.set("seq_timer", 1)`, the old way to force a step, is translated to
`s.fire_step()`.)

To hold a steady note for acoustic analysis (the cooked bridge key can't sustain
a key), freeze the voice manager and drive a voice directly:

```python
with s.frozen("trigger_voices"):
    s.set("wave", 1); s.set("volume", 13); s.set("sus", 14)
    s.set("vnote", 24, 0); s.set("vlevel", 14, 0)
    s.set("vphase", PH_SUSTAIN, 0); s.set("held", 0)
    clip = s.capture("my_tone", frames=30)   # ~0.6 s of PCM
    assert_pitch_hz(rep, clip, "my_tone", expect_hz=261.6)
```

Use this `frozen` + direct-poke form **only** for steady captures where you need
a frozen voice. To exercise the *real* trigger path (octave, arp, glide), prefer
`s.held_key(semitone)` instead — it freezes `read_keyboard` and sets `note_idx`,
so the engine behaves exactly as for a live key. Poking frozen voice state
directly is fragile late in long runs (an emulator artifact), so reach for
`held_key` whenever a real keypress is what you actually mean.

## The emulator side

`AUDIO_RECORD start path=<file> [raw] [stereo]` / `stop` / `status` is added in
`AltirraSDL/src/AltirraSDL/source/bridge/bridge_commands_audio.cpp`. It attaches
an `ATAudioWriter` as the audio output tap, which captures the mixed POKEY
output (pre-resample) and writes a 44.1 kHz mono 16-bit WAV — working in
`--headless` because the tap is independent of the output device. The command is
compiled only into the GUI `AltirraSDL` target (guarded by
`ALTIRRA_BRIDGE_AUDIO_REC`); the headless `AltirraBridgeServer` target, which
doesn't link `ATAudioWriter`, is unaffected.
