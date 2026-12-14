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
  - [5.12 Play a song and turn the knobs](#512-play-a-song-and-turn-the-knobs)
- [6. Controls cheat sheet](#6-controls-cheat-sheet)
- [7. Troubleshooting / FAQ](#7-troubleshooting--faq)
- [8. Tips](#8-tips)

---

## 1. Starting up

Load `synth.xex` on an Atari 8-bit — **PAL** is what it is made for; NTSC works
with small tuning differences — (or `./build.sh run` to launch the
emulator). A **joystick in port 1** drives the control panel — or use the
**arrow keys** and letter shortcuts instead, so a keyboard alone is enough. If
you have a **paddle**, plug it into port 1 and it becomes a real knob (see
section 4).

When it boots you'll see the control panel across the top of the screen and a
piano keyboard drawn along the bottom. That's it — you're ready to play.

---

## 2. What you see on screen

- **The panel (top):** rows of **knobs** and switches — these are your sound
  controls. One control at a time is **highlighted** (its label drawn in inverse
  video on an orange bar); that's the one the joystick (or arrow keys) will change.
- **The note name (top-right):** shows what is sounding — the key you're
  holding, e.g. `C 4` (or `DRM`, `KIK`, `HAT` for the drum keys); when you're not
  playing, the note the sequencer is playing; otherwise it's blank.
- **The envelope picture (page 1, between the two columns):** a small graph of
  the note's loudness shape (see 5.1).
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
- **Page 2 — FX / Patch:** detune, the high-pass filter, glide, presets, the LFO
  destination and shape, and the pitch envelope.
- **Page 3 — Sequencer:** tempo (in BPM), drum, rhythm, swing, the 16-step grid
  where you build beats, and the song player (SONG, BASS — see 5.12).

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
- `1`, `4` and `8` are the **drum** keys — snare, kick and hat (more on that
  later). Just like a real piano, there's no black key in those two gaps, so `4`
  and `8` are free for drums.

Press a few keys. You should hear notes, see the key light up, and see the note
name appear top-right.

**Playing chords:** the Atari can only sense one key at a time, so to hold a
chord, either tap the notes in quick succession (they ring together for a moment)
or hold the **OPTION** console key as a sustain pedal — then every note you tap
keeps ringing until you let OPTION go.

**Changing octave quickly:** the `<` and `>` keys (without Shift) move the whole
keyboard down or up an octave, whatever control is highlighted.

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

**Got a paddle? Use it as a knob.** A paddle in joystick port 1 turns the
highlighted control directly: turn it and the value follows (fully clockwise =
maximum). It only does something while you turn it, so the keys and joystick
keep working alongside — and with no paddle plugged in nothing changes.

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
you let go). The small graph between the two columns on page 1 draws this shape
and redraws as you change any of the four (or VOLUME), so you can see what
you're doing.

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

**Add a pitch drop (plucks, zaps, toms):**
1. Select **PITCH ENV** (page 2 — `Shift+I`) and turn it up. Each new note now
   starts a little sharp and quickly falls onto its pitch.
2. Low values (2–4) sharpen the attack of a pluck; **15** is a drop of about four
   semitones over a third of a second — a zap or a tom.
3. Turn it back to **OFF** for normal notes. (It works in every CLOCK mode; with
   GLIDE on, notes that slide from the previous one don't get the drop.)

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

**Other things the LFO can do** (two more controls on page 2):
- **LFO DEST** (`F`) chooses what the LFO moves: **PITCH** (vibrato, the
  default), **VOLUME** (tremolo — the loudness pulses, dipping by up to half of
  LFO DEPTH) or **FILTER** (sweeps the HP FILTER up and down around its setting —
  turn HP FILTER above 0 first; like the filter, this doesn't work in 16-BIT).
- **LFO SHAPE** (`Shift+E`) chooses how it moves: **TRIANG** (smooth up and
  down, the default), **SQUARE** (jumps between two values), **RAMP** (rises,
  then snaps back) or **RANDOM** (a new random value each cycle).

Try LFO DEST = VOLUME with LFO DEPTH around 10 for a tremolo, or LFO SHAPE =
RANDOM on PITCH for a burbling computer sound.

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
while CLOCK is 16-BIT. (LFO, PITCH ENV and DETUNE still work.) Turn CLOCK back to
**NORMAL** for the brighter, 4-voice default.

**Want drums too?** Turn CLOCK one step further to **MIXED**: you keep one
perfectly tuned 16-bit voice, and **DRUM** and **RHYTHM** work again (only HP
FILTER and GLIDE are struck through). It plays one note at a time.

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
as the filter's clock; with the drum also on it plays one note at a time. If you
switch the filter or the drum on while holding a note, the note is struck again
on a free channel so it keeps sounding.)

### 5.8 Add drums

There's a drum voice with three sounds. First **enable it**, then trigger it.

1. Select **DRUM** (page 3, the Sequencer page — `Shift+D`), turn it up to **8**.
   This switches the drum on and sets how long each hit rings. (On its own,
   nothing happens yet — you need to *trigger* it.) While DRUM is on, the drum
   keeps one channel for itself, so melody notes get three voices instead of four.
2. **Tap the `1` key** — you get a snare hit each time. **`4`** is a kick (a
   low thump whose pitch falls) and **`8`** is a hi-hat (bright and short). With
   DRUM turned up the hits ring longer; turned low they're tight and short.

**Want an automatic beat?**
3. Select **RHYTHM** (also on page 3 — `Shift+H`) and turn it up. Now the snare
   pulses on its own, in time with the **TEMPO** control. Higher RHYTHM = more
   frequent hits. Turn RHYTHM to **0** to stop the auto-beat. While a sequencer
   pattern is playing, RHYTHM counts the pattern's steps, so the beat stays
   locked to your loop and restarts with it when you press START.

> If you turn DRUM (or RHYTHM) up and hear nothing: remember **DRUM must be
> above 0** to enable the drum at all, and you still need a trigger — tap `1`,
> `4` or `8`, or turn RHYTHM up, or sequence it (next section).

### 5.9 Record a pattern (the sequencer)

The sequencer records a 16-step loop. The console keys drive it:

- **START** = play / stop
- **SELECT** = record

Go to **page 3, the Sequencer page** (press Tab twice, or select TEMPO/DRUM/RHYTHM)
to see the step grid. Each step shows a glyph: **♪** note, **`-`** tie, **`·`**
rest, with a **↓** marking the step that's playing. A second row underneath is
the drum lane (see 5.10).

**TEMPO** is in beats per minute: the knob steps through 30, 40, 50 … 160, 180,
200 BPM and shows the number (it starts at 110). Each step of the grid is a
sixteenth note, so four steps make one beat and the 16 steps make one bar.

**Easiest way — play it in (real-time record):**
1. Press **SELECT** once (anything already in the pattern stays — press
   **Shift+`<`** first if you want to start empty). You get a **one-bar
   count-in**: four clicks, one per beat, the first one higher. Recording starts
   at step 0 right after the fourth beat. (What you play during the count-in
   isn't recorded — except a note played just before step 0, which counts as
   step 0.)
2. **Play notes** on the keyboard — each one is captured on the **nearest**
   step, so playing a touch early or late still lands where you meant. While
   recording is armed a **metronome** clicks on every beat (the first beat of the
   bar is higher).
3. Press **SELECT** again to stop recording. The loop keeps playing.
4. Press **START** to stop playback (and again to start it). Adjust **TEMPO** to
   taste.

While you stay armed the loop keeps going round, and playing on later passes
**overdubs** the pattern, so you can build it up in layers: a newly struck note
replaces whatever was on that step, while holding a note only fills empty steps.
Pressing SELECT again later **punches in on top of what you already have** — if
the loop is playing it carries on without restarting, and there's no count-in.
To wipe the pattern and start over, press **Shift+`<`** (the Atari CLEAR key).

The clicks come from the Atari's built-in console speaker (the key-click
speaker, heard with the TV sound), not from the POKEY sound chip, so the
metronome doesn't use up a voice. There are no clicks when recording isn't
armed.

You can hold a live note over the playing loop, too — the pattern doesn't cut it
off, and your playing doesn't silence the pattern.

**Precise way — one step at a time (step entry):**
1. Press **SELECT** to arm recording, then press **START** to *stop the clock*.
2. Now each key you press fills **one step** and moves to the next. Build the
   melody note by note. A drum key (`1`, `4`, `8`) fills a step with that drum
   and no note. Press **Space** for a rest (an empty step) and
   **Backspace** to delete the last step (the hint line shows
   `SPACE=REST  BKSP=UNDO  OPTION=ACCENT`). If the pattern already has steps, entry
   continues after the last one.
3. Press **START** to play your pattern back.

### 5.10 Add a drum lane to your pattern

The pattern has a second lane just for drums, so a step can hold a note **and**
a drum hit. On the grid it's the row under the notes: **`S`** = snare, **`K`** =
kick, **`H`** = hat. Lay drums in during the same take as your melody, or in a
new take later (re-arming keeps what you recorded):

1. Turn **DRUM** up first (it's right there on the Sequencer page).
2. Press **SELECT** and play your melody on the first pass.
3. **Stay armed** and, on the next pass, **tap `1` (snare), `4` (kick) or `8`
   (hat) on the beats you want a drum.** They go into the drum lane, so they
   don't erase the notes already on those steps.
4. Stop recording (**SELECT**). Play it back (**START**) — melody and drums play
   together from the one loop.

**Shift+`<`** (CLEAR) wipes both lanes. In step entry, **Backspace** removes the
note and the drum of the step it deletes.

**Give it a groove — SWING.** Select **SWING** on the Sequencer page
(`Shift+N`) and turn it up while a pattern plays. Every second step now comes a
little late, which turns a stiff loop into a shuffle. Around 10 is the classic
"triplet" feel; 0 (shown as OFF) is straight. SWING goes with the pattern, not
with the sound, so presets leave it alone.

**Make some notes louder — accents.** While recording (either way), **hold
OPTION as you play a note** to mark that step as accented. Once a pattern has an
accent, the accented notes play at full VOLUME and the rest a little quieter, so
the accents stand out. Accented steps are shown in inverse video on the drum
row of the grid. (While record is armed, OPTION marks accents instead of
sustaining notes.)

**Change key on the fly — transpose.** Start a pattern, then press **`X`**: the
transport row shows `XPOSE 00`. Now piano keys don't sound — each one **moves
the whole pattern** to that note: `Q` is the original key, `E` is four
semitones up, `T` seven, and so on. One bar becomes a whole chord progression.
Press `X` again to get your keys back; the pattern stays where you put it, so
you can play a melody over it. CLEAR, or arming record, puts it back to the
original key.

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
A slot remembers every control except PRESET itself and SWING — including TEMPO, DRUM and
RHYTHM.

**Keep your presets on disk.** The slots live in memory, so they're gone when
you switch the Atari off. With **PRESET** selected:
- **Shift+S** saves all four slots **and your sequencer pattern** (with its
  SWING and accents) to the file `D:SYNTH.PRE`;
- **Shift+G** loads them back (the selected slot plays at once).

The PRESET box flashes `WROTE`, `READ` or `ERROR`. This needs a disk drive and a
DOS (e.g. boot DOS 2.5, then load the synth from it). The sound pauses for a
moment while the drive works. Without a disk you'll just see `ERROR` — your
slots are left as they were. A `SYNTH.PRE` file saved by an older version still
loads (without a pattern — the one in memory stays); the oldest files' sounds
come in with LFO DEST = PITCH, LFO SHAPE = TRIANG and PITCH ENV = OFF.

### 5.12 Play a song and turn the knobs

The synth can play a song for you while **you** play the synth. Songs are
files on your disk (`.SNG`); the demo disk comes with classics.

1. Boot the synth from a disk with songs on it (it needs a DOS — see the
   README). Go to the **Sequencer page** (press **Tab** until you see the step
   grid) and select **SONG** in the bottom row (`Shift+G` — unless PRESET is
   selected: there Shift+G loads presets from disk). The drive spins:
   the synth reads the list of songs.
2. Turn **SONG** right to scroll through the names — **TURCA** is Mozart's
   *Rondo alla Turca*. Stop on a song and wait a second: it loads (the sound
   changes to the song's patch). **Return** loads at once.
3. Press **START**. The tune plays with a bass line. Press **START** again to
   stop.

Now the fun part — **the melody uses your current sound**. While it plays:

- Tab back to the Voice page and change **WAVEFORM** to BUZZ, then GRIT.
- Turn up **LFO DEPTH** for vibrato, or **PITCH ENV** for a "zap" on every note.
- Make **RELEASE** long and the notes smear into each other.
- Change **TEMPO** to speed the song up or slow it down, **OCTAVE** to move
  the melody.
- Play the keyboard over the top.

**BASS** (next to SONG, shortcut `B`) sets how loud the bass line is; **OFF**
turns it off.

**Make a song sound your way, and keep it.** While a song plays, turn the
knobs until you like it (WAVEFORM, LFO, the envelope, VOLUME, BASS…), then
select **SONG** and press **Shift+S**: the song file on the disk stores your
sound (and your pattern's drum lane, if you made one). SONG flashes **SAVED**;
next time the song loads, it sounds the way you left it.

**Drums with KING or TURCA:** these two songs bring a drum groove. Switch
**CLOCK** to **MIXED** while they play and you hear the melody with drums
instead of the bass line (MIXED has no bass: on the Atari a bass can only be
played in tune in 16-BIT). Back to **16-BIT** for melody + bass.

The demo disk has eight songs: **AIR** (Bach's *Air*), **KING** (Grieg's
*In the Hall of the Mountain King*, speeding up like the real thing),
**NACHT** (Mozart's *Eine kleine Nachtmusik*), **NOCTUR** (Chopin's
*Nocturne* Op. 9 No. 2), **SPRING** and **WINTER** (Vivaldi), **TOCCAT**
(Bach's *Toccata in D minor*, on an organ sound) and **TURCA** (Mozart's
*Rondo alla Turca*). Each plays in its written key and in tune (every note
within about a hundredth of a semitone), with the melody an octave lower
than written (it sounds warmer on the Atari). Each
brings its own sound — and then it's yours to change.

If SONG shows **NODISK**, the synth found no disk drive (`D:`); **NONE** means
the disk has no songs. Changed the disk? Turn SONG to **OFF** and press
**Return** to read the list again.

**Your own songs.** A MIDI file can be turned into a song file on a PC (see
the README, "MIDI song player"); copy it to the disk and it appears in the list.

---

## 6. Controls cheat sheet

**Keyboard — play**
- `Q W E R T Y U I O P` — white notes (C D E F G A B C D E)
- `2 3 5 6 7 9 0` — black notes (sharps)
- `1` / `4` / `8` — drum hit: snare / kick / hat (needs DRUM > 0)
- `<` / `>` (no Shift) — OCTAVE down / up, from anywhere
- `X` — TRANSPOSE mode on / off (a key then moves the playing pattern)
- **HELP** or **`?`** — show all the keys on screen (any key goes back)

**Keyboard — navigate (works without a joystick)**
- Arrow keys — Up/Down select a control, Left/Right adjust it (mirror the joystick)
- **Tab** / **Shift+Tab** — jump to the next / previous page
- **Return** — save to the selected preset slot (when PRESET is selected)
- **Shift+S** / **Shift+G** — save / load all preset slots to / from disk (when
  PRESET is selected)
- **Shift+`<`** (CLEAR) — wipe the sequencer pattern (notes and drums)
- **Space** / **Backspace** — in step entry: enter a rest / delete the last step
- A control's **underlined letter** jumps straight to it (Shift+letter for the
  ones whose letter is also drawn inverse), e.g. `V`→VOLUME, `C`→CLOCK,
  `A`→ARPEGGIO, `H`→HP FILTER, `F`→LFO DEST, `Shift+W`→WAVEFORM,
  `Shift+T`→TEMPO, `Shift+E`→LFO SHAPE, `Shift+I`→PITCH ENV, `Shift+N`→SWING,
  `Shift+G`→SONG, `B`→BASS (while PRESET is selected, Shift+G loads presets
  from disk instead)
- **Return** on **SONG** — load the song shown; at OFF, read the disk's song
  list again
- **Shift+S** on **SONG** — save your current sound into the loaded song

**Joystick (port 1)**
- Up / Down — select a control (the highlight moves; pages flip automatically)
- Left / Right — turn the selected control down / up (auto-repeats when held)
- Fire — save the current sound to the selected preset slot (when PRESET is selected)

**Paddle (port 1)**
- Turn — sets the selected control directly (fully clockwise = maximum)

**Console keys**
- START — sequencer play / stop
- SELECT — sequencer record (real-time, keeps the pattern; from stopped it
  counts in one bar first; press START while armed for step entry)
- OPTION — sustain pedal (hold to keep notes ringing); while record is armed:
  hold it to **accent** the note you record

**The three panel pages** (Tab to flip, or scroll Up/Down)
- Page 1 — Voice: WAVEFORM, VOLUME, OCTAVE, CLOCK, LFO RATE, LFO DEPTH, ATTACK,
  DECAY, SUSTAIN, RELEASE, ARPEGGIO, ARP MODE
- Page 2 — FX / Patch: DETUNE, HP FILTER, GLIDE, PRESET, LFO DEST, LFO SHAPE,
  PITCH ENV
- Page 3 — Sequencer: TEMPO, DRUM, RHYTHM, SWING, SONG, BASS (+ the step grid:
  notes and drum lane)

---

## 7. Troubleshooting / FAQ

**I turned a knob (DRUM / RHYTHM) but hear nothing.**
The drum needs **DRUM above 0** to be enabled *and* a trigger: tap `1`, `4` or `8`, turn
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

**I pressed SELECT and it just clicks — nothing is recorded yet.**
That's the count-in: four clicks (one bar), then recording starts at step 0. To
record without a count-in, start the loop with **START** first and then press
SELECT — it punches in straight away.

**I hear clicks while recording.**
That's the metronome — one click per beat while recording is armed. Press SELECT
again to disarm and it stops.

**LFO DEST is on FILTER but nothing happens.**
The LFO sweeps the HP FILTER, so **HP FILTER must be above 0** (and LFO DEPTH
too). It doesn't work in 16-BIT, where the filter is off.

**I turned the paddle and a control jumped.**
The paddle sets whichever control is highlighted to the knob's position. Leave
it alone (or unplug it) and it does nothing.

**Changing the OCTAVE didn't change a note that's already playing.**
Octave only affects the *next* note you play; notes already ringing keep their
pitch.

**OCTAVE won't go above +0.**
In NORMAL and 15 KHZ the 8-bit tuning can't play higher notes in tune, so OCTAVE
stops at +0 there. Set **CLOCK** to **16-BIT** to reach +1 and +2.

**The drums I recorded don't play.**
Recorded hits show up as `S`, `K`, `H` in the row under the notes. They only
sound when **DRUM > 0**, and not in 16-BIT mode.

---

## 8. Tips

- **Play while you tweak.** Hold a note (or use OPTION) and adjust a knob to hear
  what it does in real time.
- **Start from a preset.** Load a slot you like (5.11), then tweak from there.
- **For a clean lead:** 16-BIT clock + a little LFO DEPTH for accurate pitch. For
  a brighter or sliding lead, stay on the NORMAL clock and add HP FILTER or
  GLIDE (neither works in 16-BIT).
- **For a pluck or a tom:** short envelope (5.1) plus some PITCH ENV.
- **For a pad:** slow ATTACK and RELEASE, high SUSTAIN, a touch of DETUNE, held
  with OPTION.
- **Build a groove:** record a short melody (5.9) and, still armed, overdub a
  drum lane (5.10); set the TEMPO, and let it loop while you play over the top.
- **Lost the sound you had?** If you saved it to a preset (5.11), just reselect
  that slot.

Have fun!
