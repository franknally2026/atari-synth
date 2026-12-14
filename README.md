# Atari POKEY Synth

**A real-time, keyboard-playable synthesizer and groovebox for the 8-bit Atari
XL/XE** — written from scratch in 6502 assembly, running on the stock POKEY
sound chip, with a hi-res control panel of knobs, meters and a lit piano.

<p align="center">
  <img src="docs/img/02_voice_playing.png" width="672"
       alt="The Voice page while a note plays: knobs for every parameter, the ADSR picture, level meters, the NOTE readout and the lit piano key">
</p>

Turn the computer's keyboard into a piano, shape the sound with an envelope,
LFO, glide, unison detune, a pitch envelope, an arpeggiator and POKEY's own
high-pass filter, then build a 16-step loop with drums under it — all live, at
50 frames a second, on a machine from the early 1980s. It is loosely inspired
by softsynths like Surge XT: a tiny subset, running on real hardware.

> **Just want to play it?** The hands-on manual walks you through your first
> notes, sound design, recording a beat and saving your work:
> **[English](USER_GUIDE_EN.md)** · **[Polski](USER_GUIDE_PL.md)**.
> This README shows what the synth is and how it looks, then serves as the
> technical reference (every parameter, the architecture).

---

## Contents

1. [Highlights](#highlights)
2. [A tour of the screens](#a-tour-of-the-screens)
3. [Hear it](#hear-it) — short videos with sound
4. [Quick start](#quick-start)
5. [Controls at a glance](#controls-at-a-glance)
6. [Playing notes](#playing-notes)
7. [The control panel](#the-control-panel) — the 3 pages and all 25 parameters
8. [Features in depth](#features-in-depth) — what each does and how to use it
9. [Recipes](#recipes) — building specific sounds
10. [How it works](#how-it-works) — architecture, POKEY, timing, memory
11. [Known behaviors & limitations](#known-behaviors--limitations)
12. [Testing](#testing)
13. [Files & development](#files--development)

---

## Highlights

- **A playable instrument, not a tracker.** Press a key and it sounds, the same
  frame. Up to **4 voices** of polyphony, each with its own ADSR envelope, a
  sustain pedal on OPTION, and a one-octave piano drawn on screen that lights up
  the key that is sounding.
- **A real sound-design kit on a 1979 chip.** Four POKEY waveforms (SQUARE,
  GRIT, BUZZ, NOISE); an LFO with 4 shapes routed to pitch, volume or filter;
  a pitch envelope for plucks and zaps; unison **DETUNE** for a fat chorus;
  **GLIDE** portamento; a 4-mode **arpeggiator**; POKEY's hardware **high-pass
  filter**.
- **Four clock modes.** 4-voice 8-bit (NORMAL, 15 KHZ) for polyphony and grit,
  **16-BIT** for accurately tuned pitch (within a couple of cents) across the
  whole range, or **MIXED**: one 16-bit voice, just as well tuned, plus the drums.
- **A groovebox built in.** A 16-step sequencer with a separate **drum lane**
  (kick, snare, hat), real-time recording with a one-bar count-in and
  metronome, step entry, overdub, **swing**, **accents** and live **transpose**
  (re-root the loop from the keyboard while it plays) — plus an instant
  auto-beat (`RHYTHM`) for when you just want a pulse.
- **A panel that looks like a synth.** A 320×192 bitmap screen with knobs,
  waveform icons, an envelope picture, per-voice level meters and a step grid,
  coloured with display-list interrupts and player/missile graphics (a title
  bar that pulses on the beat, a moving playhead, a highlighted focus bar).
- **Many ways to drive it.** Joystick, arrow keys, one-letter shortcuts to any
  parameter, a **paddle as a real knob**, and a built-in **help page**.
- **A MIDI song player.** Pick a song from a menu of the songs on your disk
  (classics by Grieg, Bach, Mozart, Chopin and Vivaldi come ready to play,
  each in its written key, every note within 1.2 cents of true pitch); any MIDI file can be converted on
  the PC, with a check that its notes stay in tune on POKEY. The melody plays
  through your current patch, so **you turn the knobs while the song plays**
  and hear the change at once; a separate bass part plays along.
- **Keep your work.** Four patch presets (INIT / PAD / LEAD / ARP) and a disk
  file that stores all four sounds **and** your pattern.
- **Verified on real hardware and by ear.** Developed against a real PAL Atari
  as well as the emulator; tested by a headless harness that records the
  emulator's audio and measures pitch, timing and timbre (206 scenarios), plus
  95 emulator-free checks on every build. NTSC machines are detected and
  compensated for (checked in simulation so far).

---

## A tour of the screens

The screen is split the same way on every page: a **title bar** with the
**NOTE** readout and the level meters, the **panel** for the current page, a
red **hint line** that always shows the keys that matter right now, and the
**piano keyboard**. Parameters live on three pages — **Voice**, **FX / Patch**
and **Sequencer** — and you move between them with the joystick (or arrows),
**Tab**, or a parameter's shortcut letter.

### Page 1 — Voice

<p align="center">
  <img src="docs/img/01_voice_page.png" width="560" alt="The Voice page at boot with the INIT patch">
</p>

This is what you see at start-up. Left column: the oscillator (`WAVEFORM`,
shown as a row of icons with the active one boxed; `VOLUME`; `OCTAVE`; `CLOCK`)
and the LFO. Right column: the **ADSR envelope** and the arpeggiator. The small
picture between the columns is the envelope's shape, redrawn as you turn
`ATTACK`, `DECAY`, `SUSTAIN`, `RELEASE` or `VOLUME`. The selected parameter's
label sits on an **orange bar**; each label has one underlined letter — its
shortcut key.

The picture at the top of this README is the same page with the **PAD**
preset loaded and a note held: a slow attack and high sustain give the
trapezoid envelope, the meters under the title show the sounding voices, the
NOTE field reads `A 6`, and the key being played is lit on the piano.

### Page 2 — FX / Patch

<table>
  <tr>
    <td><img src="docs/img/03_fx_page.png" width="400" alt="The FX / Patch page with DETUNE, GLIDE, an LFO routed to volume and a pitch envelope"></td>
    <td><img src="docs/img/06_fx_16bit.png" width="400" alt="The FX / Patch page in 16-BIT mode: HP FILTER and GLIDE are struck through"></td>
  </tr>
  <tr>
    <td>Effects dialled in: unison <code>DETUNE</code>, <code>GLIDE</code>, the LFO routed to <b>VOLUME</b> (tremolo) with a <b>RAMP</b> shape, and a <code>PITCH ENV</code>. <code>PRESET</code> is selected, so the hint line shows how to save a patch or write the bank to disk.</td>
    <td>The same page in <b>16-BIT</b> clock mode: <code>HP FILTER</code> and <code>GLIDE</code> are <s>struck through</s> because 16-bit pairs up the channels they need (<code>DRUM</code> and <code>RHYTHM</code> on page 3 likewise).</td>
  </tr>
</table>

### Page 3 — Sequencer

<p align="center">
  <img src="docs/img/sequencer.gif" width="560" alt="Animated: the sequencer playing a 16-step pattern with a drum lane">
</p>

The beat page: `TEMPO` (in BPM), `DRUM`, `RHYTHM` and `SWING` on top, and the
**16-step grid** below. The top row is the note lane (♪ note, `-` tie, `·`
rest), the row under it the drum lane (`K` kick, `S` snare, `H` hat; an
**inverse** cell is an accented step). The **arrow** and the blue bar mark the
step that is playing, the title bar pulses on each beat, and the piano key of
the sequencer's note lights up in blue. START plays and stops, SELECT arms
recording.

<table>
  <tr>
    <td><img src="docs/img/04_sequencer.png" width="400" alt="The sequencer page while a pattern plays"></td>
    <td><img src="docs/img/05_step_entry.png" width="400" alt="Step entry: record armed with the clock stopped"></td>
  </tr>
  <tr>
    <td><b>Playing.</b> The hint line lists the transport keys: START play, SELECT record, <code>X</code> transpose, Shift+<code>&lt;</code> clear.</td>
    <td><b>Step entry</b> (record armed, clock stopped): every key you press writes one step at the blue write head. Space adds a rest, Backspace undoes, holding OPTION accents the step.</td>
  </tr>
</table>

### Help page

<p align="center">
  <img src="docs/img/07_help.png" width="560" alt="The help page listing every key">
</p>

Press **HELP** (XL/XE) or **`?`** at any time for every key on one screen; any
other key goes back to the panel. A playing pattern keeps playing behind it.

> The screenshots are taken from the emulator by `python3 -m tools.readme_shots`
> (see [Files & development](#files--development)), so they can be regenerated
> whenever the panel changes.

---

## Hear it

Short videos of the synth playing, screen and sound together, recorded from the
emulator (the POKEY output as the emulator renders it, loudness-normalised).
Click one to open it on GitHub, or download it.

| Video | What you hear | Settings |
|---|---|---|
| [**Pad chords**](docs/media/01_pad_chords.mp4) | Four chords (C, Am, F, G) built a note at a time under the sustain pedal: slow attack, long release, gentle vibrato. | `PRESET` PAD, `CLOCK` 15 KHZ, OPTION held |
| [**Glide lead**](docs/media/02_lead_glide.mp4) | A legato melody where every note slides into the next, with vibrato. | `PRESET` LEAD with `HP FILTER` off, `CLOCK` 15 KHZ |
| [**Arpeggiator**](docs/media/03_arpeggiator.mp4) | One held key per chord; the arpeggiator plays UP, DOWN, MINOR and OCT in turn. | `PRESET` ARP, `CLOCK` 15 KHZ |
| [**Four waveforms**](docs/media/04_waveforms.mp4) | The same phrase on SQUARE, GRIT, BUZZ and NOISE — POKEY's four timbres. | INIT, `CLOCK` 15 KHZ |
| [**Unison detune**](docs/media/05_detune_16bit.mp4) | A held note dry, then with `DETUNE` 6 and 12: the two voices beat into a chorus. | `CLOCK` 16-BIT |
| [**Sequencer beat**](docs/media/06_sequencer_beat.mp4) | A 16-step riff with kick / snare / hat and accents; then `SWING` 10, then transposed up a fourth and a fifth and back. | 120 BPM, `DRUM` 8 |
| [**Song: In the Hall of the Mountain King**](docs/media/07_song_mountain_king.mp4) | The [song player](#midi-song-player) with Grieg's whole piece from the disk, in its written key: melody + bass (down to B0, 31 Hz), speeding up from 100 to 200 BPM. | `SONG` KING, 16-BIT |
| [**Song: Toccata in D minor**](docs/media/08_song_toccata.mp4) | Bach's opening, mordents and all, on an organ patch. | `SONG` TOCCAT, 16-BIT |
| [**Turning the knobs while it plays**](docs/media/09_song_experiment.mp4) | Vivaldi's *Spring* while the knobs move: BUZZ, vibrato, GRIT, a pitch envelope, a long release, the melody up an octave, the bass off and on, 200 BPM. | `SONG` SPRING |
| [**More songs (medley)**](docs/media/10_song_medley.mp4) | About 15 s each of Bach's *Air*, Mozart's *Rondo alla Turca* and *Eine kleine Nachtmusik*, Chopin's *Nocturne* Op. 9 No. 2, and Vivaldi's *Winter*. | the demo disk, 16-BIT |

The videos are made by `python3 -m tools.readme_audio` (see
[Files & development](#files--development)).

---

## Quick start

**Just run it.** Boot the disk image **`synth.atr`** on an Atari XL/XE with
64 KB (real or emulated) in **PAL** mode — in an emulator, open it in Altirra
or run `atari800 -pal synth.atr`. It boots straight into the synth (Altirra DOS
with the synth as `AUTORUN.SYS`), with the [demo songs](#midi-song-player) on
the disk and room to save your presets and patterns. Plug a joystick into port
1, or use the arrow keys. (The bare program `synth.xex` is committed too; load
it from any DOS with a `D:` handler for disk saving and songs.)

**Build it** from source:

```sh
./build.sh          # assemble -> synth.xex (runs the build-time memory check)
./build.sh run      # assemble and launch in atari800 (PAL)
./build.sh check    # assemble and run the emulator-free behaviour check
./build.sh atr      # assemble and build the bootable disk synth.atr
./build.sh runatr   # ... and boot it in atari800
```

Requires `mads` and `atari800` on `PATH`. Source: `synth.asm` plus the include
files in `src/`. The `.xex` is a standard Atari binary load file (loads at
`$2000`, runs at `main`). It is built and tested for **PAL**; an NTSC machine
is detected at start-up and compensated for (see
[Known behaviors & limitations](#known-behaviors--limitations)).

When it boots you get the [Voice page](#page-1--voice) with the piano along the
bottom. Press `Q`…`P` to play, the joystick or arrows to move around the panel,
**HELP** or `?` for the key list.

---

## Controls at a glance

| Input | Action |
|---|---|
| **Letter/number keys** | Play notes (see [Playing notes](#playing-notes)) |
| **Keys `1` / `4` / `8`** | Trigger a **drum** hit — snare / kick / hat (when `DRUM` > 0) |
| **`<`** / **`>`** (unshifted) | Step `OCTAVE` down / up from anywhere, without changing the selected parameter |
| **Paddle** (port 1, paddle 0) | A real knob for the selected parameter: turn it and the value follows (see [Paddle knob](#paddle-knob)) |
| **Joystick Up / Down** *(or arrow keys)* | Select the previous / next panel parameter (the focused label goes inverse-video; wraps; changes page automatically; auto-repeats when held) |
| **Joystick Left / Right** *(or arrow keys)* | Decrease / increase the selected parameter (auto-repeats when held) |
| **Joystick Fire** *(or **Return**)* | While the `PRESET` parameter is selected: **save** the current sound into the selected slot |
| **Tab** / **Shift+Tab** | Jump to the next / previous page (1 → 2 → 3 → 1) |
| **Letter shortcut** | Jump straight to a parameter by its underlined letter (Shift+letter for the ones whose letter is also drawn in inverse) — see [Shortcuts](#parameter-shortcuts) |
| **START** (console) | Sequencer **play / stop** |
| **SELECT** (console) | Sequencer **record** arm (real-time record, keeps the pattern; from stopped it starts with a one-bar count-in; see [Sequencer](#step-sequencer)) |
| **Shift+`<`** (CLEAR) | Wipe the sequencer pattern (notes and drum lane) |
| **Space** / **Backspace** | In sequencer step entry only: enter a **rest** step / **delete** the last step |
| **Return** / **Fire** on `SONG` | Load the song shown now; at OFF, read the disk's song list again (after a disk swap) |
| **Shift+S** on `SONG` | Save the current sound (patch, `BASS`, the pattern's drum lane) into the loaded song's file |
| **Shift+S** / **Shift+G** | While `PRESET` is selected: **save** / **load** all four preset slots to / from disk (`D:SYNTH.PRE`) |
| **OPTION** (console) | **Sustain pedal** (hold to keep notes ringing); while record is armed it marks an **accent** instead |
| **`X`** | Sequencer **TRANSPOSE** mode on / off: while a pattern plays, a piano key re-roots it (see [Sequencer](#step-sequencer)) |
| **HELP** / **`?`** | Show the **help page** (every key on one screen); any key goes back |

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
`V`→VOLUME, `C`→CLOCK, `A`→ARPEGGIO, `D`→DECAY, `G`→GLIDE, `H`→HP FILTER,
`F`→LFO DEST; `Shift+W`→WAVEFORM, `Shift+R`→RELEASE, `Shift+T`→TEMPO,
`Shift+D`→DRUM, `Shift+E`→LFO SHAPE, `Shift+I`→PITCH ENV, `Shift+N`→SWING,
`Shift+G`→SONG, `B`→BASS.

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
- **`1`**, **`4`** and **`8`** are the **drum** keys (not pitches): `1` = snare,
  `4` = kick, `8` = hat. There is no black key between E–F or B–C, so those
  number-row positions are free for the drums.

The currently-held key is highlighted on the drawn keyboard. The NOTE field
(top-right) shows what is sounding: the live key's note name (e.g. `C 4`, `F#5`;
the drum keys show `DRM` / `KIK` / `HAT`), otherwise the sequencer's current
note, otherwise blank. Use the `OCTAVE` parameter — or the unshifted **`<`** /
**`>`** keys, from anywhere — to move the whole keyboard up or down by octaves.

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
| **MIXED** clock (a 16-bit pair + the drum channel) | 1 |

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
- **Page 2 — FX / Patch** (params 12–18): detune, filter, glide, preset, LFO
  destination and shape, pitch envelope.
- **Page 3 — Sequencer / Rhythm** (params 19–24): tempo, drum, rhythm, swing,
  the song player's `SONG` and `BASS`, plus the 16-step grid (note row + drum
  lane) and transport.

See [A tour of the screens](#a-tour-of-the-screens) for a picture of each page.
On screen a few labels are shortened to fit the column (`LFO SHAPE` is drawn
as `LFO SHAP`).

(**Shift+Tab** jumps to the previous page.)

### Full parameter reference

| # | Name | Range | Page | What it does |
|--:|------|-------|:----:|---|
| 0 | `WAVEFORM` | SQUARE / GRIT / BUZZ / NOISE | 1 | Oscillator timbre (POKEY distortion) |
| 1 | `VOLUME` | 0–15 | 1 | Envelope peak / master level |
| 2 | `OCTAVE` | −2 … +2 (−2 … +0 in NORMAL / 15 KHZ) | 1 | Transpose the keyboard by octaves |
| 3 | `CLOCK` | NORMAL / 15 KHZ / 16-BIT / MIXED | 1 | Oscillator clock / range mode |
| 4 | `LFO RATE` | 0–15 | 1 | LFO speed (higher = faster) |
| 5 | `LFO DEPTH` | 0–15 (0 = off) | 1 | LFO amount (pitch wobble by default; see `LFO DEST`) |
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
| 16 | `LFO DEST` | PITCH / VOLUME / FILTER | 2 | What the LFO modulates (vibrato / tremolo / HP-filter sweep) |
| 17 | `LFO SHAPE` | TRIANG / SQUARE / RAMP / RANDOM | 2 | LFO waveform |
| 18 | `PITCH ENV` | OFF, 1–15 | 2 | A new note starts that many steps sharp and falls onto pitch |
| 19 | `TEMPO` | 30–200 BPM (16 positions) | 3 | Sequencer / rhythm tempo, shown in BPM |
| 20 | `DRUM` | 0–15 (0 = off) | 3 | Drum decay / enable |
| 21 | `RHYTHM` | 0–15 (0 = off) | 3 | Auto drum-machine rate |
| 22 | `SWING` | OFF, 1–15 | 3 | Off-beat pattern steps come late (not stored in presets) |
| 23 | `SONG` | OFF + the songs on the disk | 3 | [MIDI song player](#midi-song-player): a menu of `D:*.SNG`; the song loads when the knob rests (or on Return) and applies its patch (not stored in presets) |
| 24 | `BASS` | 0–15 (0 = OFF) | 3 | Level of the song's bass part (not stored in presets) |

Both arpeggiator controls (`ARPEGGIO`, `ARP MODE`) live on the Voice page; all
the beat controls (`TEMPO`, `DRUM`, `RHYTHM`, `SWING`) live on the Sequencer page with the
step grid, since that's where you build rhythms.

`DECAY`/`RELEASE` are **frames-per-level-step minus one**: the envelope moves one
level (of 16) every `value + 1` frames, so 0 is fastest (1 frame/step) and 15 is
slowest (16 frames/step). `ATTACK` is different: **`ATTACK 0` is instant** (the
note starts at full VOLUME), and `ATTACK n` rises one level every `n` frames. At
PAL 50 fps a full 0→15 attack is ~0.3 s at `ATTACK=1` and ~4 s at `ATTACK=15`.

### Paddle knob

A paddle plugged into joystick **port 1** (paddle 0) works as a real knob for the
**currently selected** parameter: turn it and the value follows, with fully
clockwise = the parameter's maximum. It only acts when the pot **moves**, so with
no paddle connected nothing changes, and the keys and joystick keep working
alongside it.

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

On the Voice page a small **envelope picture** between the two columns draws the
ADSR shape; it redraws whenever ATTACK, DECAY, SUSTAIN, RELEASE or VOLUME change.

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

### LFO (`LFO RATE`, `LFO DEPTH`, `LFO DEST`, `LFO SHAPE`)

One LFO (a phase accumulator) modulates every sounding voice each frame. With
the defaults (`LFO DEST` PITCH, `LFO SHAPE` TRIANG) it is a triangle vibrato:

- **LFO DEPTH** sets the amount. 0 = off (instantly flat).
- **LFO RATE** sets the speed, **independently of the depth**: 0..15 ≈ 0.2 Hz …
  10.5 Hz (the phase step per frame comes from a 16-entry table).
- **LFO DEST** (page 2, shortcut `F`) picks what is modulated, shown by name:
  - **PITCH** — vibrato (the default).
  - **VOLUME** — tremolo: the level dips by up to half of `LFO DEPTH`.
  - **FILTER** — sweeps the `HP FILTER` cutoff around its setting. Needs
    `HP FILTER` > 0, and is inert in 16-BIT like the filter itself.
- **LFO SHAPE** (page 2, shortcut `Shift+E`) picks the waveform, shown by name:
  **TRIANG** (the default), **SQUARE**, **RAMP** (a rising saw) or **RANDOM**
  (a new random value each LFO cycle).

With `LFO DEST` PITCH the offset is **scaled to the note's own pitch** in every clock mode (in 8-bit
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

### Pitch envelope (`PITCH ENV`)

With `PITCH ENV` > 0 (page 2, shortcut `Shift+I`; 0 shows as OFF) a new note
starts that many steps **sharp** and falls back one step per frame (20 ms) onto
its pitch. A step is about 1/64 of the pitch (~27 cents), so 15 is about four
semitones falling over 0.3 s. Good for plucks, zaps and toms. It works in all
clock modes; it is not applied to legato `GLIDE` notes.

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
and the drum keys are never arpeggiated.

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
  panel (no spare channels). `LFO`, `PITCH ENV` and `DETUNE` still work (except
  `LFO DEST` FILTER, which needs the filter).
- **MIXED** — channels 1+2 joined into one 16-bit pair on the 1.79 MHz clock
  (AUDCTL `$50`), **tuned exactly like 16-BIT**, and channels 3/4 left 8-bit so
  that **`DRUM` and `RHYTHM` work**: one in-tune melody voice plus the drum
  machine. Channel 3 is idle — no bass, because an 8-bit bass can't be played
  in tune (on the 15 kHz clock every song's bass had notes 12–32 cents off, even
  with the whole song re-pitched to suit it). `HP FILTER` and `GLIDE` are inert
  (struck through); `DETUNE` has no pair to make (one voice). With a song, MIXED
  plays the melody and the song's drum groove (`KING`, `TURCA`) instead of its
  bass.

### High-pass filter (`HP FILTER`)

POKEY's hardware high-pass: with `HP FILTER` > 0, channel 1 is high-passed
using channel 3 as its cutoff clock, and channel 2 using channel 4. Higher values
raise the cutoff, removing more low end and brightening the tone. 0 = off.

Trade-offs: channels 3 and 4 become the (silent) filter clocks, so notes use
**only voices 0 and 1 — and both are filtered** (2-voice). With `DRUM` also on,
channel 4 belongs to the drum, so only voice 0 is filtered and the synth is
**mono**. It's disabled in 16-bit mode (channels 3/4 are part of a pair there).

### Drum voice (`DRUM`, `RHYTHM`)

A percussion voice on channel 4, separate from the melodic voices, with three
sounds:

| Key | Sound | NOTE field |
|---|---|---|
| **`1`** | **snare** — the original noise drum | `DRM` |
| **`4`** | **kick** — a pure tone whose pitch falls as it decays | `KIK` |
| **`8`** | **hat** — white noise, bright, rings half as long | `HAT` |

`DRUM` enables all three and sets the **decay length** (0 = off; higher = longer ring). While
`DRUM` > 0 (in 8-bit modes) channel 4 is **reserved** for the drum, so melody
notes get 3 voices. Both
drum controls live on the **Sequencer page** with the step grid. Once
`DRUM` > 0, fire it **three ways**:

1. **Live** — press **`1`**, **`4`** or **`8`**. Each press is an instant drum
   hit; the `DRUM` knob changes how long it rings.
2. **Auto drum-machine** — turn up **`RHYTHM`** (with `DRUM` > 0). The snare
   pulses automatically every `16 − RHYTHM` steps of the tempo clock (higher =
   more frequent). 0 = off. While the sequencer is **playing** it counts the
   pattern's own steps, so the drum is locked to the pattern (and restarts on
   step 0 when you press START); when it's stopped, RHYTHM free-runs at `TEMPO`.
   This is the "turn a knob and immediately hear a beat" control.
3. **Sequenced** — record drums into the [sequencer](#step-sequencer)'s *drum
   lane*: pressing a drum key while recording lays down drum hits that play back
   in your pattern, alongside the notes.

The drum (and RHYTHM) is silenced in 16-bit mode (channel 4 is part of a pair
there).

### Sustain pedal (OPTION)

Hold the **OPTION** console key and notes keep ringing instead of releasing — so
you can tap several notes in succession and hold them as a chord, then let OPTION
go to release them all. It's independent of the key matrix, so it works while a
note key is down (where a second *key* couldn't be detected).

### Step sequencer

A 16-step pattern sequencer on the **Sequencer page** (page 3 — navigate to
`TEMPO`/`DRUM`/`RHYTHM`/`SWING`, or press Tab, to see the step grid; pictured in
[the tour](#page-3--sequencer)). The pattern has
two 16-step lanes: a **note lane** (each step a note, a rest or a tie) and a
**drum lane**, so one step can hold a note **and** a drum hit. The grid shows
them as two rows. Note row: **♪** note, **`-`** tie, **`·`** rest, with a **↓**
head marking the active step. Drum row, under it: **`S`** snare, **`K`** kick,
**`H`** hat, blank for none.

**Transport (console keys):**

- **START** — play / stop.
- **SELECT** — record arm (keeps the pattern).
- **Shift+`<`** (the Atari CLEAR key) — wipe the pattern (both lanes).

**Recording — two modes:**

- **Real-time record** — press **SELECT** alone. If the sequencer was stopped
  this starts the clock with a **one-bar count-in**: 4 clicks, one per beat
  (a beat = 4 steps, so 16 steps in all; the first click is higher-pitched), and
  then recording starts at step 0. Keys played during the count-in are not
  recorded — except in the last step before step 0, which lands on step 0. If
  the loop is already playing, SELECT punches in at once, with no count-in and
  without restarting it. What you play is recorded *in time*, each note on the
  **nearest** step: struck in the first half of a step interval it goes to the
  step that just played, in the second half to the next one. Holding a
  note records it as one struck note followed by **ties** (so it sustains on
  playback instead of re-striking). While record is armed and the clock runs, a
  **metronome** click sounds on every beat (every 4th step; step 0 is accented);
  there are no clicks when not armed. The clicks come from the Atari's built-in
  console speaker (the keyclick speaker — TV audio via GTIA), not from POKEY, so
  they cost no voice. While still armed, the loop keeps cycling
  and you can **overdub** on later passes: a newly *struck* note overwrites the
  step it lands on, while a *held* note only fills rests (it never wipes a
  note already recorded). Press SELECT again to punch out (the loop keeps
  playing). Arming **keeps** the existing pattern, so you can punch in again
  later and layer more takes (melody first, drums on the next take, …). Press
  **Shift+`<`** (CLEAR) to start over with an empty pattern.
- **Step entry** — while armed, press **START** to *stop* the clock. Now each key
  you press writes **one step** and advances the write head, growing the loop
  length. The write head starts right after the existing steps (at step 0 for an
  empty or full 16-step pattern). A drum key writes that drum into the drum lane
  plus a rest in the note lane, and advances one step. **Space** enters a
  **rest** step and **Backspace** deletes the last step, clearing both lanes of
  it (the hint line shows `SPACE=REST  BKSP=UNDO  OPTION=ACCENT`). (`REC` armed +
  clock stopped = step entry.)

**Playback** loops over the recorded length at `TEMPO`, which is a **BPM
clock**. The knob's 16 positions are 30, 40, 50, 60, 70, 80, 90, 100, 110, 120,
130, 140, 150, 160, 180 and 200 BPM, and the TEMPO cell shows the BPM number
(the default, position 8, is 110 BPM). A step is a **sixteenth note**, so it
lasts `750 / BPM` frames at PAL 50 fps. That is not a whole number in general:
individual steps fall on the floor or floor + 1 of it, and the tempo is exact on
average.

**Swing** (`SWING`, Sequencer page, `Shift+N`; 0 shows as OFF) holds back the
off-beat steps of a playing pattern (steps 2, 4, 6, … counting from 1) by
`SWING / 32` of a step; the on-beat steps stay on the grid, so the bar keeps its
length. 10–11 is close to a triplet shuffle, 15 is the maximum (just under half
a step). The count-in and the free-running RHYTHM beat are not swung; RHYTHM
follows the swung steps while a pattern plays. SWING belongs to the pattern, not
the patch: presets neither store nor change it.

**Accents.** Hold **OPTION** while a note goes into the pattern (step entry or a
real-time take) to mark that step as accented. As soon as a pattern has at least
one mark, the accented notes play at `VOLUME` and all the others 3 levels lower
(so with VOLUME at 3 or less the unaccented notes are silent); a pattern with no
marks plays as before. Marked steps are drawn in inverse video on the drum-lane
row. Writing a note without OPTION clears the step's mark; a tie or a drum hit
leaves it alone; CLEAR and Backspace remove it. Accents act on notes only (drum
hits have one level), and while record is armed OPTION is the accent key and
**not** the sustain pedal.

**Transpose.** Press **`X`** to switch TRANSPOSE mode on or off. While it is on,
a pattern is playing and record is not armed, a piano key does not sound: it
becomes the pattern's new root. `Q` (C) plays the pattern as recorded, `E` four
semitones up, and so on up to +16. The transport row shows `XPOSE nn` — inverse
while the mode is on, plain when you have left the mode with a transposition
still in force (so you can re-root the loop, press `X`, and play over it).
CLEAR and arming record set the transposition back to 0, so you always record
at the pitch you play. With ARPEGGIO on, keys keep feeding the arpeggiator.

The sequencer and the live keyboard have **separate voice gates**: you can hold
a live note over a playing pattern (rest steps don't cut it off), and playing
along doesn't silence the pattern. New notes are allocated *around* the other
owner's voice, so a pattern step never takes over (re-pitches) the note you are
holding, and vice versa — unless there is only one voice/pair to go round
(HP FILTER + DRUM, or 16-BIT + DETUNE), where the newest note wins.

**Step types** (what a stored note-lane step does on playback):

- **note** — (re)strikes that pitch through the normal voice/envelope path.
- **rest** — releases the sequencer's note (silence; a live note you're holding
  keeps ringing).
- **tie** — lets the previous note keep ringing (no re-strike — no "blip").

**Drum lane.** Each step also has a drum-lane slot: none, snare, kick or hat.
Recording a drum key (`1` / `4` / `8`) — in real time or in step entry — writes
the drum lane, not the note lane, so a step can carry a note and a drum hit, and
drums recorded on a later take do not erase notes (melody on one take, drums on
the next — re-arming keeps what you recorded). Drum hits need `DRUM` > 0 and an
8-bit clock mode to sound.

### MIDI song player

<p align="center">
  <img src="docs/img/08_song_player.png" width="560" alt="The Sequencer page with the SONG menu and BASS: SPRING loaded and playing">
</p>

The synth can play a song: a **lead** part through the normal voice engine,
so **every knob shapes it while it plays**, and a **bass** part on a channel of
its own with a fixed sound (the pattern's drum lane and `RHYTHM` play along in
the 8-bit clock modes). It lives in a row on the Sequencer page:

- **`SONG`** is a **menu of the songs on the disk** (`D:*.SNG`). The disk's
  directory is read the first time you select `SONG`; turn the knob to scroll
  the names (`OFF` first). The song shown **loads once the knob has rested for
  a second** (or at once on **Return** / fire), and brings its suggested patch
  (like a preset: clock mode, envelope, tempo) and — only if the pattern is
  empty — its drum groove. A playing song keeps playing until the next one has
  loaded. At `OFF`, Return reads the directory again (after a disk swap). The
  first entry shows `NODISK` without a `D:` device and `NONE` when the disk has
  no songs; a file that isn't a song shows `ERROR`.
- **`BASS`** sets the bass level; **OFF** gives its channel back to the lead.
- **Shift+S** (with `SONG` selected) **saves your sound into the song**: the
  loaded song's file gets the current patch (the 21 values a preset holds),
  `BASS`, and — if there is a pattern — its drum lane as the song's groove.
  The cell flashes `SAVED` (or `ERROR`), and the song loads with your sound
  from then on. Tune a song by ear while it plays, then keep it.
- **START** plays and stops the song together with the pattern; the song
  loops. SELECT still arms recording (with a count-in, the song waits and
  starts with step 0).

While it plays, try `WAVEFORM`, `LFO DEPTH`, `PITCH ENV`, `ATTACK`/`RELEASE`
on the lead; `TEMPO` changes the song's speed, `OCTAVE` moves the lead, and you
can play the keyboard over the top. While a song is loaded the pattern's
**note lane is silent** (the lead uses the sequencer's voice).

**The demo songs** on the disk (`synth.atr`; scores from the Mutopia
Project, credits and licences in [`docs/songs/README.md`](docs/songs/README.md)):

| Menu | Piece |
|---|---|
| `KING` | Grieg, *In the Hall of the Mountain King* — the whole piece, accelerando |
| `TOCCAT` | Bach, *Toccata in D minor*, BWV 565 — the opening |
| `AIR` | Bach, *Air* ("on the G string"), BWV 1068 |
| `TURCA` | Mozart, *Rondo alla Turca*, KV 331 |
| `NACHT` | Mozart, *Eine kleine Nachtmusik*, KV 525 — 1st movement, exposition |
| `NOCTUR` | Chopin, *Nocturne* Op. 9 No. 2 |
| `SPRING` | Vivaldi, *Spring* — 1st movement (Allegro) |
| `WINTER` | Vivaldi, *Winter* — 2nd movement (Largo) |

Where the score has dynamics, the song keeps them: the Mountain King starts
softly and builds its famous crescendo (its MIDI velocities become "melody n
levels below VOLUME" events). They play in **16-BIT** (see below), as melody +
bass, with the melody one
octave below the score (POKEY's square wave is piercing around 700–900 Hz and
warm an octave lower). Every song on the disk is **faithful**: in its written
key, no note moved an octave to fit the range, every note within 1.2 cents of
true pitch — `tools/build_songs.sh` builds them with the converter's
`--strict` check. Across the eight songs, 6,053 notes have a median error of
0.09 cents (worst 1.19); every note of every song is listed in
[`docs/songs/TUNING.md`](docs/songs/TUNING.md). For songs, the 16-BIT range
reaches down to **A0** (27.5 Hz): POKEY's 16-bit dividers go far below the
keyboard's C2, so a small song-only table adds A0–B1, which the Mountain
King's bass and the Nocturne's left hand need.

**Channels and tuning.** The bass takes a POKEY channel the way `DRUM` and
`HP FILTER` do, so the lead has fewer voices: 1 pair in 16-BIT (in MIXED the
bass is silent and the drum plays instead); 3 in the plain
8-bit modes, 2 with `DRUM` (bass on channel 3, drum on 4), 1 with `HP FILTER`
(bass on channel 4); with `HP FILTER` **and** `DRUM` the bass is silent. The
lead is one line (the top note of the MIDI parts it comes from), the bass the
lowest note of its parts. Songs default to **16-BIT** because it is the only
mode in tune across the whole range: the 8-bit dividers get coarse high up (in
15 KHZ, more than half of a typical melody's notes land over 25 cents off). When one voice must play a fast line, a new note starts from the level
the previous one still has (no click), so lines join smoothly.

**Your own songs.** `tools/midi2song.py` converts a MIDI file on the PC:

```sh
python3 tools/midi.py tune.mid                       # list the tracks
python3 tools/midi2song.py tune.mid --name MYTUNE --lead 1 --bass 2 --sng MYTUNE.SNG
```

`--lead` / `--bass` choose the MIDI tracks (several, comma-separated);
`--from` / `--to` cut an excerpt (in quarter notes); `--transpose`,
`--tempo BPM`, `--ramp 100:180` (an accelerando), `--lead-octave -1` (the
melody an octave down) and `--patch` / `--groove` (the suggested sound and
drum lane) are optional; `--strict` refuses a song unless it is faithful
(written key, nothing moved an octave, all in tune). The converter is also a
**clash detector**: it reports, for each clock mode, how far the notes land
from true pitch and where lead and bass are mistuned against each other; the
lead must fit (or it refuses, with a hint), while the bass and drums are
dropped — with the reason — if they would be out of tune, clash or have no
channel (`--clock auto` lets it pick an 8-bit clock when the lead stays in tune
there). It then **articulates** the lines for the patch's envelope: a note ends
early enough for its release to die away before the next note on its voice,
and `RELEASE` / `ATTACK` are lowered in the suggested patch when the music is
too fast for them. Copy the `.SNG` file to the disk (its name, up to 8
characters, is what the menu shows, cut to 6). Up to about 5.7 KB of song fits
(roughly 2,000 notes). The format and the design are in
[`docs/MIDI_PLAYER.md`](docs/MIDI_PLAYER.md); `tools/build_songs.sh` rebuilds
the demo songs from their scores.

### Presets (`PRESET`)

Four patch slots, seeded with factory patches (INIT / PAD / LEAD / ARP) at boot.
The boot sound **is** slot 0 INIT (SQUARE, VOLUME 10, OCTAVE +0, CLOCK NORMAL,
LFO RATE 8 / DEPTH 0, ATTACK 0, DECAY 2, SUSTAIN 8, RELEASE 3, LFO DEST PITCH,
LFO SHAPE TRIANG, PITCH ENV OFF, TEMPO 110 BPM, all effects off).

- **Load** — selecting a slot with the `PRESET` knob loads it live (all the sound
  parameters change to that patch).
- **Save** — while `PRESET` is the selected parameter, press the **joystick fire
  button** (or **Return**) to save the current sound into the selected slot.

Presets store **all 21 sound parameters** (everything except the `PRESET` selector
itself) — including `TEMPO`, `DRUM` and `RHYTHM`. A slot's name (INIT / PAD / LEAD
/ ARP) is shown in place of a value, and a brief `SAVED` flash confirms a save.

**Disk: presets and the pattern.** The bank and the pattern live in RAM, so
they are lost at power-off. To keep them, select `PRESET` and press **Shift+S**
to write them to `D:SYNTH.PRE`, or **Shift+G** to read them back (the selected
slot is applied at once). The file is 122 bytes: a `SYN3` header, the 4 × 21
preset values, then the pattern — loop length, `SWING`, the 16 note-lane steps
and the 16 drum-lane steps (with their accent marks). So a disk holds your four
sounds **and** the sequence you built. Older files still load and leave the
pattern in memory alone: `SYN2` (88 bytes, presets only) and `SYN1` (76 bytes,
18 values per slot; its slots get `LFO DEST` PITCH, `LFO SHAPE` TRIANG and
`PITCH ENV` OFF). A save overwrites the file in place, so a write that fails
half-way (disk full, drive opened) can leave a short file that will be refused
on load. The PRESET cell flashes `WROTE`, `READ`
or `ERROR`. Needs a DOS with a `D:` handler (e.g. boot DOS 2.5 and load the synth
from it). With no DOS / no disk you get `ERROR` and the bank is untouched; a file
without one of those headers and lengths is refused, every preset value is
clamped to its parameter's range, and an invalid pattern step is loaded as a rest. The sound pauses for the second or two the drive needs.

### On-screen readouts

- **NOTE field** (top-right) — what is sounding: the live key, e.g. `C 4`,
  reflecting the actual sounding octave in the current clock mode (`OCTAVE`
  affects the next note, so the name changes when you next strike a key; a
  `CLOCK` change re-strikes a held key and the name follows; `DRM` / `KIK` /
  `HAT` for the drum keys); otherwise the sequencer's current note; otherwise blank.
- **Envelope picture** (Voice page, between the two columns) — the ADSR shape.
- **VU meters** — per-voice level bars, so you can see each voice's envelope.
- **Knobs / switches** — values are drawn as 16-position knobs; WAVEFORM is a row
  of waveform icons with the active one boxed; CLOCK, LFO DEST and LFO SHAPE
  show the value's name; TEMPO shows the BPM (three digits, leading blank under
  100); ARP MODE shows its number (0–3); PRESET shows the slot name.
- **Hint line** (just above the keyboard) — context keys: `TAB=NEXT PAGE   OPTION=HOLD`
  by default, `START=PLAY SEL=REC X=XPOSE SH+<=CLEAR` on the Sequencer page,
  `SPACE=REST  BKSP=UNDO  OPTION=ACCENT` in step entry, `RETURN=SAVE  SHIFT+S/G=DISK SAVE/LOAD`
  on PRESET, `START=PLAY RETURN=LOAD SHIFT+S=SAVE` on SONG.
- **Help page** — **HELP** (XL/XE) or **`?`** replaces the panel with a list of
  every key; any key (other than the arrows) goes back to the panel. A playing
  pattern keeps playing behind it.
- **Colour** — GR.8 allows one hue per scanline, so the colour comes from
  display-list interrupts and player/missile graphics:
  - the **title bar** is a gradient (a short kernel recolours each of its 8
    lines) and **pulses on the beat** while a pattern plays, brightest on the
    first step; the level meters below it are green;
  - each **panel row** has its own band, running from blue at the top to green
    at the bottom; the **hint line** is a red strip; the keyboard is neutral
    white with a shaded front edge on the keys;
  - the focused parameter's label sits on an orange bar and, on the Sequencer
    page, a blue bar marks the playing step (players 0–2). After a page change
    the focus bar appears only once its label has been drawn;
  - the **piano key that is sounding lights up** (player 3): orange for the key
    you hold (it shows as a warm pink on the white keys), blue for the sequencer's note when it is one of the 17 keys.

  The interrupts cost about 2,800 CPU cycles a frame (each one waits for the end of its scanline); an idle frame of the
  program uses about 2,300 and a playing pattern about 2,000–3,400 of the
  roughly 22,000 available, so only full page redraws (which already take more
  than one frame) are affected. Each interrupt picks its band from the beam
  position, not from a counter, so a late frame cannot shift the colours.

---

## Recipes

- **Organ** — WAVEFORM SQUARE, ATTACK 0, DECAY 2, SUSTAIN 15, RELEASE 2. Hold notes
  (or use OPTION) for sustained chords.
- **Pluck/lead** — WAVEFORM SQUARE, ATTACK 0, DECAY 4, SUSTAIN 6, RELEASE 3, a
  little LFO DEPTH for vibrato; add a small PITCH ENV for a sharper pluck.
- **Tremolo** — LFO DEST VOLUME, LFO DEPTH 8–15, LFO RATE to taste.
- **Fat / chorus** — DETUNE 4–10: every note becomes a beating unison pair (2
  notes of polyphony). Low notes give the nicest slow chorus.
- **Glide lead** — GLIDE 6–10; play legato lines and hear the pitch slide.
- **Pad** — WAVEFORM SQUARE, slow ATTACK (6+) and RELEASE (8+), SUSTAIN high, a slow
  LFO (low RATE, mid DEPTH), some DETUNE; hold with OPTION.
- **Bright lead** — NORMAL clock, HP FILTER 6–10 to thin the lows (2-voice), a
  little LFO DEPTH. (HP FILTER and GLIDE don't work in 16-BIT.)
- **Drum beat** — DRUM 6–10, then RHYTHM 8–15 for an auto snare pulse, or tap
  `1` / `4` / `8` (snare / kick / hat), or record them into the sequencer's drum
  lane under the melody.
- **Arp riff** — hold a key, ARPEGGIO 6–10, try the ARP MODE patterns (0 UP,
  1 DOWN, 2 MINOR, 3 OCT).

---

## How it works

### Frame loop (PAL, 50 Hz)

Once per video frame the main loop runs, in order: wait for VBL → PMG tick
(focus bar / playhead position) → **mode sync**
→ clear the keyboard status latches (`SKRES` + `SKCTL`) → read keyboard → read
console → read nav-keys (arrows / Tab / Return / Space / Backspace / letter
shortcuts) → trigger voices → drum-key → input (panel) → paddle tick → preset
tick → "SAVED" flash tick → **mode sync again** → LFO tick → tempo tick → arp
tick → sequencer tick → song tick → drum-beat tick → **update sound** → drum
tick → bass tick → update
display.
`mode_sync` caps OCTAVE at +0 in the 8-bit clock modes, derives this frame's voice limits (2 voices in 16-bit; how many
voices a new note may use with DRUM / HP FILTER; unison on/off) and silences all
voices on a CLOCK change. It runs again after the input handlers so the engine
never runs a frame with stale limits — switching into 16-BIT used to run the
16-bit output for 4 voices for one frame, writing past the audio registers into
`SKCTL`/`IRQEN` (a POKEY reset plus stray IRQ enables).
`update_sound` is where the envelopes advance and the POKEY registers get
written; the drum overrides channel 4 last. One frame = 20 ms, which is the unit
of all envelope timing. The **tempo clock** is a 16-bit phase accumulator: each
frame it gains `BPM × 65536 / 750`, and a sequencer step (a sixteenth note)
falls on every carry — so the BPM is exact on average although a step is not a
whole number of frames. The sequencer and the free-running RHYTHM beat both
count its ticks.

### Sound generation (POKEY)

Each voice maps to a POKEY channel (`AUDF`/`AUDC`). Per frame, `update_sound`:

- computes `sus_clamp = min(SUSTAIN, VOLUME)`;
- gates each voice by the live key (`held_voice`), the sequencer (`seq_voice`),
  the unison partner, or the sustain pedal, and runs its ADSR state machine;
- emits, for each sounding voice, `AUDF = pitch (+ portamento glide) + LFO offset
  (when LFO DEST is PITCH) − pitch-envelope offset (+ detune offset on the odd
  voice of a unison pair)`, the offsets scaled to the note and clamped, and
  `AUDC = waveform distortion | level` (the level reduced by the tremolo when
  LFO DEST is VOLUME);
- sets the global `AUDCTL` for the clock mode (and OR-s in the high-pass bits
  when the filter is on).

Pitch comes from PAL chromatic tables: an **8-bit** divider table (`chromatic`)
for NORMAL/15 kHz, and a **16-bit** divider table (`chrom16_lo`/`hi`) for 16-bit
mode. POKEY channel frequency ≈ `clock / (2 × (divider + 1))`; PAL clocks are
64 kHz = 63337 Hz, 15 kHz = 15557 Hz, 1.79 MHz = 1773447 Hz.

The drum is a separate subsystem on channel 4 with its own fast decay and three
sounds (snare: poly noise at a fixed pitch; kick: pure tone with a falling
pitch; hat: white noise, high, half the decay time), and the high-pass filter
borrows channel 3 (and channel 4 when the drum is off) as silent cutoff clocks
(with LFO DEST FILTER the LFO value is added to the cutoff clock).

The metronome / count-in click does not use POKEY at all: it toggles the console
speaker bit of GTIA's `CONSOL` register for a few cycles.

The sequencer pattern is two 16-byte lanes: `seq_notes` (note / rest / tie) and
`seq_drum` (0 none, 1 snare, 2 kick, 3 hat). Compatibility note: an old-style
drum marker (`$FD`) in the note lane still plays the snare (and is drawn with
the old drum glyph in the note row), but recording no longer produces it.

### Panel (table-driven)

Every parameter is one entry across a set of descriptor tables (`p_kind`,
`p_scan`, `p_lblcol`, `p_knobcx`, `p_numcol`, `p_vaddr`, `p_lblptr`) plus
`param_lo/hi/max/maxp1` for the joystick adjust+clamp. `update_display` walks the
current page's entries and draws by kind (knob / octave / waveform / named
value — CLOCK, LFO DEST, LFO SHAPE — / BPM).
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

- Code + tables: `$2000`–`$39A3`
- Display list + step glyphs + text + pitch tables (`chromatic`, `chrom15`,
  `chrom16_lo/hi`, BUZZ/GRIT dead-divider bitmaps): `$3C00`–`$3FFF` (full)
- Framebuffer: `$4000`–`$5FFF` (two LMS regions, FB1 `$4000` / FB2 `$5000`)
- Line-address table: `$6000`–`$617F`
- Preset bank: `$6180`–`$61D3` (4 × 21 bytes; it used to sit at `$0700`, inside
  DOS 2.x's FMS area)
- High segment: `$6200`–`$673A` — voice allocator, channel ownership (HPF/drum), progressive page redraw +
  hint line, CLEAR key, disk presets (CIO, IOCB #1), 16-bit dead-divider dodge,
  15 KHZ table lookup, DLI + PMG colour
- Second work-variable page `V2`: `$6800`–`$684F` in use (the unused start of
  the PM area; the whole page `$6800`–`$68FF` is zeroed at start-up like page 6)
- PM graphics: `$6800` (PMBASE, single-line; missiles `$6B00`, players 0–3 at
  `$6C00`–`$6FFF` — 0–2 focus bar / playhead, 3 the lit piano key)
- Feature segment: `$7000`–`$7F70` — tempo clock, sequencer (nearest-step
  recording, count-in + metronome, drum lane), drum sounds, LFO shapes /
  destinations, pitch envelope, paddle knob, octave keys, NOTE field, envelope
  picture, BPM / named-value widgets
- Song segment: `$8000`–`$84E6` — the MIDI song player, the song bass and the
  song menu (directory read + loader); the menu's names and the disk-song
  buffer follow up to `$9BFF` (nothing loads at `$9C00` or above: OS screen
  memory with BASIC on, and the BASIC ROM)
- Work variables: page 6 (`$0600`–`$06F3`, zeroed at start-up; the LFO phase lives at `$0665`)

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
- **16-bit mode is 2-voice** (channel pairs), **MIXED 1-voice** (+ the drum); NORMAL/15 kHz are 4-voice, minus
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
- **The HP filter adds a steady tone in the emulator** at twice its cutoff clock
  (about 1.3 kHz in NORMAL; in 15 KHZ the clock is four times lower, about
  320 Hz, because the cutoff divider isn't scaled for the clock mode). Not yet
  checked on real hardware.
- **During disk I/O** the title band may briefly turn black (the OS skips the
  colour-shadow copy while the drive works) — it comes back by itself.
- **VU meters move one level per frame** (ballistics), so they trail an instant
  attack by a few frames — this keeps the per-pixel meter drawing inside the
  frame budget.
- **`DRUM`, `RHYTHM`, `GLIDE` and `HP FILTER` are disabled in 16-bit mode** (in MIXED only `GLIDE` and `HP FILTER`; the
  channel pairing leaves no spare channels) — they're struck through on screen.
  `LFO`, `PITCH ENV` and `DETUNE` still work in 16-bit (offset scaled to the
  note); `LFO DEST` FILTER does nothing there, like the filter itself.
- **A sequencer step is not a whole number of frames** at most tempos (750 / BPM
  frames): steps alternate between two neighbouring frame counts, exact on
  average.
- **The metronome / count-in click comes from the console speaker** (the
  keyclick speaker / TV audio via GTIA), not POKEY, so it is not part of the
  POKEY mix.
- **The song player's lead is one line** (the top note of its MIDI parts) and
  its bass takes a channel; in 16-BIT (the songs' default) there is no drum.
  With `HP FILTER` + `DRUM` the bass is silent (no channel left). Songs need a
  `D:` device (a DOS and a disk with `.SNG` files).
- **No true held chords** from the keyboard (scanned matrix reports one key) —
  use succession + sustain pedal, or the arpeggiator/sequencer.
- Built for **PAL**. An **NTSC** machine (GTIA's PAL flag, read at start-up) is
  compensated for: every sixth frame takes no time step, so envelopes, LFO,
  tempo, arpeggio, glide and drums run at the same speed as on PAL (5 of 6
  frames at 60 Hz = 50 a second, with up to one frame of jitter), and the
  16-BIT pitch table is replaced by one for the 1.7898 MHz clock. The 8-bit
  clock modes (NORMAL, 15 KHZ) stay 16 cents sharp on NTSC — their dividers are
  too coarse to correct that. NTSC is checked on the offline simulator only: it
  has not been run in the emulator or on an NTSC machine, and the colours will
  differ from PAL.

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
./build.sh check                          # build + emulator-free check (95 checks, ~10 s)
```

See **`tools/synthtest/README.md`** for the full framework documentation.
The harness builds and boots a test binary, `synth_emu.xex`, assembled with
`-d:EMU_KBD_IRQ=1` (keyboard IRQ on, which the emulator's key injection needs);
the shipping `synth.xex` keeps POKEY IRQs off. A full run with audio takes
~11 minutes. (`tools/verify_synth.py` is the older single-file harness —
legacy and no longer maintained; see `TESTING.md`.)

`./build.sh check` also runs `tools/offline/check.py`, which runs the shipping
`synth.xex` on a built-in 6502 interpreter with no emulator (95 checks,
including one per feature above and the paddle knob). A GitHub Actions workflow,
`.github/workflows/ci.yml`, builds MADS, runs `./build.sh check` and checks that
the committed `synth.xex` matches the source; it has not been run yet.

---

## Files & development

- `synth.asm` — start-up and the main loop; includes the rest:
  - `src/equates.asm` — hardware registers, constants, work-variable addresses
  - `src/engine.asm` — the sound engine
  - `src/gfx.asm` — bitmap drawing primitives
  - `src/display.asm` — panel / grid display
  - `src/tables.asm` — parameter and layout tables
  - `src/dlist_data.asm` — display list, text and pitch tables (`$3C00`)
  - `src/high.asm` — the high segment (`$6200`)
  - `src/features.asm` — the feature segment (`$7000`)
- `build.sh` — assemble (`./build.sh`) / assemble + run (`./build.sh run`) /
  assemble + offline check (`./build.sh check`).
- `tools/memcheck.py` — build-time memory-map check (wired into `build.sh`).
- `tools/offline/` — emulator-free behaviour check (`check.py` on `sim6502.py`).
- `.github/workflows/ci.yml` — CI: build MADS, `./build.sh check`, committed
  `synth.xex` matches the source (not run yet).
- `tools/synthtest/` — the test framework (see its README).
- `src/song.asm` — the song segment (`$8000`).
- `synth.atr` — the bootable disk (single density, DOS 2.0S format): Altirra
  DOS as `DOS.SYS`, the synth as `AUTORUN.SYS`, `LICENSE.TXT` and the demo
  songs; built by `./build.sh atr` with `tools/mkatr.py` (a dependency-free
  ATR writer / lister: `python3 tools/mkatr.py --list synth.atr`).
- `tools/atr/` — `dos.sys` (Altirra DOS, assembled unmodified from the Altirra
  source; permissive licence in `LICENSE-ALTIRRA-DOS.txt`) and the disk's
  `LICENSE.TXT` text.
- `tools/midi2song.py` (MIDI → song, with the clash detector and the
  articulation) and `tools/midi.py` (a dependency-free MIDI reader);
  `tools/build_songs.sh` rebuilds the demo songs `docs/songs/*.SNG` from the
  scores next to them.
- `tools/readme_shots.py` — regenerates the README screenshots in `docs/img/`
  (`python3 -m tools.readme_shots [scene…]`; same emulator setup as the test
  framework).
- `tools/readme_audio.py` — records the README videos in `docs/media/`
  (`python3 -m tools.readme_audio [demo…]`: emulator audio + a frame every
  other video frame, muxed by `ffmpeg` into H.264/AAC mp4).
- `synth.xex` / `synth.lst` — build outputs (executable + MADS listing). Only
  `synth.xex` is tracked; `synth.lst` and `shots/` (test screenshots and logs)
  are ignored. `docs/img/` (the README screenshots) is tracked.
- `synth_emu.xex` / `synth_emu.lst` — test-only build (`-d:EMU_KBD_IRQ=1`) made
  by the test harness; never ship it (it dead-keys real hardware).

**Adding a parameter** (recipe): extend `NPARAM`; add an entry to every parallel
table (`param_lo/hi/max/maxp1` and the `p_*` descriptor tables — keep index order
== visual order); add a `txt_` label; allocate a work variable (in a free
page-6 byte — the block now ends at `$06F3` — or on the second page `V2` after
`$684F`; see `src/equates.asm`); default it
in `init`;
implement the engine tick; then add coverage in `tools/synthtest` and
`tools/offline/check.py`. `build.sh`'s
memcheck guards the memory layout as the variable block grows.
