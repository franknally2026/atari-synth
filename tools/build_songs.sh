#!/bin/sh
# Rebuild the demo songs (docs/songs/*.SNG, the files that go on the disk)
# from the MIDI scores in docs/songs/. Each song's arrangement choices are here.
set -e
cd "$(dirname "$0")/.."
S=docs/songs
c() { python3 -I tools/midi2song.py "$@"; }

c $S/grieg_mountain_king.mid --name M.KING \
  --lead 1 --bass 2 --transpose 1 --ramp 100:200 \
  --patch 0,12,2,0,8,0,0,3,7,3,0,0,0,0,0,0,0,0,8,6,0 \
  --groove 2,0,3,0,1,0,3,0,2,0,3,0,1,0,3,0 \
  --sng $S/KING.SNG
c $S/bach_bwv565.mid --name BACH \
  --lead 1,2 --bass 2,3 --to 32 \
  --ornament 0:0,-2 --ornament 2:0,-2 --ornament 4:0,-2 \
  --patch 0,13,2,0,8,0,1,2,13,6,0,0,0,0,0,0,0,0,3,0,0 \
  --sng $S/TOCCATA.SNG
c $S/mozart_kv331_alla_turca.mid --name TURCA \
  --lead 1 --bass 2 \
  --patch 0,12,2,0,8,0,0,3,7,3,0,0,0,0,0,0,0,0,8,0,0 \
  --sng $S/TURCA.SNG
c $S/mozart_kv525_mvt1.mid --name NACHT \
  --lead 1 --bass 4 --to 224 \
  --patch 0,12,2,0,9,2,0,2,10,3,0,0,0,0,0,0,0,0,8,0,0 \
  --sng $S/NACHT.SNG
c $S/bach_bwv1068_air.mid --name AIR \
  --lead 1 --bass 2 \
  --patch 0,11,2,0,6,4,2,3,12,4,0,0,0,0,0,0,0,0,8,0,0 \
  --sng $S/AIR.SNG
c $S/chopin_op9_no2.mid --name NOCTURNE \
  --lead 1 --bass 2 \
  --patch 0,12,2,0,6,3,1,4,10,4,0,0,0,0,0,0,0,0,8,0,0 \
  --sng $S/NOCTURNE.SNG
c $S/vivaldi_spring_mvt1.mid --name SPRING \
  --lead 1,2 --bass 5 \
  --patch 0,12,2,0,10,2,0,2,10,3,0,0,0,0,0,0,0,0,8,0,0 \
  --sng $S/SPRING.SNG
c $S/vivaldi_winter_mvt2.mid --name WINTER \
  --lead 1 --bass 5 \
  --patch 0,11,2,0,6,4,2,3,12,4,0,0,0,0,0,0,0,0,8,0,0 \
  --sng $S/WINTER.SNG
