#!/bin/sh
# Assemble the synth and (optionally) launch it in atari800 (PAL).
set -e
cd "$(dirname "$0")"

mads synth.asm -o:synth.xex -l:synth.lst
echo "built synth.xex"

# memory-map sanity check: abort the build if new code/data would clobber a
# runtime region (linetab / framebuffer), the dlist crosses a 1KB boundary, or
# a packed variable overruns its neighbour. (set -e aborts on a non-zero exit.)
python3 tools/memcheck.py

# optional: emulator-free behaviour check of the binary just built (~10 s)
if [ "$1" = "check" ]; then
    python3 tools/offline/check.py
fi

if [ "$1" = "run" ]; then
    atari800 -pal synth.xex
fi
