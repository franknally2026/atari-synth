#!/bin/sh
# Rebuild the demo songs (docs/songs/*.SNG, the files that go on the disk)
# from the MIDI scores in docs/songs/. Each song's arrangement choices are here.
#
# Showcase rule (--strict): a song goes on the disk only if it is faithful --
# in its written key, no note moved an octave to fit the synth's range, every
# note in tune. The melody plays one octave below the score (--lead-octave -1):
# POKEY's square wave is piercing around 700-900 Hz, warm an octave lower.
# The 16-BIT range is A0-E7 for songs (A0-B1 come from the song-only table
# chrom16x), which lets the Mountain King (theme from B1, bass to B0) and the
# Nocturne (bass to G#1) play in their written keys.
# KING and TURCA carry a drum groove: it plays when CLOCK is switched to MIXED
# (16-bit melody + drum; no bass there, since no 8-bit bass is in tune).
set -e
cd "$(dirname "$0")/.."
S=docs/songs
c() { python3 -I tools/midi2song.py "$@" --lead-octave -1 --strict; }

c $S/grieg_mountain_king.mid --name KING \
  --lead 1 --bass 2 --ramp 100:200 \
  --patch 0,12,2,0,8,0,0,3,7,3,0,0,0,0,0,0,0,0,8,6,0 \
  --groove 130,0,3,0,1,0,3,0,2,0,3,0,1,0,3,0 \
  --sng $S/KING.SNG
c $S/chopin_op9_no2.mid --name NOCTURNE \
  --lead 1 --bass 2 \
  --patch 0,12,2,0,6,3,1,4,10,4,0,0,0,0,0,0,0,0,8,0,0 \
  --sng $S/NOCTURNE.SNG
c $S/bach_bwv565.mid --name TOCCATA \
  --lead 1,2 --bass 2,3 --to 32 \
  --ornament 0:0,-2 --ornament 2:0,-2 --ornament 4:0,-2 \
  --patch 0,13,2,0,8,0,1,2,13,6,0,0,0,0,0,0,0,0,3,0,0 \
  --sng $S/TOCCATA.SNG
c $S/mozart_kv331_alla_turca.mid --name TURCA \
  --lead 1 --bass 2 \
  --patch 0,12,2,0,8,0,0,3,7,3,0,0,0,0,0,0,0,0,8,5,0 \
  --groove 130,0,3,0,1,0,3,0,130,0,3,0,1,0,3,3 \
  --sng $S/TURCA.SNG
c $S/mozart_kv525_mvt1.mid --name NACHT \
  --lead 1 --bass 4 --to 224 \
  --patch 0,12,2,0,9,2,0,2,10,3,0,0,0,0,0,0,0,0,8,0,0 \
  --sng $S/NACHT.SNG
c $S/bach_bwv1068_air.mid --name AIR \
  --lead 1 --bass 2 \
  --patch 0,11,2,0,6,4,2,3,12,4,0,0,0,0,0,0,0,0,8,0,0 \
  --sng $S/AIR.SNG
c $S/vivaldi_spring_mvt1.mid --name SPRING \
  --lead 1,2 --bass 5 \
  --patch 0,12,2,0,10,2,0,2,10,3,0,0,0,0,0,0,0,0,8,0,0 \
  --sng $S/SPRING.SNG
c $S/vivaldi_winter_mvt2.mid --name WINTER \
  --lead 1 --bass 5 \
  --patch 0,11,2,0,6,4,2,3,12,4,0,0,0,0,0,0,0,0,8,0,0 \
  --sng $S/WINTER.SNG
