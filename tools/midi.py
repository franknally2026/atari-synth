"""Minimal Standard MIDI File reader (format 0/1): notes with absolute times.

    python3 tools/midi.py FILE.mid            # list tracks: name, notes, range
    python3 tools/midi.py FILE.mid TRACK [N]  # first N notes of a track

read(path) -> (tracks, tempo_map, ppq)
  tracks: list of {"name", "notes": [(start_tick, end_tick, key, velocity)]}
  tempo_map: [(tick, microseconds_per_quarter)]
No dependencies, so the converter runs on a bare Python 3.
"""
import struct
import sys

NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def note_name(k):
    return f"{NAMES[k % 12]}{k // 12 - 1}"


def _vlq(b, i):
    v = 0
    while True:
        c = b[i]; i += 1
        v = (v << 7) | (c & 0x7F)
        if not c & 0x80:
            return v, i


def read(path):
    data = open(path, "rb").read()
    if data[:4] != b"MThd":
        raise ValueError("not a MIDI file")
    hlen, fmt, ntrk, ppq = struct.unpack(">IHHH", data[4:14])
    if ppq & 0x8000:
        raise ValueError("SMPTE time division not supported")
    pos = 8 + hlen
    tracks, tempo_map = [], []
    for _ in range(ntrk):
        if data[pos:pos + 4] != b"MTrk":
            raise ValueError("bad track chunk")
        tlen = struct.unpack(">I", data[pos + 4:pos + 8])[0]
        b = data[pos + 8:pos + 8 + tlen]
        pos += 8 + tlen
        i, t, run, name = 0, 0, 0, ""
        on, notes = {}, []
        while i < len(b):
            d, i = _vlq(b, i)
            t += d
            st = b[i]
            if st & 0x80:
                i += 1
                if st < 0xF0:
                    run = st
            else:
                st = run
            if st == 0xFF:
                typ = b[i]; ln, i = _vlq(b, i + 1)
                body = b[i:i + ln]; i += ln
                if typ == 0x03 and not name:
                    name = body.decode("latin-1").strip()
                elif typ == 0x51:
                    tempo_map.append((t, int.from_bytes(body, "big")))
                elif typ == 0x2F:
                    break
            elif st in (0xF0, 0xF7):
                ln, i = _vlq(b, i); i += ln
            else:
                hi, ch = st & 0xF0, st & 0x0F
                nd = 1 if hi in (0xC0, 0xD0) else 2
                a = b[i:i + nd]; i += nd
                if hi == 0x90 and a[1] > 0:
                    on.setdefault((ch, a[0]), []).append((t, a[1]))
                elif hi == 0x80 or (hi == 0x90 and a[1] == 0):
                    lst = on.get((ch, a[0]))
                    if lst:
                        s, v = lst.pop(0)
                        notes.append((s, t, a[0], v))
        notes.sort()
        tracks.append({"name": name, "notes": notes})
    tempo_map.sort()
    if not tempo_map or tempo_map[0][0] > 0:
        tempo_map.insert(0, (0, 500000))
    return tracks, tempo_map, ppq


def tick_to_seconds(tempo_map, ppq):
    """Return f(tick) -> seconds, honouring every tempo change."""
    segs, acc = [], 0.0
    for n, (tk, us) in enumerate(tempo_map):
        if n:
            ptk, pus = tempo_map[n - 1]
            acc += (tk - ptk) * pus / ppq / 1e6
        segs.append((tk, acc, us))

    def f(tick):
        for tk, sec, us in reversed(segs):
            if tick >= tk:
                return sec + (tick - tk) * us / ppq / 1e6
        return 0.0
    return f


if __name__ == "__main__":
    tracks, tm, ppq = read(sys.argv[1])
    sec = tick_to_seconds(tm, ppq)
    if len(sys.argv) == 2:
        print(f"ppq {ppq}, tempo changes {len(tm)}, first {60e6 / tm[0][1]:.1f} BPM")
        for n, tr in enumerate(tracks):
            ns = tr["notes"]
            if ns:
                lo, hi = min(x[2] for x in ns), max(x[2] for x in ns)
                poly = max(sum(1 for y in ns if y[0] <= x[0] < y[1]) for x in ns)
                print(f"track {n} {tr['name']!r}: {len(ns)} notes {note_name(lo)}..{note_name(hi)}"
                      f" max poly {poly}, {sec(ns[-1][1]):.1f} s")
            else:
                print(f"track {n} {tr['name']!r}: no notes")
    else:
        ns = tracks[int(sys.argv[2])]["notes"][:int(sys.argv[3]) if len(sys.argv) > 3 else 40]
        print(" ".join(f"{note_name(k)}@{sec(s):.2f}/{sec(e) - sec(s):.2f}" for s, e, k, v in ns))
