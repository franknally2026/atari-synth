# MIDI song player — design

Play a MIDI file on the synth: a **lead** part through the normal voice engine
(so every knob shapes it live while it plays) and a **bass** part on its own
channel with a fixed sound, with the pattern's **drum lane** and `RHYTHM`
playing along in the 8-bit modes. Songs are converted on the PC into a compact
stream and **loaded from disk through a menu**; nothing is kept in memory
until you pick a song.

Decisions (2026-12-14): lead + bass; drums play along; all songs on disk with
a menu (first built in, then moved to disk); songs default to 16-BIT after a
listening test (the 8-bit clocks were badly out of tune high up); the
converter checks tuning and articulates for the envelope.

## What the player sees

Two parameters on the **Sequencer page**, in a row under the grid:

| # | Name | Range | What it does |
|--:|---|---|---|
| 23 | `SONG` | OFF + the songs on the disk | A menu of `D:*.SNG`. The song shown loads when the knob rests ~1 s (or on Return / fire) and applies its suggested patch and, if the pattern is empty, its drum groove. |
| 24 | `BASS` | 0–15 (0 = OFF) | Bass part level. OFF frees its channel for the lead. |

- The directory is read the first time `SONG` is selected, and again on
  Return at `OFF` (a new disk). Up to 12 songs; the menu shows the first 6
  characters of each file name. Entry 0 reads `OFF`, `NONE` (no songs) or
  `NODISK` (no `D:`); a file that isn't a song shows `ERROR`.
- **START** plays / stops the song together with the pattern; the song loops.
  SELECT still arms recording (the song waits through a count-in).
- While a song is loaded the pattern's **note lane is silent** (the lead owns
  the sequencer's voice); its drum lane, accents, swing and `RHYTHM` play.
- Every knob acts on the lead while it plays. `TEMPO` changes the song's
  speed, `OCTAVE` transposes the lead. You can play the keyboard over it.
- Neither parameter is stored in presets (like `SWING`).
- **Shift+S** on `SONG` saves the current sound into the loaded song: the
  header's patch (the 21 preset values), the `BASS` byte and — with a pattern —
  the groove, then the whole file (it is all in `song_buf`) is written back with
  `PUT BYTES`. The cell flashes `SAVED` / `ERROR` for ~1.5 s.

## Song stream

Time unit: a **tick** = a 64th note = a quarter of a sequencer step, taken
from the tempo clock's phase (the top two bits of `tempo_hi`), so the song
and the pattern share one clock and `TEMPO` drives both. Swing delays only
the pattern's steps, not the song.

