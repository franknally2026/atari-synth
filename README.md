# Atari POKEY Synth

A keyboard-playable POKEY synthesizer for the **PAL Atari 8-bit** (XL/XE), with a
hi-res on-screen control panel, a 4-voice envelope engine, a pile of effects
(LFO, unison detune, portamento, arpeggiator with modes, high-pass filter), three
oscillator/clock modes, a drum voice, a 16-step sequencer, and patch presets.
Written from scratch in 6502 assembly (MADS), inspired loosely by softsynths
like Surge XT — a tiny subset, running on real hardware.

Single source file: `synth.asm` → `synth.xex`.

> **Just want to play it?** See the hands-on, step-by-step manual (first notes,
> tutorials, recording a beat, saving sounds):
> **[English](USER_GUIDE_EN.md)** · **[Polski](USER_GUIDE_PL.md)**.
> This README is the technical reference (every parameter, the architecture).

---

## Contents

1. [Quick start](#quick-start)
2. [Controls at a glance](#controls-at-a-glance)
3. [Playing notes](#playing-notes)
4. [The control panel](#the-control-panel) — the 3 pages and all 19 parameters
5. [Features in depth](#features-in-depth) — what each does and how to use it
6. [Recipes](#recipes) — building specific sounds
7. [How it works](#how-it-works) — architecture, POKEY, timing, memory
8. [Known behaviors & limitations](#known-behaviors--limitations)
9. [Testing](#testing)
10. [Files & development](#files--development)

---

## Quick start

```sh
./build.sh          # assemble -> synth.xex (runs the build-time memory check)
./build.sh run      # assemble and launch in atari800 (PAL)
```

Requires `mads` and `atari800` on `PATH`. The `.xex` is a standard Atari binary
load file (loads at `$2000`, runs at `main`). Always run **PAL** (`atari800 -pal`)
— the pitch tables are tuned for the PAL clock.

When it boots you get the control panel up top and a drawn piano keyboard along
the bottom. Press a letter/number key to play; use the joystick to drive the
panel.

---

## Controls at a glance

| Input | Action |
|---|---|
| **Letter/number keys** | Play notes (see [Playing notes](#playing-notes)) |
| **Key `1`** | Trigger a **drum** hit (when `DRUM` > 0) |
| **Joystick Up / Down** *(or arrow keys)* | Select the previous / next panel parameter (the focused label goes inverse-video; wraps; changes page automatically; auto-repeats when held) |
| **Joystick Left / Right** *(or arrow keys)* | Decrease / increase the selected parameter (auto-repeats when held) |
| **Joystick Fire** *(or **Return**)* | While the `PRESET` parameter is selected: **save** the current sound into the selected slot |
| **Tab** / **Shift+Tab** | Jump to the next / previous page (1 → 2 → 3 → 1) |
| **Letter shortcut** | Jump straight to a parameter by its underlined letter (Shift+letter for the ones whose letter is also drawn in inverse) — see [Shortcuts](#parameter-shortcuts) |
| **START** (console) | Sequencer **play / stop** |
| **SELECT** (console) | Sequencer **record** arm (real-time record, keeps the pattern; see [Sequencer](#step-sequencer)) |
| **Shift+`<`** (CLEAR) | Wipe the sequencer pattern |
| **Space** / **Backspace** | In sequencer step entry only: enter a **rest** step / **delete** the last step |
| **Shift+S** / **Shift+G** | While `PRESET` is selected: **save** / **load** all four preset slots to / from disk (`D:SYNTH.PRE`) |
| **OPTION** (console) | **Sustain pedal** (hold to keep notes ringing) |

The joystick direction is read from the OS shadow `STICK0` (`$0278`) and the fire
button from the hardware trigger register `STRIG0` (`$D010`), so use the joystick
in **port 1**. The **arrow keys mirror the joystick** (Up/Down navigate,
Left/Right adjust) for laptop play with no joystick. The console keys are read
directly from `CONSOL`, independent of the keyboard matrix, so they work while a
note key is held. Tab, Shift+Tab, Return, Space and Backspace act **once per
press** (holding them doesn't repeat).

#### Parameter shortcuts

Each parameter's label has one **underlined letter** — press it to jump the
selection straight to that parameter (across pages). Where the natural first
letter is a piano key (W, O, R, P, T) or already taken, the shortcut is
**Shift+letter** and the letter is drawn **inverse as well as underlined** (in
the opposite video to the rest of the label, so on the focused, already-inverse
label it shows normal). Examples:
`V`→VOLUME, `C`→CLOCK, `A`→ARPEGGIO, `D`→DECAY, `G`→GLIDE, `H`→HP FILTER;
`Shift+W`→WAVEFORM, `Shift+R`→RELEASE, `Shift+T`→TEMPO, `Shift+D`→DRUM.

---

## Playing notes

The bottom two rows of the keyboard are a one-octave piano:

```
black keys:      2   3       5   6   7       9   0
white keys:    Q   W   E   R   T   Y   U   I   O   P
naturals:      C   D   E   F   G   A   B   C   D   E
```

- **White row** `Q W E R T Y U I O P` = the naturals **C D E F G A B C D E**.
- **Number row** `2 3 5 6 7 9 0` = the sharps **C# D# F# G# A# C# D#**.
- **`1`** is the **drum** trigger (not a pitch). **`4`** and **`8`** are silent —
  there is no black key between E–F or B–C, so those positions are left out,
  exactly like a real piano.

The currently-held key is highlighted on the drawn keyboard and its note name
(e.g. `C 4`, `F#5`) is shown top-right (the drum key `1` shows `DRM`). Use the
`OCTAVE` parameter to move the whole keyboard up or down by octaves.

### Polyphony (up to 4 voices)

Each new key-press is assigned to the next POKEY channel **round-robin** (over
the channels currently available) and runs its own ADSR envelope, so successive
notes ring together. The most recent key is the "held" voice (it sustains);
older notes decay and free their channel.

> **Why no real chords?** The Atari keyboard is a scanned matrix — the hardware
> only ever reports **one** key at a time, so a physically-held chord can't be
> detected. The model is *voice-allocation-on-attack*: play notes in quick
> succession (or use the [sustain pedal](#sustain-pedal) / [arpeggiator](#arpeggiator)) and they ring together.

How many notes can ring at once depends on what borrows channels:

| Setting (8-bit clock unless noted) | Melody voices |
|---|---|
| plain NORMAL / 15 KHZ | 4 |
| `DRUM` > 0 (channel 4 is reserved for the drum) | 3 |
| `HP FILTER` > 0 (channels 3 and 4 are the filter clocks) | 2 |
| `HP FILTER` > 0 **and** `DRUM` > 0 | 1 |
| **16-BIT** clock (each voice uses a channel pair) | 2 |

`DETUNE` > 0 (unison) then **halves** that again: every note takes a pair of
voices (4 → 2 notes, 3 → 1 note pair, 2 → 1 note). With only one voice left
(HP FILTER + DRUM) unison can't form a pair and `DETUNE` has no effect.

---

## The control panel

Parameters live on **three pages**, grouped by role. You don't switch pages
directly — navigating Up/Down past the end of a page moves to the next page
automatically (the page shown always follows the selected parameter), or press
**Tab** to jump straight to the next page. The selected parameter's label is
shown in **inverse video** (the focus highlight).

- **Page 1 — Voice** (params 0–11): oscillator, envelope, vibrato, arpeggiator.
- **Page 2 — FX / Patch** (params 12–15): detune, filter, glide, preset.
- **Page 3 — Sequencer / Rhythm** (params 16–18): tempo, drum, rhythm, plus the
  16-step grid and transport.

(**Shift+Tab** jumps to the previous page.)

### Full parameter reference

| # | Name | Range | Page | What it does |
|--:|------|-------|:----:|---|
| 0 | `WAVEFORM` | SQUARE / GRIT / BUZZ / NOISE | 1 | Oscillator timbre (POKEY distortion) |
| 1 | `VOLUME` | 0–15 | 1 | Envelope peak / master level |
| 2 | `OCTAVE` | −2 … +2 (−2 … +0 in NORMAL / 15 KHZ) | 1 | Transpose the keyboard by octaves |
| 3 | `CLOCK` | NORMAL / 15 KHZ / 16-BIT | 1 | Oscillator clock / range mode |
| 4 | `LFO RATE` | 0–15 | 1 | Vibrato speed (higher = faster) |
| 5 | `LFO DEPTH` | 0–15 (0 = off) | 1 | Vibrato amount (pitch wobble) |
| 6 | `ATTACK` | 0–15 | 1 | Envelope attack time (0 = instant, 15 = slow) |
| 7 | `DECAY` | 0–15 | 1 | Decay time from peak down to sustain |
| 8 | `SUSTAIN` | 0–15 | 1 | Held-note level (clamped to VOLUME) |
| 9 | `RELEASE` | 0–15 | 1 | Release time after the key lifts |
| 10 | `ARPEGGIO` | 0–15 (0 = off) | 1 | Hold-to-arpeggiate speed |
| 11 | `ARP MODE` | 0–3 (0 UP, 1 DOWN, 2 MINOR, 3 OCT — shown as the number) | 1 | Arpeggio pattern |
| 12 | `DETUNE` | 0–15 (0 = off) | 2 | Unison: each note on a detuned voice pair (fat / chorus) |
| 13 | `HP FILTER` | 0–15 (0 = off) | 2 | High-pass filter cutoff |
| 14 | `GLIDE` | 0–15 (0 = off) | 2 | Portamento (pitch glide) time |
| 15 | `PRESET` | 0–3 | 2 | Patch slot (select = load; Fire/Return = save) |
| 16 | `TEMPO` | 0–15 | 3 | Sequencer / rhythm tempo (higher = faster) |
| 17 | `DRUM` | 0–15 (0 = off) | 3 | Drum decay / enable |
| 18 | `RHYTHM` | 0–15 (0 = off) | 3 | Auto drum-machine rate |

Both arpeggiator controls (`ARPEGGIO`, `ARP MODE`) live on the Voice page; all
the beat controls (`TEMPO`, `DRUM`, `RHYTHM`) live on the Sequencer page with the
step grid, since that's where you build rhythms.

`DECAY`/`RELEASE` are **frames-per-level-step minus one**: the envelope moves one
level (of 16) every `value + 1` frames, so 0 is fastest (1 frame/step) and 15 is
slowest (16 frames/step). `ATTACK` is different: **`ATTACK 0` is instant** (the
note starts at full VOLUME), and `ATTACK n` rises one level every `n` frames. At
PAL 50 fps a full 0→15 attack is ~0.3 s at `ATTACK=1` and ~4 s at `ATTACK=15`.

---

## Features in depth

### Waveforms (`WAVEFORM`)

Four POKEY oscillator timbres:

- **SQUARE** — the *pure-tone* distortion (a divided square wave with odd
  harmonics). The boot default (preset INIT).
- **GRIT** — the 5-bit poly distortion: the tone is gated by POKEY's 31-step
  poly counter, giving a gritty, lower, "engine" timbre. (This slot used to be
  PURE, which was the same POKEY distortion as SQUARE.)
- **BUZZ** — the 4-bit poly distortion: a buzzier, harmonically richer tone.
- **NOISE** — a poly-counter pseudo-random tone. POKEY "noise" is a periodic poly
  pattern, *not* white noise — it's semi-tonal but clearly noisier than the pure
  waves. Good for percussion-ish and effect sounds.

### `VOLUME` and `OCTAVE`

- **VOLUME** sets the envelope's peak level (the channel's POKEY volume nibble).
  Louder = higher; 0 is silent.
- **OCTAVE** transposes the keyboard ±2 octaves (centre = no shift). It affects
  *new* notes — a note already ringing keeps its pitch when you change octave.
  In the 8-bit clock modes (NORMAL / 15 KHZ) it stops at **+0**: above that the
  8-bit dividers get so small that neighbouring keys share one divider and play
  the same, out-of-tune pitch. Switching CLOCK from 16-BIT to an 8-bit mode pulls
  a higher OCTAVE down to +0. The full +1/+2 range is available in 16-BIT.

### ADSR envelope (`ATTACK` / `DECAY` / `SUSTAIN` / `RELEASE`)

Every voice runs a classic four-stage envelope:

- **ATTACK** — rise from 0 to VOLUME when the key is struck (`ATTACK 0` = jump
  straight to VOLUME, for percussive sounds).
- **DECAY** — fall from the peak down to the SUSTAIN level.
- **SUSTAIN** — the level held while the key (or sustain pedal) is down.
  Internally clamped to `min(SUSTAIN, VOLUME)` — sustain can't exceed the peak.
- **RELEASE** — fall to silence after the key lifts.

Set short ATTACK/RELEASE for plucky/percussive sounds, long ones for pads.
SUSTAIN at 0 gives a pluck (decays to silence even while held); SUSTAIN near
VOLUME gives an organ-like hold.

### `DETUNE` — unison / chorus

With `DETUNE` > 0 the synth plays in **unison**: every note sounds on a **pair**
of voices, the first in tune and the second pulled slightly **flat** — by
`DETUNE × AUDF / 512` (an amount proportional to the note's pitch, roughly 0–3 %).
The two copies **beat** against each other for a thick, chorused sound, and
higher `DETUNE` beats faster. 0 = off (one voice per note, perfectly in tune).

Because each note takes two voices, **unison halves the polyphony** (4 voices →
2 notes; with `DRUM` on → 1 note pair; see [Polyphony](#polyphony-up-to-4-voices)).
It works with GLIDE (both voices glide together), ARP, the sequencer and in
**16-bit** mode (where the two 16-bit voices become one fat note).

### LFO / vibrato (`LFO RATE`, `LFO DEPTH`)

A triangle LFO (a phase accumulator) adds a small ± pitch offset to every
sounding voice each frame:

- **LFO DEPTH** sets the amount (the pitch swing). 0 = off (instantly flat).
- **LFO RATE** sets the speed, **independently of the depth**: 0..15 ≈ 0.2 Hz …
  10.5 Hz (the phase step per frame comes from a 16-entry table).

The offset is **scaled to the note's own pitch** in every clock mode (in 8-bit
modes `offset × AUDF / 128`; in 16-bit `offset × (AUDF16 >> 6)`), so a given
DEPTH gives a consistent vibrato across the keyboard, and the result is clamped
so a deep vibrato on a high note **never wraps** the divider. (On the very
highest 8-bit notes the divider is so small that a shallow depth can round to
no wobble at all.)

### Glide / portamento (`GLIDE`)

With `GLIDE` > 0 the synth becomes **monophonic** and a new note **glides** from
the still-sounding pitch to the new one instead of jumping. Every `GLIDE` frames
the pitch moves `max(1, distance / 8)` AUDF units toward the target, so big
intervals glide quickly at first and settle smoothly (higher `GLIDE` = slower
glide). Glided notes are **legato** — the envelope is not restarted (a note in
its release re-attacks from its current level; after the previous note has died
away completely the next one simply starts at its own pitch). 0 = off (normal
polyphonic, instant pitch). Great for lead lines and slides. NORMAL / 15 KHZ
only: in 16-bit `GLIDE` is struck through and inert (notes keep using both
16-bit voices). With `DETUNE` > 0 the unison pair glides together.

### Arpeggiator (`ARPEGGIO`, `ARP MODE`)

Hold a key with `ARPEGGIO` > 0 and the synth cycles a 4-note chord pattern built
from the held note, one step every `16 − ARPEGGIO` frames (so higher = faster).

`ARP MODE` selects the pattern (intervals from the held root). The panel shows
the mode as its **number** 0–3:

| Mode | Pattern | Sounds like |
|---|---|---|
| **0 UP** | root, +4, +7, +12 | major arpeggio ascending |
| **1 DOWN** | +12, +7, +4, root | major arpeggio descending |
| **2 MINOR** | root, +3, +7, +12 | minor arpeggio ascending |
| **3 OCT** | root, +12, root, +12 | octave bounce |

Set `ARPEGGIO = 0` to play notes directly. (Like the rest, it's
hold-to-arpeggiate, since the keyboard reports one key.) The arpeggiator drives
the live-key gate only, so it doesn't chop a pattern the sequencer is playing,
and the drum key `1` is never arpeggiated.

### Clock / range modes (`CLOCK`)

Three oscillator modes, each with its own tuning and channel layout:

- **NORMAL** — 64 kHz POKEY clock, 8-bit dividers, **4 voices**. The default.
  Note: the chromatic table is tuned for the 15 kHz/16-bit clocks, so in NORMAL
  every note actually sounds **two octaves above** its displayed name (the note
  readout compensates and shows the real octave). OCTAVE is capped at +0 here
  (the 8-bit dividers can't tune higher).
- **15 KHZ** — 15 kHz clock, 8-bit, 4 voices. Two octaves lower than NORMAL,
  with its own pitch table (in tune to a few cents in the low/mid range; the
  8-bit divider still gets coarse at the top).
- **16-BIT** — joins channel pairs (CH1+CH2, CH3+CH4) into 16-bit dividers
  clocked at 1.79 MHz. **Accurately tuned across the whole range** (within a
  couple of cents), but **2 voices** (each voice uses a channel pair). Use this
  when you want correct, wide-range pitch. Trade-off: `HP FILTER`, `GLIDE`,
  `DRUM` and `RHYTHM` are **inert** in 16-bit and drawn struck through on the
  panel (no spare channels). `LFO` and `DETUNE` still work.

### High-pass filter (`HP FILTER`)

POKEY's hardware high-pass: with `HP FILTER` > 0, channel 1 is high-passed
using channel 3 as its cutoff clock, and channel 2 using channel 4. Higher values
raise the cutoff, removing more low end and brightening the tone. 0 = off.

Trade-offs: channels 3 and 4 become the (silent) filter clocks, so notes use
**only voices 0 and 1 — and both are filtered** (2-voice). With `DRUM` also on,
channel 4 belongs to the drum, so only voice 0 is filtered and the synth is
**mono**. It's disabled in 16-bit mode (channels 3/4 are part of a pair there).

### Drum voice (`DRUM`, `RHYTHM`)

A noise-percussion hit on channel 4, separate from the melodic voices. `DRUM`
enables it and sets the **decay length** (0 = off; higher = longer ring). While
`DRUM` > 0 (in 8-bit modes) channel 4 is **reserved** for the drum, so melody
notes get 3 voices. Both
drum controls live on the **Sequencer page** with the step grid. Once
`DRUM` > 0, fire it **three ways**:

1. **Live** — press key **`1`**. Each press is an instant drum hit; the `DRUM`
   knob changes how long it rings.
2. **Auto drum-machine** — turn up **`RHYTHM`** (with `DRUM` > 0). The drum
   pulses automatically every `16 − RHYTHM` beats (higher = more frequent).
   0 = off. While the sequencer is **playing**, a beat is one sequencer step, so
   the drum is locked to the pattern (and restarts on step 0 when you press
   START); when it's stopped, RHYTHM free-runs at `TEMPO`. This is the "turn a
   knob and immediately hear a beat" control.
3. **Sequenced** — record drums into the [sequencer](#step-sequencer) (see *drum
   lane* below): pressing `1` while recording lays down drum steps that play back
   in your pattern.

The drum (and RHYTHM) is silenced in 16-bit mode (channel 4 is part of a pair
there).

### Sustain pedal (OPTION)

Hold the **OPTION** console key and notes keep ringing instead of releasing — so
you can tap several notes in succession and hold them as a chord, then let OPTION
go to release them all. It's independent of the key matrix, so it works while a
note key is down (where a second *key* couldn't be detected).

### Step sequencer

A 16-step pattern sequencer on the **Sequencer page** (page 3 — navigate to
`TEMPO`/`DRUM`/`RHYTHM`, or press Tab, to see the step grid). Steps hold a note, a
rest, a tie, or a drum. Each step is drawn with its own glyph: **♪** note,
**`X`** drum, **`-`** tie, **`·`** rest, and a **↓** head marks the active step.

**Transport (console keys):**

- **START** — play / stop.
- **SELECT** — record arm (keeps the pattern).
- **Shift+`<`** (the Atari CLEAR key) — wipe the pattern.

**Recording — two modes:**

- **Real-time record** — press **SELECT** alone. This starts the clock (from
  step 0 if it was stopped; if the loop is already playing it punches in without
  restarting it) and records the notes you play *in time* onto the steps under the
  play head (a one-step lead-in lets the first note land on step 0). Holding a
  note records it as one struck note followed by **ties** (so it sustains on
  playback instead of re-striking). While still armed, the loop keeps cycling
  and you can **overdub** on later passes: a newly *struck* note overwrites the
  step under the head, while a *held* note only fills rests (it never wipes a
  note already recorded). Press SELECT again to punch out (the loop keeps
  playing). Arming **keeps** the existing pattern, so you can punch in again
  later and layer more takes (melody first, drums on the next take, …). Press
  **Shift+`<`** (CLEAR) to start over with an empty pattern.
- **Step entry** — while armed, press **START** to *stop* the clock. Now each key
  you press writes **one step** and advances the write head, growing the loop
  length. The write head starts right after the existing steps (at step 0 for an
  empty or full 16-step pattern). **Space** enters a **rest** step and **Backspace** deletes the last
  step (the hint line shows `SPACE=REST   BACKSPACE=UNDO`). (`REC` armed + clock
  stopped = step entry.)

**Playback** loops over the recorded length at `TEMPO`. The step interval is
`(16 − TEMPO) × 2 + 2` frames at PAL 50 fps, so `TEMPO` 0 = 34 frames/step
(≈ 88 steps/min), the default 8 = 18 frames (≈ 167 steps/min) and 15 = 4 frames
(750 steps/min).

The sequencer and the live keyboard have **separate voice gates**: you can hold
a live note over a playing pattern (rest steps don't cut it off), and playing
along doesn't silence the pattern. New notes are allocated *around* the other
owner's voice, so a pattern step never takes over (re-pitches) the note you are
holding, and vice versa — unless there is only one voice/pair to go round
(HP FILTER + DRUM, or 16-BIT + DETUNE), where the newest note wins.

**Step types** (what a stored step does on playback):

- **note** — (re)strikes that pitch through the normal voice/envelope path.
- **rest** — releases the sequencer's note (silence; a live note you're holding
  keeps ringing).
- **tie** — lets the previous note keep ringing (no re-strike — no "blip").
- **drum** — fires a drum hit (the *drum lane*). Recorded by pressing key `1`
  during recording.

Each step holds **one** value, so a drum hit on a note's step replaces that
note. To combine melody and drums, tap `1` on the empty steps between notes
(melody on one take, drums on the next — re-arming keeps what you recorded).

### Presets (`PRESET`)

Four patch slots, seeded with factory patches (INIT / PAD / LEAD / ARP) at boot.
The boot sound **is** slot 0 INIT (SQUARE, VOLUME 10, OCTAVE +0, CLOCK NORMAL,
LFO RATE 8 / DEPTH 0, ATTACK 0, DECAY 2, SUSTAIN 8, RELEASE 3, TEMPO 8, all
effects off).

- **Load** — selecting a slot with the `PRESET` knob loads it live (all the sound
  parameters change to that patch).
- **Save** — while `PRESET` is the selected parameter, press the **joystick fire
  button** (or **Return**) to save the current sound into the selected slot.

Presets store **all 18 sound parameters** (everything except the `PRESET` selector
itself) — including `TEMPO`, `DRUM` and `RHYTHM`. A slot's name (INIT / PAD / LEAD
/ ARP) is shown in place of a value, and a brief `SAVED` flash confirms a save.

**Disk presets.** The bank lives in RAM, so it's lost at power-off. To keep it,
select `PRESET` and press **Shift+S** to write all four slots to `D:SYNTH.PRE`
(76 bytes: a `SYN1` header + 4 × 18 values), or **Shift+G** to read them back
(the selected slot is applied at once). The PRESET cell flashes `WROTE`, `READ`
or `ERROR`. Needs a DOS with a `D:` handler (e.g. boot DOS 2.5 and load the synth
from it). With no DOS / no disk you get `ERROR` and the bank is untouched; a file
without the `SYN1` header is refused, and every loaded value is clamped to its
parameter's range. The sound pauses for the second or two the drive needs.

### On-screen readouts

- **Note name** (top-right) — the note currently playing, e.g. `C 4`, reflecting
  the actual sounding octave in the current clock mode (`DRM` for the drum key).
- **VU meters** — per-voice level bars, so you can see each voice's envelope.
- **Knobs / switches** — values are drawn as 16-position knobs; WAVEFORM is a row
  of waveform icons with the active one boxed; CLOCK shows the mode name; ARP
  MODE shows its number (0–3); PRESET shows the slot name.
- **Hint line** (just above the keyboard) — context keys: `TAB=NEXT PAGE   OPTION=HOLD`
  by default, `START=PLAY  SELECT=REC  SHIFT+<=CLEAR` on the Sequencer page,
  `SPACE=REST   BACKSPACE=UNDO` in step entry, `RETURN=SAVE  SHIFT+S/G=DISK SAVE/LOAD`
  on PRESET.
- **Colour** — the screen has three colour bands (blue title, green panel, neutral
  keyboard; set by a display-list interrupt). The focused parameter's label sits on
  an orange bar and, on the Sequencer page, a blue bar marks the playing step —
  both are player/missile graphics laid under the hi-res text.

---

## Recipes

- **Organ** — WAVEFORM SQUARE, ATTACK 0, DECAY 2, SUSTAIN 15, RELEASE 2. Hold notes
  (or use OPTION) for sustained chords.
- **Pluck/lead** — WAVEFORM SQUARE, ATTACK 0, DECAY 4, SUSTAIN 6, RELEASE 3, a
  little LFO DEPTH for vibrato.
- **Fat / chorus** — DETUNE 4–10: every note becomes a beating unison pair (2
  notes of polyphony). Low notes give the nicest slow chorus.
- **Glide lead** — GLIDE 6–10; play legato lines and hear the pitch slide.
- **Pad** — WAVEFORM SQUARE, slow ATTACK (6+) and RELEASE (8+), SUSTAIN high, a slow
  LFO (low RATE, mid DEPTH), some DETUNE; hold with OPTION.
- **Bright lead** — NORMAL clock, HP FILTER 6–10 to thin the lows (2-voice), a
  little LFO DEPTH. (HP FILTER and GLIDE don't work in 16-BIT.)
- **Drum beat** — DRUM 6–10, then RHYTHM 8–15 for an auto pulse, or tap key `1`,
  or record drum steps in the sequencer between the melody notes.
- **Arp riff** — hold a key, ARPEGGIO 6–10, try the ARP MODE patterns (0 UP,
  1 DOWN, 2 MINOR, 3 OCT).

---

## How it works

### Frame loop (PAL, 50 Hz)

Once per video frame the main loop runs, in order: wait for VBL → PMG tick
(focus bar / playhead position) → **mode sync**
→ clear the keyboard status latches (`SKRES` + `SKCTL`) → read keyboard → read
console → read nav-keys (arrows / Tab / Return / Space / Backspace / letter
shortcuts) → trigger voices → drum-key → input (panel) → preset tick → "SAVED"
flash tick → **mode sync again** → LFO tick → arp tick → sequencer tick →
drum-beat tick → **update sound** → drum tick → update display.
`mode_sync` caps OCTAVE at +0 in the 8-bit clock modes, derives this frame's voice limits (2 voices in 16-bit; how many
voices a new note may use with DRUM / HP FILTER; unison on/off) and silences all
voices on a CLOCK change. It runs again after the input handlers so the engine
never runs a frame with stale limits — switching into 16-BIT used to run the
16-bit output for 4 voices for one frame, writing past the audio registers into
`SKCTL`/`IRQEN` (a POKEY reset plus stray IRQ enables).
`update_sound` is where the envelopes advance and the POKEY registers get
written; the drum overrides channel 4 last. One frame = 20 ms, which is the unit
of all envelope and sequencer timing.

### Sound generation (POKEY)

Each voice maps to a POKEY channel (`AUDF`/`AUDC`). Per frame, `update_sound`:

- computes `sus_clamp = min(SUSTAIN, VOLUME)`;
- gates each voice by the live key (`held_voice`), the sequencer (`seq_voice`),
  the unison partner, or the sustain pedal, and runs its ADSR state machine;
- emits, for each sounding voice, `AUDF = pitch (+ portamento glide) + LFO offset
  (+ detune offset on the odd voice of a unison pair)`, both offsets scaled to
  the note and clamped, and `AUDC = waveform distortion | level`;
- sets the global `AUDCTL` for the clock mode (and OR-s in the high-pass bits
  when the filter is on).

Pitch comes from PAL chromatic tables: an **8-bit** divider table (`chromatic`)
for NORMAL/15 kHz, and a **16-bit** divider table (`chrom16_lo`/`hi`) for 16-bit
mode. POKEY channel frequency ≈ `clock / (2 × (divider + 1))`; PAL clocks are
64 kHz = 63337 Hz, 15 kHz = 15557 Hz, 1.79 MHz = 1773447 Hz.

The drum is a separate subsystem on channel 4 (white-noise distortion + its own
fast decay), and the high-pass filter borrows channel 3 (and channel 4 when the
drum is off) as silent cutoff clocks.

### Panel (table-driven)

Every parameter is one entry across a set of descriptor tables (`p_kind`,
`p_scan`, `p_lblcol`, `p_knobcx`, `p_numcol`, `p_vaddr`, `p_lblptr`) plus
`param_lo/hi/max/maxp1` for the joystick adjust+clamp. `update_display` walks the
current page's entries and draws by kind (knob / octave / waveform / clock).
Navigation (`cur_param`) is a single linear ring over all parameters; the index
order equals the visual layout order, and the page is derived from the index.
Adding a feature = a few table rows + its engine code.

### Display (GR.8 bitmap)

ANTIC mode `$0F` (320×192, 1bpp) via a custom display list with two LMS regions
(`$4000`/`$5000`) spanning the 4 KB boundary; a runtime line-address table hides
the split. Everything is drawn with bitmap primitives (ROM-font text, circle
knobs with a 16-position pointer, waveform icons, the piano keyboard). Redraw is
**diff-based** (only widgets whose value changed) so there's no flicker. The
display list sits at a fixed 1 KB-aligned address (`$3C00`) within one 1 KB block
(ANTIC's DL counter is 10-bit).

### Input

Keyboard is polled raw via `KBCODE` gated by `SKSTAT` bit 2 (no CIO), so it
responds in real time and tracks release. POKEY IRQs are **disabled**
(`IRQEN`/`POKMSK` = 0) in the shipping build, and `SKRES`/`SKCTL` are rewritten
every frame — both verified necessary on real hardware (the OS keyboard IRQ made
periodic clicks and desynced the keyboard; 16-BIT mode wedged the keyboard
without the per-frame reset). The joystick uses the OS shadow (`STICK0`,
`$0278`) with edge detection and auto-repeat; the fire button is the hardware
register `STRIG0` (`$D010`); the
console keys are read from `CONSOL` (edge-triggered for START/SELECT, level for
OPTION).

### Memory map (high level)

- Code + tables: `$2000`–`$3B84` (nearly full — new code goes in the high segment)
- Display list + step glyphs + text + pitch tables (`chromatic`, `chrom15`,
  `chrom16_lo/hi`, BUZZ/GRIT dead-divider bitmaps): `$3C00`–`$3FCE`
- Framebuffer: `$4000`–`$5FFF` (two LMS regions, FB1 `$4000` / FB2 `$5000`)
- Line-address table: `$6000`–`$617F`
- Preset bank: `$6180`–`$61C7` (4 × 18 bytes; it used to sit at `$0700`, inside
  DOS 2.x's FMS area)
- High segment: `$6200`–`$667E` — voice allocator, progressive page redraw +
  hint line, CLEAR key, disk presets (CIO, IOCB #1), 16-bit dead-divider dodge,
  15 KHZ table lookup, DLI + PMG colour
- PM graphics: `$6800` (PMBASE, single-line; players 0–2 at `$6C00`–`$6EFF`)
- Work variables: page 6 (`$0600`–`$06F1`, zeroed at start-up; the LFO phase lives at `$0665`)

`build.sh` runs a build-time memory check (`tools/memcheck.py`) that fails the
build on segment overlaps, code/data loaded into a runtime-only region
(framebuffer, line table, preset bank, PM graphics) or a display list crossing
a 1 KB boundary.

---

## Known behaviors & limitations

- **NORMAL clock sounds two octaves above the note name's nominal pitch** (the
  chromatic table is tuned for the 15 kHz / 16-bit clocks). The on-screen note
  readout shows the real octave. Use **16-BIT** for accurate concert-pitch
  tuning.
- **8-bit modes stop at OCTAVE +0** — above that the 8-bit divider can't
  resolve a semitone. 16-bit mode is in tune across the whole range.
- **POKEY "NOISE" is a periodic poly pattern, not white noise** (semi-tonal).
- **16-bit mode is 2-voice** (channel pairs); NORMAL/15 kHz are 4-voice, minus
  the channels DRUM (3 voices) and HP FILTER (2 voices; 1 with DRUM) borrow.
- **DETUNE halves the polyphony** — each note is a unison pair of voices.
- **DETUNE in the 8-bit modes is coarse.** The partner is offset by whole AUDF
  steps, and at the default octave one step is already 57–89 cents, so DETUNE
  1–8 rounds to *no* offset on most keys there (the partner is then muted to avoid
  phase cancellation — the note still uses two voices). Low octaves detune more
  finely; for a real chorus use **16-BIT**, where the offset scales with the pitch.
- **HP filter turns channels 3/4 into filter clocks** — notes use voices 0 and 1
  only (both filtered); with DRUM on it's mono; disabled in 16-bit.
- **BUZZ / GRIT dead dividers.** A poly distortion goes silent (or turns into a
  plain square) whenever the channel period is a multiple of the poly's length —
  15 clocks for BUZZ, 31 for GRIT. In NORMAL mode that includes the Q-key C at
  the default octave (AUDF 29) for BUZZ; in 16-BIT it hit BUZZ notes 3/15/27 and
  GRIT note 33. In every clock mode the synth moves such a note one divider step
  — a base voice sharper, a unison partner flatter, so the two never collide. In
  16-BIT that step is inaudible; in the 8-bit modes the dividers are small, so on
  a few BUZZ notes it is up to about a semitone (an 8-bit resolution limit).
- **Page changes draw progressively** (panel cleared in chunks, then one label
  and one widget per frame — about half a second for the 12-control page) so the
  frame never overruns and the sequencer / arpeggiator / envelopes keep exact
  time while you flip pages, scroll or load presets.
- **LFO vibrato is quantised in 8-bit** (whole AUDF steps): at the default octave
  small DEPTH values are inaudible and the first audible ones swing to one side.
- **During disk I/O** the title band may briefly turn black (the OS skips the
  colour-shadow copy while the drive works) — it comes back by itself.
- **VU meters move one level per frame** (ballistics), so they trail an instant
  attack by a few frames — this keeps the per-pixel meter drawing inside the
  frame budget.
- **`DRUM`, `RHYTHM`, `GLIDE` and `HP FILTER` are disabled in 16-bit mode** (the
  channel pairing leaves no spare channels) — they're struck through on screen.
  `LFO` and `DETUNE` still work in 16-bit (offset scaled to the note).
- **No true held chords** from the keyboard (scanned matrix reports one key) —
  use succession + sustain pedal, or the arpeggiator/sequencer.
- Tuned for **PAL**; on NTSC the pitch is ~1% sharp (regenerate the tables from
  the NTSC base if exact tuning matters).

---

## Testing

The synth is verified — code *and* audio — by an extensive headless test
framework that drives the emulator (AltirraSDL) via AltirraBridge, captures real
PCM and analyses it, and checks per-frame register/level timelines. It covers
every feature at register, timeline, and quantitative-acoustic levels (exact Hz /
ms / cents, full-range tuning sweeps, rhythm-from-audio, multi-stage user
workflows, and unusual/edge scenarios).

```sh
python3 -m tools.synthtest.run            # run everything
python3 -m tools.synthtest.run acoustic   # one group
python3 -m tools.synthtest.run --no-audio # skip PCM capture (timeline only)
```

See **`tools/synthtest/README.md`** for the full framework documentation.
The harness builds and boots a test binary, `synth_emu.xex`, assembled with
`-d:EMU_KBD_IRQ=1` (keyboard IRQ on, which the emulator's key injection needs);
the shipping `synth.xex` keeps POKEY IRQs off. A full run with audio takes
~11 minutes. (`tools/verify_synth.py` is the older single-file harness —
legacy and no longer maintained; see `TESTING.md`.)

---

## Files & development

- `synth.asm` — the entire synth (single source file).
- `build.sh` — assemble (`./build.sh`) / assemble + run (`./build.sh run`).
- `tools/memcheck.py` — build-time memory-map check (wired into `build.sh`).
- `tools/synthtest/` — the test framework (see its README).
- `synth.xex` / `synth.lst` — build outputs (executable + MADS listing).
- `synth_emu.xex` / `synth_emu.lst` — test-only build (`-d:EMU_KBD_IRQ=1`) made
  by the test harness; never ship it (it dead-keys real hardware).

**Adding a parameter** (recipe): extend `NPARAM`; add an entry to every parallel
table (`param_lo/hi/max/maxp1` and the `p_*` descriptor tables — keep index order
== visual order); add a `txt_` label; allocate a work variable (new ones go after
the existing page-6 block — the first free byte is `$06E7` — clear of the
`prev_disp` array); default it
in `init`;
implement the engine tick; then add coverage in `tools/synthtest`. `build.sh`'s
memcheck guards the memory layout as the variable block grows.
