# Song sources

The demo songs (`*.SNG`, the files on the synth's disk `synth.atr`) are
converted from these MIDI files by `tools/build_songs.sh` (which holds each
song's arrangement choices: tracks, excerpt, transposition, suggested patch).
All of them come from the [Mutopia Project](https://www.mutopiaproject.org/).

The music itself is in the public domain. The **editions** (the typeset
scores and their MIDI files) are licensed by their Mutopia maintainers as
shown; a song converted from a CC BY-SA edition is a derivative and is shared
under the same licence.

| Song | Piece | Edition / Mutopia ID | Licence |
|---|---|---|---|
| `KING.SNG` ← `grieg_mountain_king.mid` | Edvard Grieg, *In the Hall of the Mountain King* (Peer Gynt Suite No. 1, Op. 46) | `GriegE/O46/Dans_l_antre_du_roi_de_la_montagne` | Public Domain |
| `TOCCATA.SNG` ← `bach_bwv565.mid` | J. S. Bach, *Toccata and Fugue in D minor*, BWV 565 (opening) | `BachJS/BWV565/ToccataFugue` | Public Domain |
| `AIR.SNG` ← `bach_bwv1068_air.mid` | J. S. Bach, *Air* ("on the G string"), BWV 1068 — adaptation for flute and guitar | `BachJS/BWV1068/bach_air_bmv_1068` | Public Domain |
| `TURCA.SNG` ← `mozart_kv331_alla_turca.mid` | W. A. Mozart, Piano Sonata KV 331, 3rd mvt *Rondo alla Turca* | `MozartWA/KV331/KV331_3_RondoAllaTurca` | Public Domain |
| `NACHT.SNG` ← `mozart_kv525_mvt1.mid` | W. A. Mozart, *Eine kleine Nachtmusik*, KV 525, 1st mvt (exposition) | `MozartWA/KV525/eine-kleine-nachtmusik-mvt1` | Public Domain |
| `NOCTURNE.SNG` ← `chopin_op9_no2.mid` | F. F. Chopin, *Nocturne* Op. 9 No. 2 | Mutopia-2014/12/18-1590, maintainer Renato Biolcati Rinaldi; source G. Schirmer, New York, 1881 ([piece page](https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=1590)) | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) |
| `SPRING.SNG` ← `vivaldi_spring_mvt1.mid` | A. Vivaldi, *La Primavera* (Spring), Op. 8 No. 1, 1st mvt *Allegro* | Mutopia-2010/02/08-301; source Performers' Facsimiles ([piece page](https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=301)) | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) |
| `WINTER.SNG` ← `vivaldi_winter_mvt2.mid` | A. Vivaldi, *L'Inverno* (Winter), Op. 8 No. 4, 2nd mvt *Largo* | Mutopia-2010/02/08-351; source Performers' Facsimiles ([piece page](https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=351)) | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) |

The CC BY-SA files here — `chopin_op9_no2.mid`, `vivaldi_spring_mvt1.mid`,
`vivaldi_winter_mvt2.mid` and the songs made from them, `NOCTURNE.SNG`,
`SPRING.SNG` and `WINTER.SNG` — are the Mutopia editions above (the Vivaldi
files are movements taken unchanged from each edition's MIDI archive),
converted to the synth's song format with `tools/midi2song.py`; they remain
under CC BY-SA 3.0.

Arrangement notes: every song plays in 16-BIT (the only clock mode in tune
across the range; see `docs/MIDI_PLAYER.md`), as a melody line (the highest
note of its tracks, played one octave below the score) and a bass line (the
lowest note of its tracks, at written pitch). All are in their written keys
and pass the converter's `--strict` check (nothing moved an octave, every note
in tune). The Toccata is the opening 32 quarter notes with its three mordents
written out (the MIDI file doesn't contain them); *Eine kleine Nachtmusik* is
the exposition (the first 224 quarter notes).

The Mountain King (theme from B1, bass down to B0) and the Nocturne (bass down
to G♯1) use the song-only A0–B1 extension of the 16-BIT range; the Mountain
King plays in its written key, B minor, with an accelerando from 100 to 200
BPM. How far off every note of every song is: [`TUNING.md`](TUNING.md).