| Byte | Meaning |
|---|---|
| `$00`–`$40` | lead note on, absolute note index 0–64 (replaces the previous lead note) |
| `$41`–`$4F` | lead note on, A0–B1 (16-BIT range only; the engine's notes 65–79) |
| `$50`–`$5F` | dynamics: the melody plays n levels below `VOLUME` (n = 0–15) from its next note |
| `$80`–`$C0` | bass note on, index 0–64 |
| `$C4`–`$D2` | bass note on, A0–B1 |
| `$C1` | lead off |
| `$C2` | bass off |
| `$C3 n` | set `TEMPO` to position n (0–15) — accelerandos |
| `$E0`–`$FD` | wait 1–30 ticks |
| `$FE n` | wait n ticks (1–255) |
| `$FF` | end: loop to the start |
| others | reserved, skipped |

Note index = MIDI note − 36 in the 15 KHZ and 16-BIT clocks (index 24 = C4),
the same numbering the keyboard uses (`octave_base[OCTAVE] + key`). In 16-BIT
a song can also play **A0–B1** (MIDI 21–35): `chrom16x` (15 dividers, PAL and
NTSC, same formula as `chrom16`) gives them as notes 65–79. Only a song can
make those: `trigger_note` still clamps live notes and the arpeggiator to 64
(it lets 65–79 through only while `lead_on` sets `song_low`); in the 8-bit
modes `note_audf8` plays them two octaves up instead of reading past its
table, and the NOTE field names them (`A 0` … `B 1`).

A song = a 44-byte header + the stream:

| Offset | Bytes | |
|---|---|---|
| 0 | 6 | name (6 characters, shown on the panel) |
| 6 | 21 | suggested patch, in preset order (incl. `TEMPO`, `DRUM`, `RHYTHM`) |
| 27 | 1 | the song's `BASS` level (0 = leave `BASS` as it is) |
| 28 | 16 | drum groove (drum-lane bytes; all 0 = none) |
| 44 | … | stream |

A song file `NAME.SNG` is `SNG1` + header + stream (at most `SONG_MAX`
bytes, ~5.7 KB). The loader appends an `$FF` after what it read, and the
player stops after 32 events in one tick, so a damaged file can't run away.

## Channels

`mode_sync` gives the bass a channel and takes it away from the lead's
allocator (`alim`), the way `DRUM` and `HP FILTER` already do:

| Clock / effects | Bass channel | Lead voices |
|---|---|---|
| 8-bit, plain | 4 | 3 |
| 8-bit, `DRUM` | 3 | 2 |
| 8-bit, `HP FILTER` | 4 (its filter-clock writes are skipped) | 1 (filtered) |
| 8-bit, `HP FILTER` + `DRUM` | none (bass silent) | 1 |
| 16-BIT | pair 3+4 | 1 pair |
| MIXED | none (silent: no 8-bit bass is in tune) — channel 4 is the drum | 1 pair (ch1+2) |

A voice sounding on the bass channel is evicted (`ce_one`), and the voice
loop skips the bass channel, so every audio register still has one writer a
frame. The bass sound: SQUARE, instant attack to `BASS`, a slow decay to half
while held, a fast release.

## Code and memory

- `src/song.asm` — a segment at `$8000` (~1.3 KB): player, bass, the menu
  (directory read via CIO, `D:*.SNG`, IOCB #1) and the loader. Runtime-only
  RAM follows it: the file name, one directory line, the menu (12 × 8-char
  file names, 13 × 6-char panel names) and the song buffer up to `$9BFF`
  (nothing loads at `$9C00`+: OS screen memory / BASIC ROM). `memcheck`
  guards both. Variables on page `V2`.
- Small hooks in the existing code: `mode_sync` (`bass_sync`), the voice
  loop's bass-channel skip, the HP-filter channel-4 writes, `seq_tick`
  (note lane silent with a song), Return on `SONG`, the hint line, two
  parameter-table columns (SONG's range in `param_max` is set by the
  directory), and `tn_start`: a voice that is still sounding keeps its level
  when a new note takes it (the attack rises from there), so fast lines on one
  voice join without a click.

## Converter

`tools/midi2song.py` (pure Python; uses `tools/midi.py` and the synth's own
pitch tables via `tools/synthtest/notes.py`):

- `--lead TRACKS` / `--bass TRACKS`: the lead is the highest note sounding in
  those tracks at each moment, the bass the lowest.
- `--from` / `--to` (in quarter notes) cut an excerpt; `--transpose`;
  `--tempo BPM`; notes outside 0–64 are folded by octaves (and reported).
- Dynamics: when the melody's MIDI velocities vary, they become `$50+n`
  events (softest → `--dynamics-range` levels below `VOLUME`, default 6; loudest
  → 0); `--no-dynamics` turns them off. `--bass-level` goes into header byte 27.
- `--ramp BPM1:BPM2` writes `$C3` tempo events for an accelerando;
  `--ornament Q:OFFSETS` expands an ornament the MIDI doesn't contain (the
  Toccata's mordents) on every lead note starting at that time.
- **Clash detector.** For each clock mode: how far each lead / bass note lands
  from true pitch (median, worst, share over 25 cents), how many notes had to
  move an octave, and lead/bass pairs mistuned against each other by more
  than 30 cents. The lead is a must: if it doesn't fit, the converter refuses.
  The bass is dropped if over 10 % of it is out of tune or it clashes; drums
  are dropped in 16-BIT (no channel). `--clock` defaults to `16bit`;
  `--clock auto` picks an 8-bit clock when the lead stays in tune there
  (more voices, drums), `normal` / `15k` force one.
- **Articulation.** Knowing each note's length, the tempo (including ramps),
  the patch's envelope and how many voices the lead gets (1 in 16-BIT, 2–3 in
  8-bit), it ends each note early enough for its release to die away before
  the next note on that voice (never below half its written length,
  `--min-ring`). If the patch's `RELEASE` is too long for the music it is
  lowered (only where that clearly helps), and `ATTACK` if short notes would
  never reach their level; the rest join legato (see `tn_start`).
- Writes a `.SNG` file (`--sng`); `--asm` writes an include instead.

## Demo songs

Eight songs on `synth.atr` (built by `tools/build_songs.sh` with `--strict` and
`--lead-octave -1`; sources, credits and licences in `docs/songs/README.md`):
Grieg's *Mountain King* (`KING`), Bach's *Toccata* opening (`TOCCATA`) and *Air*
(`AIR`), Mozart's *Rondo alla Turca* (`TURCA`) and *Eine kleine Nachtmusik*
exposition (`NACHT`), Chopin's *Nocturne* Op. 9 No. 2 (`NOCTURNE`), Vivaldi's
*Spring* Allegro (`SPRING`) and *Winter* Largo (`WINTER`).

**Showcase rule.** A song goes on the disk only if it is faithful: in its
written key (no `--transpose`), no note moved an octave to fit the range, the
bass kept, every note within 5 cents. The melody plays an octave below the
score: around 700–900 Hz POKEY's square wave is piercing, an octave lower it is
warm. The Mountain King (theme from B1, bass to B0) and the Nocturne (bass to
G♯1) need the A0–B1 extension.

**Tuning.** `tools/tuning_report.py` writes `docs/songs/TUNING.md`: every
distinct note of every song, its target (equal temperament, A4 = 440 Hz) and
the synth's frequency on PAL and NTSC. All 6,053 notes: median 0.09 cents,
99 % within 0.62, worst 1.19 — only the rounding of each divider to a whole
number. The emulator's audio agrees (0.3–0.6 cents median on steady notes);
the one thing not yet checked is the `divider + 7` period on a real Atari.
