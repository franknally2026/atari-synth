# Atari POKEY Synth — User Guide

*Language: **English** · [Polski](USER_GUIDE_PL.md)*

Welcome! This is a hands-on manual for *playing* the synth. It walks you through
everything from your first note to recording a full pattern with drums and saving
your own sounds. No assembly or theory required — just follow along at the
keyboard.

---

## Contents

- [1. Starting up](#1-starting-up)
- [2. What you see on screen](#2-what-you-see-on-screen)
- [3. Playing your first notes](#3-playing-your-first-notes)
- [4. Changing a sound with the joystick](#4-changing-a-sound-with-the-joystick)
- [5. Tutorials](#5-tutorials)
  - [5.1 Shape a sound (the envelope)](#51-shape-a-sound-the-envelope)
  - [5.2 Add vibrato (the LFO)](#52-add-vibrato-the-lfo)
  - [5.3 Make it fat (detune)](#53-make-it-fat-detune)
  - [5.4 Get in tune (16-bit mode)](#54-get-in-tune-16-bit-mode)
  - [5.5 A gliding lead (portamento)](#55-a-gliding-lead-portamento)
  - [5.6 Arpeggios](#56-arpeggios)
  - [5.7 Brighten up (high-pass filter)](#57-brighten-up-high-pass-filter)
  - [5.8 Add drums](#58-add-drums)
  - [5.9 Record a pattern (the sequencer)](#59-record-a-pattern-the-sequencer)
  - [5.10 Add a drum lane to your pattern](#510-add-a-drum-lane-to-your-pattern)
  - [5.11 Save and recall your sounds (presets)](#511-save-and-recall-your-sounds-presets)
- [6. Controls cheat sheet](#6-controls-cheat-sheet)
- [7. Troubleshooting / FAQ](#7-troubleshooting--faq)
- [8. Tips](#8-tips)

---

## 1. Starting up

Load `synth.xex` on a **PAL** Atari 8-bit (or `./build.sh run` to launch the
emulator). A **joystick in port 1** drives the control panel — or use the
**arrow keys** and letter shortcuts instead, so a keyboard alone is enough.

When it boots you'll see the control panel across the top of the screen and a
piano keyboard drawn along the bottom. That's it — you're ready to play.

---

## 2. What you see on screen

- **The panel (top):** rows of **knobs** and switches — these are your sound
  controls. One control at a time is **highlighted** (its label drawn in inverse
  video on an orange bar); that's the one the joystick (or arrow keys) will change.
- **The note name (top-right):** shows the note you're currently playing, e.g.
  `C 4` (or `DRM` when you hit the drum key).
- **VU meters:** little bars that light up to show each of the four voices
  playing.
- **A hint line** just above the keyboard shows the handy keys for what you're
  doing (e.g. `TAB=NEXT PAGE   OPTION=HOLD`).
- **The piano keyboard (bottom):** the key you press lights up.

The panel has **three pages**, grouped by what they do. You can flip pages with
**Tab** (**Shift+Tab** goes back a page), or just keep scrolling the selection
up/down past the end of a page and it moves to the next page automatically.

- **Page 1 — Voice:** the instrument itself — waveform, volume, octave, clock,
  LFO (vibrato), the envelope (attack/decay/sustain/release), and both
  arpeggiator controls.
- **Page 2 — FX / Patch:** detune, the high-pass filter, glide, and presets.
- **Page 3 — Sequencer:** tempo, drum, rhythm, and the 16-step grid where you
  build beats.

---

## 3. Playing your first notes

Use the letter and number keys like a one-octave piano:

```
black keys:      2   3       5   6   7       9   0
white keys:    Q   W   E   R   T   Y   U   I   O   P
plays:         C   D   E   F   G   A   B   C   D   E
```

- The **white row** `Q W E R T Y U I O P` plays the natural notes.
- The **number row** `2 3 5 6 7 9 0` plays the sharps (the black keys).
- `1` is the **drum** key (more on that later). `4` and `8` do nothing — just
  like a real piano, there's no black key there.

Press a few keys. You should hear notes, see the key light up, and see the note
name appear top-right.

**Playing chords:** the Atari can only sense one key at a time, so to hold a
chord, either tap the notes in quick succession (they ring together for a moment)
or hold the **OPTION** console key as a sustain pedal — then every note you tap
keeps ringing until you let OPTION go.

---

## 4. Changing a sound with the joystick

Everything on the panel is changed the same way:

1. **Push the joystick Up or Down** to move the highlight to the control you
   want. (Keep pushing the same way to scroll through all the controls; it wraps
   around, and the page flips automatically as you go.)
2. **Push Left or Right** to turn that control down or up. Hold it and it
   auto-repeats.

That's the whole interface. Play a note while you tweak a knob to hear the change
live. Try it now: select **VOLUME** and push Left/Right — the note gets quieter
and louder.

**No joystick? Use the keyboard.** The **arrow keys mirror the joystick**
(Up/Down select, Left/Right adjust). **Tab** flips to the next page and
**Shift+Tab** to the previous one. And every control has a one-key shortcut — its
**underlined letter** jumps straight to it (e.g. `V` → VOLUME, `D` → DECAY,
`G` → GLIDE). A few use **Shift+letter** (their letter is drawn inverse as well
as underlined), e.g. `Shift+W` → WAVEFORM, `Shift+T` → TEMPO.

> Throughout this guide, "**select X**" means *move the highlight to X* (joystick
> Up/Down, the arrow keys, or its letter shortcut), and "**turn X up/down**" means
> *push Right/Left* (or Left/Right arrow).

---

## 5. Tutorials

Each tutorial is self-contained. Play a note (or hold one) while you make the
changes so you can hear them.

### 5.1 Shape a sound (the envelope)

The **envelope** controls how a note rises and falls: **ATTACK** (how fast it
fades in), **DECAY** (how fast it drops to the sustain level), **SUSTAIN** (the
level it holds while you hold the key), **RELEASE** (how fast it fades out after
you let go).

**Make an organ (instant on, holds, quick off):**
1. Select **ATTACK**, turn it to **0** (0 = instant: the note starts at full
   volume).
2. Select **SUSTAIN**, turn it **up high** (12–15).
3. Select **RELEASE**, turn it to **2–3**.
4. Hold a key — it's loud immediately, stays steady, and stops quickly when you
   let go.

**Make a soft pad (slow swell):**
1. **ATTACK** up to **6–8** — now notes fade in slowly.
2. **RELEASE** up to **8+** — they fade out slowly too.
3. Hold OPTION and tap a few notes — a slow, swelling chord.

**Make a pluck (decays even while held):**
1. **ATTACK 0**, **DECAY 4**, **SUSTAIN 0**.
2. Hold a key — it plucks and dies away on its own.

### 5.2 Add vibrato (the LFO)

The **LFO** wobbles the pitch up and down for vibrato.

1. Select **LFO DEPTH**, turn it up to about **6**. Play a note — hear the pitch
   wobble.
2. Select **LFO RATE** and adjust how *fast* it wobbles.
3. Turn **LFO DEPTH** back to **0** to switch vibrato off.

Small depth + medium rate = a gentle shimmer. Big depth + slow rate = a deep,
slow bend. RATE and DEPTH are independent — even a deep vibrato can be fast
(RATE goes from a slow ~0.2 Hz sweep up to ~10 Hz). The depth is matched to each
note's pitch, so the vibrato sounds about the same across the whole keyboard.

### 5.3 Make it fat (detune)

**DETUNE** turns on **unison**: every note you play sounds on *two* voices, the
second pulled slightly flat, so they beat against each other for a thick,
chorused sound.

1. Select **DETUNE** (page 2 — shortcut `N`), turn it up to **4–10**.
2. Play a single note — hear the shimmer/beating. Higher DETUNE = faster beating;
   lower notes give a nice slow chorus.
3. Turn DETUNE to **0** for a single, perfectly clean voice per note.

(Trade-off: since each note uses two voices, you can only have **half as many
notes** ringing at once — 2 instead of 4, or 1 with the drum on. It works with
GLIDE, the arpeggiator, the sequencer and 16-BIT mode too.)

### 5.4 Get in tune (16-bit mode)

By default (NORMAL clock) the synth plays in a high register and high notes are a
little out of tune. For accurate, in-tune pitch across the whole keyboard:

1. Select **CLOCK**.
2. Turn it to **16-BIT**.

Now the keyboard is tuned to concert pitch and stays in tune up high. Trade-offs:
16-bit mode plays **two notes at once** instead of four, and **HP FILTER, GLIDE,
DRUM and RHYTHM don't work** in it — their labels are drawn **struck through**
while CLOCK is 16-BIT. (LFO and DETUNE still work.) Turn CLOCK back to
**NORMAL** for the brighter, 4-voice default.

### 5.5 A gliding lead (portamento)

**Portamento** makes each new note *slide* from the previous one.

1. Select **GLIDE** (on page 2, the FX / Patch page — Tab once, or `G`).
2. Turn it up to **6–10**.
3. Play a note, then another — the pitch glides between them. Big jumps glide
   quickly, small ones smoothly, and the second note doesn't re-attack (legato).
   (With glide on, the synth plays one note at a time, like a classic mono lead.)
4. Turn GLIDE to **0** for normal, instant notes.

(GLIDE works in NORMAL and 15 kHz modes; in 16-BIT it's struck through and does
nothing.)

### 5.6 Arpeggios

Hold one key and let the synth play a repeating chord pattern.

1. Select **ARPEGGIO** (page 1, the Voice page — shortcut `A`), turn it up to **8**.
2. **Hold** a key — you'll hear a 4-note arpeggio built from that note. Higher
   ARPEGGIO = faster.
3. Select **ARP MODE** (right next to it on page 1 — `Shift+A`) and try the
   patterns. The knob shows a number: **0** = up, **1** = down, **2** = minor,
   **3** = octave bounce.
4. Turn ARPEGGIO to **0** to play normally again.

### 5.7 Brighten up (high-pass filter)

The **HP FILTER** removes low frequencies to thin out and brighten the sound.

1. Select **HP FILTER** (page 2, the FX / Patch page — shortcut `H`).
2. Turn it up — the sound gets progressively thinner and brighter.
3. Turn it to **0** to switch the filter off.

(The filter works in NORMAL and 15 kHz modes, not in 16-BIT. While it's on, the
synth plays **two notes at once** — both filtered — because it uses two channels
as the filter's clock; with the drum also on it plays one note at a time.)

### 5.8 Add drums

There's a drum voice. First **enable it**, then trigger it.

1. Select **DRUM** (page 3, the Sequencer page — `Shift+D`), turn it up to **8**.
   This switches the drum on and sets how long each hit rings. (On its own,
   nothing happens yet — you need to *trigger* it.) While DRUM is on, the drum
   keeps one channel for itself, so melody notes get three voices instead of four.
2. **Tap the `1` key** — you get a drum hit each time. With DRUM turned up the
   hits ring longer; turned low they're tight and short.

**Want an automatic beat?**
3. Select **RHYTHM** (also on page 3 — `Shift+H`) and turn it up. Now the drum
   pulses on its own, in time with the **TEMPO** control. Higher RHYTHM = more
   frequent hits. Turn RHYTHM to **0** to stop the auto-beat. While a sequencer
   pattern is playing, RHYTHM counts the pattern's steps, so the beat stays
   locked to your loop and restarts with it when you press START.

> If you turn DRUM (or RHYTHM) up and hear nothing: remember **DRUM must be
> above 0** to enable the drum at all, and you still need a trigger — tap `1`, or
> turn RHYTHM up, or sequence it (next section).

### 5.9 Record a pattern (the sequencer)

The sequencer records a 16-step loop. The console keys drive it:

- **START** = play / stop
- **SELECT** = record

Go to **page 3, the Sequencer page** (press Tab twice, or select TEMPO/DRUM/RHYTHM)
to see the step grid. Each step shows a glyph: **♪** note, **`X`** drum, **`-`**
tie, **`·`** rest, with a **↓** marking the step that's playing.

**Easiest way — play it in (real-time record):**
1. Press **SELECT** once. This starts recording in time (anything already in
   the pattern stays — press **Shift+`<`** first if you want to start empty).
2. **Play notes** on the keyboard — they're captured onto the beat as you play.
3. Press **SELECT** again to stop recording. The loop keeps playing.
4. Press **START** to stop playback (and again to start it). Adjust **TEMPO** to
   taste.

While you stay armed the loop keeps going round, and playing on later passes
**overdubs** the pattern, so you can build it up in layers: a newly struck note
replaces whatever was on that step, while holding a note only fills empty steps.
Pressing SELECT again later **punches in on top of what you already have** — if
the loop is playing it carries on without restarting. To wipe the pattern and
start over, press **Shift+`<`** (the Atari CLEAR key).

You can hold a live note over the playing loop, too — the pattern doesn't cut it
off, and your playing doesn't silence the pattern.

**Precise way — one step at a time (step entry):**
1. Press **SELECT** to arm recording, then press **START** to *stop the clock*.
2. Now each key you press fills **one step** and moves to the next. Build the
   melody note by note. Press **Space** for a rest (an empty step) and
   **Backspace** to delete the last step (the hint line shows
   `SPACE=REST   BACKSPACE=UNDO`). If the pattern already has steps, entry
   continues after the last one.
3. Press **START** to play your pattern back.

### 5.10 Add a drum lane to your pattern

Lay drums into the same pattern as your melody — in the same take, or in a new
take later (re-arming keeps what you recorded):

1. Turn **DRUM** up first (it's right there on the Sequencer page).
2. Press **SELECT** and play your melody on the first pass.
3. **Stay armed** and, on the next pass, **tap the `1` key on the beats you want
   a drum.** Those become drum hits in the pattern. Each step holds one thing,
   so tap the drums on the *empty* steps between notes — a drum on a note's step
   replaces that note.
4. Stop recording (**SELECT**). Play it back (**START**) — melody and drums play
   together from the one loop.

### 5.11 Save and recall your sounds (presets)

There are **4 preset slots**, pre-loaded with starter sounds (INIT, PAD, LEAD,
ARP). The sound you hear at power-on is slot 0, INIT.

**Load a preset:**
1. Select **PRESET** (page 2, the FX / Patch page — `Shift+P`).
2. Turn it Left/Right to pick a slot (0–3) — the sound changes the moment you
   land on a slot. Try them all.

**Save your own sound into a slot:**
1. Dial in a sound you like (any of the controls above).
2. Select **PRESET** and pick the slot you want to overwrite.
3. **Press the joystick fire button** (or **Return**) — your current sound is
   saved into that slot.

Now you can switch away and come back to it any time by selecting that slot.

**Keep your presets on disk.** The slots live in memory, so they're gone when
you switch the Atari off. With **PRESET** selected:
- **Shift+S** saves all four slots to the file `D:SYNTH.PRE`;
- **Shift+G** loads them back (the selected slot plays at once).

The PRESET box flashes `WROTE`, `READ` or `ERROR`. This needs a disk drive and a
DOS (e.g. boot DOS 2.5, then load the synth from it). The sound pauses for a
moment while the drive works. Without a disk you'll just see `ERROR` — your
slots are left as they were.

---

## 6. Controls cheat sheet

**Keyboard — play**
- `Q W E R T Y U I O P` — white notes (C D E F G A B C D E)
- `2 3 5 6 7 9 0` — black notes (sharps)
- `1` — drum hit (needs DRUM > 0)

**Keyboard — navigate (works without a joystick)**
- Arrow keys — Up/Down select a control, Left/Right adjust it (mirror the joystick)
- **Tab** / **Shift+Tab** — jump to the next / previous page
- **Return** — save to the selected preset slot (when PRESET is selected)
- **Shift+S** / **Shift+G** — save / load all preset slots to / from disk (when
  PRESET is selected)
- **Shift+`<`** (CLEAR) — wipe the sequencer pattern
- **Space** / **Backspace** — in step entry: enter a rest / delete the last step
- A control's **underlined letter** jumps straight to it (Shift+letter for the
  ones whose letter is also drawn inverse), e.g. `V`→VOLUME, `C`→CLOCK,
  `A`→ARPEGGIO, `H`→HP FILTER, `Shift+W`→WAVEFORM, `Shift+T`→TEMPO

**Joystick (port 1)**
- Up / Down — select a control (the highlight moves; pages flip automatically)
- Left / Right — turn the selected control down / up (auto-repeats when held)
- Fire — save the current sound to the selected preset slot (when PRESET is selected)

**Console keys**
- START — sequencer play / stop
- SELECT — sequencer record (real-time, keeps the pattern; press START while
  armed for step entry)
- OPTION — sustain pedal (hold to keep notes ringing)

**The three panel pages** (Tab to flip, or scroll Up/Down)
- Page 1 — Voice: WAVEFORM, VOLUME, OCTAVE, CLOCK, LFO RATE, LFO DEPTH, ATTACK,
  DECAY, SUSTAIN, RELEASE, ARPEGGIO, ARP MODE
- Page 2 — FX / Patch: DETUNE, HP FILTER, GLIDE, PRESET
- Page 3 — Sequencer: TEMPO, DRUM, RHYTHM (+ the step grid)

---

## 7. Troubleshooting / FAQ

**I turned a knob (DRUM / RHYTHM) but hear nothing.**
The drum needs **DRUM above 0** to be enabled *and* a trigger: tap key `1`, turn
**RHYTHM** up for an auto-beat, or sequence it. DRUM alone just sets how the hit
sounds.

**I can't play a chord by holding several keys.**
The Atari keyboard only senses one key at a time. Tap notes in quick succession,
or hold **OPTION** (sustain pedal) and tap them — they'll ring together.

**The notes sound too high / a bit out of tune.**
That's the default NORMAL clock (it plays in a high register and its tuning is
a little rough). Set **CLOCK** to **16-BIT** for accurate, in-tune pitch.

**Some controls are crossed out.**
You're in 16-BIT mode: HP FILTER, GLIDE, DRUM and RHYTHM don't work there. Set
CLOCK back to NORMAL or 15 KHZ to use them.

**Fewer notes ring at once than I expected.**
DETUNE (unison) uses two voices per note, DRUM keeps one channel for itself, HP
FILTER uses two channels as its clock, and 16-BIT pairs up channels. Each of
these lowers how many notes can sound together.

**How do I start a pattern over?**
Press **Shift+`<`** (CLEAR). SELECT never erases anything — it just punches in
on top of what's there (see 5.9 / 5.10).

**My melody plays but a held note keeps re-triggering / clicking in the loop.**
Hold the note longer while recording — held notes are stored as one strike plus
"ties" so they sustain smoothly. Very short rests between notes can sound choppy;
that's normal.

**I can't find a control.**
Keep pushing Up or Down — the selection scrolls through *all* controls across all
three pages and wraps around. Watch the highlighted (inverse) label — or just
press the control's letter shortcut to jump straight to it.

**Changing the OCTAVE didn't change a note that's already playing.**
Octave only affects the *next* note you play; notes already ringing keep their
pitch.

**OCTAVE won't go above +0.**
In NORMAL and 15 KHZ the 8-bit tuning can't play higher notes in tune, so OCTAVE
stops at +0 there. Set **CLOCK** to **16-BIT** to reach +1 and +2.

**The sequencer won't record drums.**
Make sure **DRUM > 0** first, then tap `1` while recording. (Not in 16-BIT mode.)

---

## 8. Tips

- **Play while you tweak.** Hold a note (or use OPTION) and adjust a knob to hear
  what it does in real time.
- **Start from a preset.** Load a slot you like (5.11), then tweak from there.
- **For a clean lead:** 16-BIT clock + a little LFO DEPTH for accurate pitch. For
  a brighter or sliding lead, stay on the NORMAL clock and add HP FILTER or
  GLIDE (neither works in 16-BIT).
- **For a pad:** slow ATTACK and RELEASE, high SUSTAIN, a touch of DETUNE, held
  with OPTION.
- **Build a groove:** record a short melody (5.9) and, still armed, overdub a
  drum lane (5.10); set the TEMPO, and let it loop while you play over the top.
- **Lost the sound you had?** If you saved it to a preset (5.11), just reselect
  that slot.

Have fun!
