#!/usr/bin/env python3
"""Emulator-free checks of the SHIPPING binary (synth.xex), on the offline 6502
simulation in sim6502.py. Run from the repo root after ./build.sh:

    python3 tools/offline/check.py [--seeds N] [--frames N]

It covers what the emulator suite cannot see or does not reach:
  * the order of POKEY writes inside one frame (no register may be written
    with two different values in a frame = two routines fighting over a channel);
  * the true boot state (no pokes) and step entry reached with the console keys;
  * a chaos fuzz of real input (keys, console, joystick) with invariants every
    frame, including "a held key is audible on a channel it owns" and "no write
    outside the RAM the program owns".
Exit code 1 on any failure. See sim6502.py for what the simulation is not.
"""
import collections
import itertools
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
from sim6502 import Machine  # noqa: E402

XEX, LST = os.path.join(ROOT, "synth.xex"), os.path.join(ROOT, "synth.lst")
REG = ["AUDF1", "AUDC1", "AUDF2", "AUDC2", "AUDF3", "AUDC3", "AUDF4", "AUDC4", "AUDCTL"]
PIANO = [0x2F, 0x1E, 0x2E, 0x1A, 0x2A, 0x28, 0x1D, 0x2D, 0x1B, 0x2B, 0x33, 0x0B, 0x0D, 0x30,
         0x08, 0x32, 0x0A]
PLAIN = [0x10, 0x12, 0x00, 0x05, 0x3A, 0x3E, 0x3F, 0x23, 0x39, 0x3D, 0x38]
SHIFT = [0x2E, 0x08, 0x00, 0x28, 0x3F, 0x0A, 0x2D, 0x3A, 0x39, 0x2A, 0x0D, 0x23]
ARROWS = [0x0E, 0x0F, 0x06, 0x07]
# Tab, Shift+Tab, Return, Space, Backspace, Shift+< (CLEAR), drum key, dead keys.
# (No Shift+S / Shift+G: disk I/O calls the OS, which is not modelled.)
OTHER = [0x2C, 0x2C | 0x40, 0x0C, 0x21, 0x34, 0x36 | 0x40, 0x1F, 0x18, 0x35, 0x1C, 0x36, 0x37, 0x16, 0x11, 0x26 | 0x40]

results = []


def check(name, ok, detail=""):
    results.append(ok)
    print(f"  {'PASS' if ok else 'FAIL'} {name}" + (f"  [{detail}]" if detail else ""))


def new(display=False):
    m = Machine(XEX, LST, display=display)
    m.frame(5)
    return m


def tap_console(m, bits):
    m.consol = bits; m.frame(2); m.consol = 0; m.frame(2)


def tap_key(m, code, hold=3):
    m.key = code; m.frame(hold); m.key = None; m.frame(3)


def conflicts(m, f0, f1):
    """{register: (frame, [(value, cycle)])} for audio registers written with
    more than one distinct value inside a frame"""
    bad = {}
    for f in range(f0, f1 + 1):
        seen = collections.defaultdict(list)
        for t, a, v in m.frame_writes(f):
            if a <= 0xD208:
                seen[a - 0xD200].append((v, t))
        for r, l in seen.items():
            if len(set(v for v, _ in l)) > 1:
                bad.setdefault(REG[r], (f, [(hex(v), t) for v, t in l]))
    return bad


def boot_and_step_entry():
    print("[boot state + step entry from boot]")
    m = new()
    check("boot: empty loop length 0, transport stopped, gates free",
          (m.get("seq_len"), m.get("seq_play"), m.get("seq_rec"), m.get("held_voice"), m.get("seq_voice"))
          == (0, 0, 0, 0xFF, 0xFF))
    tap_console(m, 2); tap_console(m, 1)            # SELECT, then START while armed
    check("SELECT then START = step entry", (m.get("seq_rec"), m.get("seq_play")) == (1, 0))
    for k in (0x2F, 0x2E, 0x2A):
        tap_key(m, k)
    st = (m.get("seq_len"), m.get("seq_wpos"), [m.get("seq_notes", i) for i in range(4)])
    check("3 notes -> a 3-step loop", st == (3, 3, [0, 2, 4, 0xFF]), str(st))
    for _ in range(4):
        tap_key(m, 0x34)
    check("Backspace past the first step leaves an empty pattern, length 0",
          (m.get("seq_len"), m.get("seq_wpos")) == (0, 0), f"len {m.get('seq_len')}")


def channel_ownership():
    print("[channel ownership: HP FILTER / DRUM switched on under a sounding note]")
    for lastv, param, nm in ((1, "hpf_cut", "HPF, note on voice 2"), (2, "hpf_cut", "HPF, note on voice 3"),
                             (2, "drum_dec", "DRUM, note on voice 3")):
        m = new()
        m.set("last_voice", lastv); m.key = 0x2A; m.frame(12)
        v0 = m.get("held_voice")
        m.set(param, 8); m.frame(4)
        f0 = m.nframe + 1; m.frame(20)
        v1 = m.get("held_voice")
        lv = [m.get("voice_level", i) for i in range(4)]
        last = {a: v for t, a, v in m.frame_writes()}
        ok = (v0 == lastv + 1 and v1 != 0xFF and v1 < (2 if param == "hpf_cut" else 3) and lv[v1] > 0
              and lv[3] == 0 and (param != "hpf_cut" or lv[2] == 0) and last.get(0xD201 + 2 * v1, 0) & 15)
        check(f"{nm}: the held note moves to a free voice and sounds", bool(ok),
              f"held {v0}->{v1} levels {lv}")
        check(f"{nm}: one value per register per frame", not conflicts(m, f0, m.nframe),
              str(conflicts(m, f0, m.nframe)))
    m = new(); m.set("drum_dec", 8); m.frame(2); f0 = m.nframe + 1
    m.key = 0x1F; m.frame(20); m.key = None
    check("drum hit ringing: channel 4 has a single writer", not conflicts(m, f0, m.nframe),
          str(conflicts(m, f0, m.nframe)))


def write_survey():
    print("[POKEY write survey: 128 mode combinations (4 clocks), held key + pattern + drum steps]")
    bad = {}
    for clk, hpf, drum, det, glide, arp in itertools.product((0, 1, 2, 3), (0, 8), (0, 6), (0, 12), (0, 6), (0, 12)):
        m = new()
        m.set("clock15", clk); m.frame(3)
        for k, v in (("hpf_cut", hpf), ("drum_dec", drum), ("detune", det), ("porta_rate", glide),
                     ("arp_rate", arp), ("drum_beat", 14 if drum else 0)):
            m.set(k, v)
        for i, n in enumerate([0, 0xFD, 7, 0xFF, 12, 0xFD, 0xFE, 4]):
            m.set("seq_notes", n, i)
        m.set("seq_len", 8); m.set("tempo", 13)
        tap_console(m, 1)
        f0 = m.nframe + 1
        m.key = 0x2B; m.frame(40); m.key = None; m.frame(20)
        c = conflicts(m, f0, m.nframe)
        stray = [(hex(a), v) for f in range(f0, m.nframe + 1) for t, a, v in m.frame_writes(f)
                 if a > 0xD208 and not (a == 0xD20A or (a == 0xD20F and v == 3))]
        if c or stray:
            bad[f"clk{clk} hpf{hpf} drum{drum} det{det} gl{glide} arp{arp}"] = c or stray[:3]
    check("no register written with two values in a frame; no stray POKEY writes", not bad,
          f"{len(bad)} combos, e.g. {list(bad.items())[:2]}" if bad else "128 combos")


def _s8(v):
    return v - 256 if v > 127 else v


def _start(m):
    tap_console(m, 1)


def features():
    print("[tempo clock: TEMPO -> BPM, a step = a sixteenth note]")
    bad = []
    for t in (0, 5, 8, 12, 15):
        m = new()
        m.set("tempo", t); m.set("seq_len", 16)
        m.consol = 1; m.frame(1); m.consol = 0
        steps, last = 0, m.get("seq_pos")
        for _ in range(750):                       # 15 s -> BPM*4*15/60 = BPM steps
            m.frame()
            p = m.get("seq_pos")
            steps += p != last
            last = p
        bpm = m.get("bpm_tab", t)
        if abs(steps - bpm) > 1:
            bad.append((t, bpm, steps))
    check("steps in 15 s == BPM for TEMPO 0/5/8/12/15", not bad, f"(tempo, bpm, steps) {bad}")

    print("[count-in + metronome on the console speaker]")
    m = new(); m.set("tempo", 12)
    tap_console(m, 2)                               # SELECT from stopped
    pos, clicks0 = [], m.get("click_n")
    m.key = 0x2F; m.frame(4); m.key = None          # a key during the count-in
    for _ in range(200):
        m.frame(); pos.append(m.get("seq_pos"))
        if m.get("seq_cnt") == 0:
            break
    clicks = (m.get("click_n") - clicks0) & 0xFF
    check("4 clicks during the count-in, head parked on step 0, nothing recorded",
          clicks + (1 if clicks0 else 0) == 4 and set(pos) == {0}
          and [m.get("seq_notes", i) for i in range(16)] == [0xFF] * 16,
          f"clicks {clicks}+{clicks0} pos {sorted(set(pos))}")
    check("the click toggles the speaker and parks it at 8, bits 0-2 always 0",
          len(m.speaker) >= 24 and m.speaker[-1][1] == 8 and all(v in (0, 8) for _, v in m.speaker),
          f"{len(m.speaker)} writes")
    n0 = m.get("click_n")
    for _ in range(64):                             # 8 steps of the take at ~7 frames
        m.frame()
    check("metronome clicks on every beat while armed", (m.get("click_n") - n0) & 0xFF >= 2,
          f"{(m.get('click_n') - n0) & 0xFF} clicks in 64 frames")
    tap_console(m, 2)
    n0 = m.get("click_n"); m.frame(80)
    check("no clicks once disarmed", m.get("click_n") == n0)

    print("[real-time recording quantises to the NEAREST step]")
    def take(offset):
        """arm on a running loop, strike a key `offset` frames after step 4's tick"""
        m = new(); m.set("tempo", 5)                # 80 BPM: 9.4 frames a step
        m.set("seq_len", 16)
        _start(m); tap_console(m, 2)                # play, then punch in (no count-in)
        last = m.get("seq_pos")
        while True:                                 # wait for the tick that plays step 4
            m.frame(); p = m.get("seq_pos")
            if p != last and last == 4:
                break
            last = p
        m.frame(offset) if offset else None
        m.key = 0x2A; m.frame(2); m.key = None; m.frame(30)
        return [i for i in range(16) if m.get("seq_notes", i) == 4]
    early, late = take(1), take(7)
    check("1 frame after the tick -> that step (4); 7 frames after -> the next (5)",
          early == [4] and late == [5], f"early {early} late {late}")

    print("[drum lane: a step carries a note AND a drum; three drum sounds]")
    m = new(); m.set("drum_dec", 6)
    tap_console(m, 2); tap_console(m, 1)            # step entry
    tap_key(m, 0x2F); tap_key(m, 0x1F); tap_key(m, 0x18); tap_key(m, 0x35)
    st = ([m.get("seq_notes", i) for i in range(4)], [m.get("seq_drum", i) for i in range(4)], m.get("seq_len"))
    check("step entry: note, then 1 / 4 / 8 -> drum lane 1/2/3 with rests in the note lane",
          st == ([0, 0xFF, 0xFF, 0xFF], [0, 1, 2, 3], 4), str(st))
    tap_key(m, 0x34)
    check("Backspace clears the drum lane of the deleted step", m.get("seq_drum", 3) == 0 and m.get("seq_len") == 3)
    m = new(); m.set("drum_dec", 6); m.set("seq_len", 4)
    m.set("seq_notes", 7, 0); m.set("seq_drum", 2, 0)
    _start(m); m.frame(1)
    last = {a: v for t, a, v in m.frame_writes()}
    check("playback: step 0 fires its note and its drum together",
          m.get("seq_voice") != 0xFF and m.get("drum_level") == 15 and m.get("drum_id") == 1,
          f"seq_voice {m.get('seq_voice')} drum_level {m.get('drum_level')} id {m.get('drum_id')}")
    tap_console(m, 1)
    for key, did, dist in ((0x1F, 0, 0x00), (0x18, 1, 0xA0), (0x35, 2, 0x80)):
        m = new(); m.set("drum_dec", 8); m.frame(2)
        m.key = key; f0 = m.nframe + 1; m.frame(6); m.key = None
        w = [(a, v) for f in range(f0, m.nframe + 1) for t, a, v in m.frame_writes(f)]
        audf = [v for a, v in w if a == 0xD206]
        audc = [v for a, v in w if a == 0xD207]
        ok = m.get("drum_id") == did and audc and all(c & 0xF0 == dist for c in audc) and audc[0] & 15 == 15
        if did == 1:
            ok = ok and audf == sorted(audf) and audf[-1] > audf[0]      # pitch falls
        else:
            ok = ok and len(set(audf)) == 1
        check(f"drum key {key:#04x}: sound {did}, distortion {dist:#04x}", bool(ok), f"AUDF {audf[:4]} AUDC {[hex(c) for c in audc[:3]]}")
    m = new(); m.set("drum_dec", 6); m.set("seq_len", 4); m.set("seq_notes", 0xFD, 1)
    _start(m)
    hit = False
    for _ in range(30):
        m.frame(); hit = hit or m.get("drum_level") == 15
    check("an old pattern's $FD step in the note lane still plays the snare", hit)

    print("[LFO shapes and destinations]")
    def run(dest, shape, hpf=0, frames=80):
        m = new()
        for k, v in (("lfo_depth", 15), ("lfo_rate", 12), ("lfo_dest", dest), ("lfo_shape", shape),
                     ("hpf_cut", hpf), ("volume", 12), ("sus_level", 12)):
            m.set(k, v)
        m.key = 0x2A; m.frame(12)
        f0 = m.nframe + 1; vals = []
        for _ in range(frames):
            m.frame(); vals.append(_s8(m.get("lfo_val")))
        w = [(a, v) for f in range(f0, m.nframe + 1) for t, a, v in m.frame_writes(f)]
        return vals, {a: [v for x, v in w if x == a] for a in (0xD200, 0xD201, 0xD204)}
    vals, w = run(0, 0)
    check("PITCH + TRIANG (the default): AUDF moves, level steady",
          len(set(w[0xD200])) >= 3 and len(set(w[0xD201])) == 1, f"AUDF {sorted(set(w[0xD200]))}")
    vals, w = run(1, 0)
    lv = [c & 15 for c in w[0xD201]]
    check("VOLUME: level dips by up to 7 and the pitch stays put",
          len(set(w[0xD200])) == 1 and max(lv) == 12 and 4 <= min(lv) <= 6, f"levels {min(lv)}..{max(lv)}")
    vals, w = run(2, 0, hpf=8)
    check("FILTER: the cutoff clock sweeps around (16-HPF)*4 = 32, the note's AUDF stays put",
          len(set(w[0xD200])) == 1 and min(w[0xD204]) <= 26 and max(w[0xD204]) >= 38 and min(w[0xD204]) >= 24 and max(w[0xD204]) <= 40,
          f"AUDF3 {min(w[0xD204])}..{max(w[0xD204])}")
    vals, _ = run(0, 1)
    check("SQUARE: two values, +peak and -peak", sorted(set(vals)) == [-8, 7] or sorted(set(vals)) == [-8, 8], f"{sorted(set(vals))}")
    vals, _ = run(0, 2)
    rises = sum(b >= a for a, b in zip(vals, vals[1:]))
    check("RAMP: rises, then snaps back", rises >= len(vals) - 12 and min(vals) <= -7 and max(vals) >= 7, f"{rises}/{len(vals)}")
    vals, _ = run(0, 3)
    runs = [len(list(g)) for _, g in itertools.groupby(vals)]
    check("RANDOM: held values that change once a cycle", len(set(vals)) >= 4 and max(runs) >= 5, f"{len(set(vals))} values")

    print("[pitch envelope]")
    m = new(); m.set("pitch_env", 12); m.set("volume", 12)
    m.key = 0x2F; f0 = m.nframe + 1; m.frame(20); m.key = None
    audf = [v for f in range(f0, m.nframe + 1) for t, a, v in m.frame_writes(f) if a == 0xD200]
    target = m.get("chromatic", 24)
    check("a new note starts sharp (smaller AUDF) and lands on pitch within 12 frames",
          audf[0] <= target - 4 and audf == sorted(audf) and audf[12] == target and audf[-1] == target,
          f"AUDF {audf[:14]} target {target}")
    m = new(); m.key = 0x2F; f0 = m.nframe + 1; m.frame(6)
    audf = [v for f in range(f0, m.nframe + 1) for t, a, v in m.frame_writes(f) if a == 0xD200]
    check("PITCH ENV 0: on pitch from the first frame", set(audf) == {target}, f"{audf}")

    print("[paddle knob, octave keys]")
    m = new(); m.set("cur_param", 1)                # VOLUME, boots at 10
    m.frame(5)
    v0 = m.get("volume")
    m.pot = 226; m.frame(3); v1 = m.get("volume")   # 2 counts of jitter
    m.pot = 0; m.frame(3); v2 = m.get("volume")
    m.pot = 228; m.frame(3); v3 = m.get("volume")
    m.pot = 114; m.frame(3); v4 = m.get("volume")
    check("no paddle / jitter: untouched; full right = 15; full left = 0; middle = 7 or 8",
          (v0, v1, v2, v3) == (10, 10, 15, 0) and v4 in (7, 8), f"{(v0, v1, v2, v3, v4)}")
    m.set("cur_param", 3); m.pot = 0; m.frame(3)
    check("the paddle respects each param's range (CLOCK max 3, MIXED)", m.get("clock15") == 3)
    m = new()
    tap_key(m, 0x37); o1 = m.get("octave"); tap_key(m, 0x36); tap_key(m, 0x36); o2 = m.get("octave")
    for _ in range(4):
        tap_key(m, 0x36)
    check("> and < step OCTAVE (capped at +0 in NORMAL, floor -2); the selection stays",
          (o1, o2, m.get("octave"), m.get("cur_param")) == (2, 0, 0, 0), f"{(o1, o2, m.get('octave'))}")

    print("[disk: a SYN1 bank spreads into the current layout]")
    m = new()
    buf = m.L["disk_buf"] + 4
    old = [[(s * 20 + i) & 15 for i in range(18)] for s in range(4)]
    for s_ in range(4):
        for i in range(18):
            m.cpu.mem[buf + s_ * 18 + i] = old[s_][i]
    m.call("dld_spread")
    got = [list(m.cpu.mem[buf + s_ * 21: buf + s_ * 21 + 21]) for s_ in range(4)]
    want = [o[:15] + [0, 0, 0] + o[15:] for o in old]
    check("4 x 18 -> 4 x 21: new params 0, TEMPO/DRUM/RHYTHM moved up", got == want)

    print("[display: NOTE field, envelope picture, focus bar, drum row]")
    m = Machine(XEX, LST, display=True); m.frame(40)
    fb = lambda x, y: m.cpu.mem[m.cpu.mem[m.L["linetab_lo"] + y] + (m.cpu.mem[m.L["linetab_hi"] + y] << 8) + x // 8]
    peak_row = 71 - 2 * m.get("volume")
    col = lambda y: [fb(x, y) for x in range(128, 160, 8)]
    check("envelope picture drawn: base line and a pixel on the peak row",
          any(col(71)) and any(col(peak_row)) and not any(col(peak_row - 2)), f"peak row {peak_row}: {col(peak_row)}")
    before = [col(y) for y in range(40, 72)]
    m.set("atk_rate", 12); m.frame(6)
    check("it redraws when ATTACK changes", [col(y) for y in range(40, 72)] != before)
    m.key = 0x2F; m.frame(4)
    d1 = m.get("prev_dnote")
    m.key = 0x36; m.frame(1); m.key = 0x2F; m.frame(6)        # octave down while "holding"
    d2 = m.get("prev_dnote"); m.key = None; m.frame(4)
    check("NOTE field shows the sounding note (an OCTAVE change waits for the next key)", (d1, d2, m.get("prev_dnote")) == (24, 12, 0xFF),
          f"{(d1, d2, m.get('prev_dnote'))}")
    m.set("seq_notes", 9, 0); m.set("seq_len", 2); m.set("tempo", 0)
    tap_console(m, 1); m.frame(4)
    check("... and shows the sequencer's note when no key is down", m.get("prev_dnote") == m.get("octave") * 12 + 9,
          f"{m.get('prev_dnote')}")
    tap_console(m, 1)
    m.set("seq_drum", 2, 3); m.set("cur_param", m.L["PG2BASE"])
    hidden = 0
    for _ in range(40):
        m.frame()
        if m.get("rd_lbl") <= m.get("cur_param") and m.get("pm_prevp") != 0xFF:
            hidden += 1
    kglyph = [m.cpu.mem[0xE000 + 0x2B * 8 + i] for i in range(8)]     # ROM font is absent offline: zeros
    check("focus bar stays hidden until its label is drawn", hidden == 0 and m.get("pm_prevp") == m.L["PG2BASE"],
          f"{hidden} early frames, bar on {m.get('pm_prevp')}")
    check("grid redraw finished (both rows)", m.get("seq_dirty") == 0)


def swing_accent():
    print("[SWING: odd steps come late, the bar keeps its length]")
    def ticks(sw, frames=600):
        """frame numbers on which each step plays -> ([even-step frames], [odd-step frames])"""
        m = new(); m.set("tempo", 5); m.set("swing", sw); m.set("seq_len", 16)
        _start(m)
        ev, od, last = [], [], m.get("seq_pos")
        for f in range(frames):
            m.frame(); p = m.get("seq_pos")
            if p != last:
                (od if last & 1 else ev).append(f)
                last = p
        return ev, od
    def lag(ev, od):
        """mean of (odd step's frame - the even step before it), in frames"""
        d = [o - max(e for e in ev if e < o) for o in od if any(e < o for e in ev)]
        return sum(d) / len(d)
    e0, o0 = ticks(0); e1, o1 = ticks(10)
    step = 750 / 80
    check("SWING 0: an odd step falls one step after the even one", abs(lag(e0, o0) - step) < 0.6,
          f"{lag(e0, o0):.2f} frames, step {step:.2f}")
    want = step * (1 + 10 * 8 / 256)
    check("SWING 10: odd steps come 10/32 of a step later", abs(lag(e1, o1) - want) < 0.8,
          f"{lag(e1, o1):.2f} frames, want {want:.2f}")
    check("... the even steps stay on the grid (same count, same frames +-1)",
          len(e0) == len(e1) and all(abs(a - b) <= 1 for a, b in zip(e0, e1)),
          f"{len(e0)} / {len(e1)} even steps")
    m = new(); m.set("tempo", 5); m.set("swing", 15)
    tap_console(m, 2)                               # count-in: 16 un-swung ticks
    fr, c0 = [], m.get("seq_cnt")
    for f in range(200):
        m.frame(); c = m.get("seq_cnt")
        if c != c0:
            fr.append(f); c0 = c
        if c == 0:
            break
    gaps = [b - a for a, b in zip(fr, fr[1:])]
    check("the count-in is not swung", gaps and max(gaps) - min(gaps) <= 1, f"gaps {gaps}")

    print("[ACCENT: OPTION marks a step; unmarked steps play 3 levels down]")
    m = new()
    tap_console(m, 2); tap_console(m, 1)            # step entry
    m.consol = 4; m.frame(2)
    sus = m.get("sustain_ped")
    m.key = 0x2F; m.frame(3); m.key = None; m.frame(3)
    m.consol = 0; m.frame(2)
    tap_key(m, 0x2E); tap_key(m, 0x1F)
    m.consol = 4; m.frame(2); m.key = 0x18; m.frame(3); m.key = None; m.frame(3); m.consol = 0; m.frame(2)
    st = ([m.get("seq_notes", i) for i in range(4)], [m.get("seq_drum", i) for i in range(4)])
    check("step entry: OPTION+note -> mark, plain note -> none, drum steps keep their sound",
          st == ([0, 2, 0xFF, 0xFF], [0x80, 0, 1, 0x82]), str(st))
    check("OPTION is not the sustain pedal while record is armed", sus == 0, f"sustain_ped {sus}")
    tap_console(m, 2)                               # disarm
    m.consol = 4; m.frame(2)
    check("... and is again once disarmed", m.get("sustain_ped") == 1)
    m.consol = 0; m.frame(2)

    def levels(drum):
        """peak AUDC volume of the sequencer's voice on step 0 and step 1"""
        m = new(); m.set("tempo", 3); m.set("volume", 10); m.set("atk_rate", 0)
        m.set("seq_len", 2); m.set("seq_notes", 0, 0); m.set("seq_notes", 4, 1)
        for i, v in enumerate(drum):
            m.set("seq_drum", v, i)
        _start(m)
        peak, att, last = {}, {}, None
        for _ in range(40):
            m.frame()
            stp = (m.get("seq_pos") - 1) % 2        # the step that is sounding
            v = m.get("seq_voice")
            if v == 0xFF:
                continue
            att[stp] = m.get("vatt", v)
            for t, a, val in m.frame_writes():
                if a == 0xD201 + 2 * v:
                    peak[stp] = max(peak.get(stp, 0), val & 15)
        return peak, att, m
    pk, at, m = levels([0x80, 0])
    check("accented step at VOLUME (10), the other at 7", pk == {0: 10, 1: 7} and at == {0: 0, 1: 3},
          f"peak {pk} vatt {at}")
    pk, at, m = levels([0, 0])
    check("a pattern with no marks plays every step at VOLUME", pk == {0: 10, 1: 10}, f"peak {pk} vatt {at}")
    pk, at, m = levels([0x80, 0])
    tap_console(m, 1)                               # stop, then a live key on every voice
    lv = []
    for k in (0x2F, 0x2E, 0x2A, 0x28):
        m.key = k; m.frame(3)
        lv.append(m.get("vatt", m.get("held_voice")))
        m.key = None; m.frame(3)
    check("a live note is never attenuated", lv == [0, 0, 0, 0], str(lv))
    m = new(); m.set("seq_len", 4); m.set("seq_drum", 0x81, 0); m.set("drum_dec", 6)
    m.key = 0x36 | 0x40; m.frame(3); m.key = None; m.frame(3)
    check("CLEAR wipes the marks with the drum lane", [m.get("seq_drum", i) for i in range(16)] == [0] * 16)


def transpose():
    print("[TRANSPOSE: key X, a piano key re-roots the playing pattern]")
    m = new(); m.set("tempo", 8); m.set("seq_len", 2); m.set("seq_notes", 0, 0); m.set("seq_notes", 7, 1)
    base = m.get("octave_base", m.get("octave"))
    _start(m)
    tap_key(m, 0x16)
    check("X switches TRANSPOSE mode on", m.get("seq_xmode") == 1)
    m.key = 0x2A; m.frame(3)                        # E = +4
    hv = m.get("held_voice")
    m.key = None; m.frame(3)
    seen = set()
    for _ in range(40):
        m.frame(); v = m.get("seq_voice")
        if v != 0xFF:
            seen.add(m.get("voice_note", v))
    check("the key sets the root and does not sound", m.get("seq_xpose") == 4 and hv == 0xFF, f"xpose {m.get('seq_xpose')} held_voice {hv}")
    check("the pattern plays 4 semitones up", seen == {base + 4, base + 11}, f"{sorted(seen)} base {base}")
    tap_key(m, 0x16)
    m.key = 0x2F; m.frame(3); hv = m.get("held_voice"); m.key = None; m.frame(3)
    check("mode off: keys play again, the transposition stays",
          m.get("seq_xmode") == 0 and hv != 0xFF and m.get("seq_xpose") == 4, f"held_voice {hv} xpose {m.get('seq_xpose')}")
    tap_key(m, 0x16); tap_console(m, 1)             # mode on, clock stopped
    m.key = 0x2E; m.frame(3); hv = m.get("held_voice"); m.key = None; m.frame(3)
    check("stopped: a key plays live even in TRANSPOSE mode", hv != 0xFF and m.get("seq_xpose") == 4)
    m.key = 0x36 | 0x40; m.frame(3); m.key = None; m.frame(3)
    check("CLEAR resets the transposition", m.get("seq_xpose") == 0)
    m.set("seq_xpose", 5); tap_console(m, 2)
    check("arming record resets it (you record at the pitch you play)", m.get("seq_xpose") == 0)
    m = new(display=True); m.set("cur_param", 19); m.frame(60)
    tap_key(m, 0x16); m.frame(20)
    check("the badge is drawn on the sequencer page", m.get("prev_sx") == 0x80, f"prev_sx {m.get('prev_sx'):#x}")
    m = new(); m.set("tempo", 8); m.set("seq_len", 1); m.set("seq_notes", 16, 0); m.set("seq_xpose", 16)
    m.set("octave", 4); m.set("clock15", 2)
    _start(m); top = set()
    for _ in range(20):
        m.frame(); v = m.get("seq_voice")
        if v != 0xFF:
            top.add(m.get("voice_note", v))
    check("the top of the range is clamped to the note table", top == {64}, str(top))


def help_page():
    print("[help page: HELP / ? shows the keys, any key goes back]")
    m = new(display=True); m.frame(150)
    m.set("seq_len", 4); m.set("seq_notes", 0, 0); _start(m)
    m.key = 0x11; cyc = []
    for i in range(90):
        if i == 3:
            m.key = None
        m.frame(); cyc.append(m.cpu.cycles - m.t0)
    check("HELP opens it: page 3, all 13 lines drawn", (m.get("help_on"), m.get("page"), m.get("help_ln")) == (1, 3, 13),
          f"{(m.get('help_on'), m.get('page'), m.get('help_ln'))}")
    check("the hint line switches to the help hint", m.get("prev_hint") == 4, f"hint {m.get('prev_hint')}")
    # (the text itself needs the OS ROM font: checked in the emulator, features F15)
    check("drawing it stays inside a frame", max(cyc) < 22000, f"max {max(cyc)} cycles/frame")
    p0 = m.get("seq_pos"); moved = False
    for _ in range(40):
        m.frame(); moved = moved or m.get("seq_pos") != p0
    check("the pattern keeps playing behind it", moved and m.get("seq_play") == 1)
    tap_key(m, 0x21); m.frame(80)
    check("any key goes back: the panel is redrawn", (m.get("help_on"), m.get("page")) == (0, 0)
          and m.get("rd_clr") == 124 and m.get("prev_hint") != 4, f"{(m.get('help_on'), m.get('page'), m.get('rd_clr'))}")
    m.key = 0x26 | 0x40; m.frame(3); m.key = None; m.frame(3)
    check("? (Shift+/) opens it too; a plain / does not", m.get("help_on") == 1)
    tap_key(m, 0x21); tap_key(m, 0x26)
    check("... plain /", m.get("help_on") == 0)


def ntsc():
    print("[NTSC: 60 Hz machine, time still runs at 50 steps a second; 16-bit table retuned]")
    m = Machine(XEX, LST, ntsc=True); m.frame(5)
    f0 = 440.0 * 2 ** ((36 - 69) / 12)
    worst = 0
    for i in range(65):
        n = m.get("chrom16_lo", i) | (m.get("chrom16_hi", i) << 8)
        f = 1789772.5 / (2 * (n + 7))
        worst = max(worst, abs(1200 * __import__("math").log2(f / (f0 * 2 ** (i / 12)))))
    check("NTSC detected; every 16-bit note within 3 cents on the NTSC clock", m.get("ntsc") == 1 and worst < 3,
          f"worst {worst:.2f} cents")
    m.set("tempo", 9); m.set("seq_len", 16)                    # 120 BPM
    m.consol = 1; m.frame(1); m.consol = 0
    steps, last, quiet = 0, m.get("seq_pos"), 0
    for _ in range(900):                                       # 15 s at 60 frames a second
        m.frame(); p = m.get("seq_pos")
        steps += p != last; last = p
        quiet += not any(a <= 0xD208 for t, a, v in m.frame_writes())
    check("120 BPM is 120 steps in 15 s (900 NTSC frames)", abs(steps - 120) <= 1, f"{steps} steps")
    check("one frame in six takes no time step", quiet == 150, f"{quiet} of 900 frames without a POKEY write")
    m = new()
    pal = [m.get("chrom16_lo", i) | (m.get("chrom16_hi", i) << 8) for i in (0, 64)]
    quiet = 0
    for _ in range(120):
        m.frame(); quiet += not any(a <= 0xD208 for t, a, v in m.frame_writes())
    check("PAL: not detected, table untouched, no frame skipped", m.get("ntsc") == 0 and pal == [0x34EE, 0x0149] and quiet == 0,
          f"ntsc {m.get('ntsc')} {[hex(x) for x in pal]} quiet {quiet}")


def disk_pattern():
    print("[disk: the pattern part of a SYN3 file (the disk I/O itself needs the OS: emulator)]")
    m = new()
    notes = [0, 4, 0xFE, 7, 0xFF, 12, 16, 0xFD] * 2
    drums = [1, 0x80, 0, 0x82, 3, 0, 0, 0] * 2
    for i in range(16):
        m.set("seq_notes", notes[i], i); m.set("seq_drum", drums[i], i)
    m.set("seq_len", 11); m.set("swing", 7)
    m.call("dsv_pattern")
    buf = m.L["disk_buf"] + 4 + 4 * m.L["NSAVE"]
    blob = bytes(m.cpu.mem[buf:buf + 34])
    check("save: length, SWING, 16 notes, 16 drum-lane bytes", blob == bytes([11, 7] + notes + drums), blob.hex())
    for i in range(16):
        m.set("seq_notes", 1, i); m.set("seq_drum", 0, i)
    m.set("seq_len", 3); m.set("swing", 0); m.set("seq_xpose", 5)
    m.call("dld_pattern")
    got = ([m.get("seq_notes", i) for i in range(16)], [m.get("seq_drum", i) for i in range(16)],
           m.get("seq_len"), m.get("swing"), m.get("seq_xpose"), m.get("seq_dirty"))
    check("load: the same pattern back, transposition reset, grid marked for redraw", got == (notes, drums, 11, 7, 0, 3), str(got[2:]))
    rnd = random.Random(7); bad = 0
    for _ in range(300):
        for i in range(34):
            m.cpu.mem[buf + i] = rnd.randrange(256)
        m.call("dld_pattern")
        n = [m.get("seq_notes", i) for i in range(16)]; dr = [m.get("seq_drum", i) for i in range(16)]
        bad += not (m.get("seq_len") <= 16 and m.get("swing") <= 15 and all(v <= 16 or v >= 0xFD for v in n)
                    and all(v & 0x7F <= 3 for v in dr))
    check("300 random pattern blocks: every loaded value is in range", bad == 0, f"{bad} bad")


def fuzz(seed, nfr, display=False):
    rnd = random.Random(seed)
    m = Machine(XEX, LST, display=display)
    cpu, mem, L = m.cpu, m.cpu.mem, m.L
    NP = L["NPARAM"]
    paddr = [mem[L["param_lo"] + i] | (mem[L["param_hi"] + i] << 8) for i in range(NP)]
    PMAX = [mem[L["param_max"] + i] for i in range(NP)]
    # RAM the program may write: zp pointers, stack, page 6, framebuffer, linetab +
    # preset bank, PM area, hardware, and the OS shadows it sets
    ok = bytearray(65536)
    for a, b in ((0xCB, 0xD0), (0x100, 0x1FF), (0x600, 0x6FF), (0x4000, 0x5FFF), (0x6000, 0x61D3), (0x6800, 0x68FF),
                 (0x6B00, 0x6FFF), (0xD000, 0xD40F), (0x4D, 0x4D), (0x10, 0x10), (0x200, 0x201),
                 (0x22F, 0x231), (0x26F, 0x26F), (0x2C0, 0x2C8), (0x2DB, 0x2DB), (0x2F0, 0x2F0),
                 (0x340, 0x3BF)):                     # IOCBs (disk menu / presets via CIO)
        for i in range(a, b + 1):
            ok[i] = 1
    for lab in ("song_wr", "song_rd", "sgd_end"):      # song player: self-modified operands
        ok[L[lab] + 1] = ok[L[lab] + 2] = 1
    for i in range(L["song_fname"], 0x9C00):            # song menu + the disk song buffer
        ok[i] = 1
    ok[L["param_max"] + 23] = ok[L["param_maxp1"] + 23] = 1     # SONG's range = the menu size
    stray = []
    raw_w = cpu.w

    def guarded(a, v):
        if not ok[a]:
            stray.append((m.nframe, hex(cpu.pc), hex(a), v))
        raw_w(a, v)
    cpu.w = guarded
    errs, first = collections.Counter(), {}

    def err(k, d=""):
        errs[k] += 1
        first.setdefault(k, (m.nframe, d))
    pk = [0] * 16
    held_for = heard = 0
    last_key = None
    kt = ct = st = 0
    maxcyc = 0
    for f in range(nfr):
        if kt <= 0:
            r = rnd.random()
            if r < 0.35:
                m.key = None
            elif r < 0.70:
                m.key = rnd.choice(PIANO)
            elif r < 0.80:
                m.key = rnd.choice(PLAIN)
            elif r < 0.88:
                m.key = rnd.choice(SHIFT) | 0x40
            elif r < 0.95:
                m.key = rnd.choice(ARROWS) | rnd.choice([0, 0x80])
            else:
                m.key = rnd.choice(OTHER)
            kt = rnd.choice([1, 2, 3, 6, 12, 30, 60])
        kt -= 1
        if ct <= 0:
            m.consol = rnd.choice([0] * 12 + [1, 2, 4, 4, 3, 5])
            ct = rnd.choice([1, 3, 8, 40])
        ct -= 1
        if st <= 0:
            m.stick = rnd.choice([0x0F] * 6 + [0x0E, 0x0D, 0x0B, 0x07, 0x0A, 0x06, 0x09, 0x05])
            m.trig = rnd.choice([1, 1, 1, 0])
            if rnd.random() < 0.15 and (f % 1500) < 1100:
                m.pot = rnd.randrange(0, 229)       # someone turns the paddle (not in the
                                                    # quiet phase: it could turn RHYTHM up)
            st = rnd.choice([1, 2, 5, 20, 45])
        st -= 1
        quiesce = (f % 1500) >= 1100
        if quiesce:
            m.key = None; m.consol = 0; m.stick = 0x0F; m.trig = 1
            if (f % 1500) == 1100:
                m.set("seq_play", 0); m.set("seq_rec", 0); m.set("drum_beat", 0)
        sp0 = cpu.sp
        ncio = len(m.cio_log)
        m.frame()
        io = len(m.cio_log) != ncio          # a disk frame: POKEY silenced + IRQEN restored around the I/O
        maxcyc = max(maxcyc, cpu.cycles - m.t0)
        fw = m.frame_writes()
        m.writes.clear()
        seen = collections.defaultdict(set)
        for t, a, v in fw:
            pk[a - 0xD200] = v
            seen[a].add(v)
            if a > 0xD208 and not (a == 0xD20A or (a == 0xD20F and v == 3) or (io and a == 0xD20E and v == 0)):
                err("stray POKEY write", f"{a:04X}={v:02X}")
        if cpu.sp != sp0:
            err("stack drift", f"{sp0:02X}->{cpu.sp:02X}")
        for a, vs in seen.items():
            if a <= 0xD208 and len(vs) > 1 and not io:
                err("two values in one frame", f"{a:04X} {sorted(vs)}")
        for i in range(NP):
            if mem[paddr[i]] > PMAX[i]:
                err("param out of range", f"p{i}={mem[paddr[i]]}")
        clk = m.get("clock15")
        if clk < 2 and m.get("octave") > 2:
            err("octave above +0 in an 8-bit mode")
        for nm in ("held_voice", "seq_voice"):
            v = m.get(nm)
            if v != 0xFF and v > (1 if clk == 2 else 0 if clk == 3 else 3):
                err(nm + " out of range", str(v))
        if m.get("seq_pos") > 15 or m.get("seq_wpos") > 15 or m.get("seq_len") > 16:
            err("sequencer index out of range")
        for i in range(4):
            if m.get("voice_level", i) > 15 or m.get("voice_phase", i) > 4:
                err("voice state out of range")
            if m.get("voice_phase", i) and m.get("voice_count", i) == 0:
                err("voice_count 0 (a 255-frame stall)")
        for nm in ("arp_timer", "porta_timer", "dbeat_cnt", "rep_timer"):
            if m.get(nm) == 0:
                err(nm + " = 0 (wraps to 255)")
        want = [0x00, 0x01, 0x78, 0x50][clk]
        hpf, drum = m.get("hpf_cut"), m.get("drum_dec")
        bch = m.get("bass_ch")
        ch4clk = not drum and bch != 3        # ch4 clocks ch2's filter (not the drum / bass)
        if clk < 2 and hpf:
            want |= 4 | (2 if ch4clk else 0)
            if pk[5] & 15 or (ch4clk and pk[7] & 15):
                err("HPF clock channel audible")
            cut = (16 - hpf) * 4
            if m.get("lfo_dest") == 2 and m.get("lfo_depth"):
                lv = m.get("lfo_val")
                cut = max(1, cut + (lv - 256 if lv > 127 else lv))
            if pk[4] != cut or (ch4clk and pk[6] != cut):
                err("HPF clock frequency", f"{pk[4]}/{pk[6]} want {cut}")
        if pk[8] != want:
            err("AUDCTL", f"{pk[8]:02X}!={want:02X}")
        if clk == 3 and ((pk[1] & 15) or (pk[5] & 15)):
            err("MIXED: the pair's low channel or the idle channel 3 audible")
        if clk == 2 and ((pk[1] & 15) or (pk[5] & 15)):
            err("16-bit low channel audible")
        # a held pitched key must sound on a channel it owns
        ni, hv = m.get("note_idx"), m.get("held_voice")
        xmode = m.get("seq_xmode")     # TRANSPOSE mode: a key may re-root the pattern, silently
        if ni < 17 and not m.get("arp_rate") and m.get("volume") and m.get("sus_level") and not quiesce and not xmode:
            held_for = held_for + 1 if ni == last_key else 1
            if held_for == 1:
                heard = 0
            ch = (2 * hv + 1) if clk == 2 else hv
            owned = (clk < 2 and ((hpf and ch == 2) or ((hpf or drum) and ch == 3))) or hv == bch
            trem = m.get("lfo_dest") == 1 and m.get("lfo_depth")     # tremolo can dip to 0
            if hv != 0xFF and m.get("voice_level", hv) and ((pk[2 * ch + 1] & 15) or trem) and not owned:
                heard += 1
            if held_for >= 40 and not heard:
                err("held key silent", f"note {ni} voice {hv} clk{clk} hpf{hpf} drum{drum}")
                held_for = 0
        else:
            held_for = heard = 0
        last_key = ni
        if (f % 1500) == 1499:          # 400 quiet frames: everything must be silent
            for ch in range(4):
                if pk[2 * ch + 1] & 15:
                    err("sound left after everything was released", f"ch{ch + 1} AUDC={pk[2 * ch + 1]:02X}")
    if stray:
        err("write outside the program's RAM", str(stray[:3]))
    return errs, first, maxcyc


SONGS = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "docs", "songs")


def _sng(name):
    return open(os.path.join(SONGS, name), "rb").read()


def _song_decode(data):
    """(lead, bass, first tempo) from a .SNG file: [(tick, note or None)]."""
    s = data[4 + 44:]
    t, lead, bass, tempo, i = 0, [], [], None, 0
    while i < len(s):
        b = s[i]; i += 1
        if b <= 0x40:
            lead.append((t, b))
        elif 0x80 <= b <= 0xC0:
            bass.append((t, b - 0x80))
        elif b == 0xC1:
            lead.append((t, None))
        elif b == 0xC2:
            bass.append((t, None))
        elif b == 0xC3:
            tempo = s[i] if tempo is None else tempo; i += 1
        elif 0xE0 <= b <= 0xFD:
            t += b - 0xDF
        elif b == 0xFE:
            t += s[i]; i += 1
        elif b == 0xFF:
            break
    return lead, bass, tempo


def _inject(m, data):
    """Put a song in song_buf as if song_load had read it (menu entry 1)."""
    buf = m.L["song_buf"]
    for i, b in enumerate(data):
        m.cpu.mem[buf + i] = b
    m.cpu.mem[buf + len(data)] = 0xFF
    m.set("song_cnt", 1); m.set("song_sel", 1); m.set("song_prevsel", 1)
    m.set("song_ld", 1); m.set("song_new", 1)
    m.frame(3)


def _song_run(m, frames, start=True):
    """Press START (unless start=False) and play `frames` frames; return lead
    onsets [(frame, note)] and bass onsets."""
    lead, bass = [], []
    pv = pn = pb = None
    for i in range(frames):
        if start:
            m.consol = 1 if i < 2 else 0
        m.frame()
        v = m.get("seq_voice")
        if v != 0xFF:
            n = m.get("voice_note", v)
            if v != pv or n != pn:
                lead.append((m.nframe, n))
            pn = n
        pv = v
        bl, bn = m.get("bass_lvl"), m.get("bass_note")
        if m.get("bass_gate") and bl == m.get("bass_vol") and (pb is None or pb != (bn, bl)):
            bass.append((m.nframe, bn))
        pb = (bn, bl)
    return lead, bass


def _names(m, n):
    return [bytes(m.get("song_names", 6 * i + j) + 0x20 for j in range(6)).decode() for i in range(n)]


def song_player():
    print("[song player: SONG / BASS, lead on the voice engine, bass on its own channel]")
    toc, king = _sng("TOCCATA.SNG"), _sng("TURCA.SNG")      # (king: a long song with a busy bass)
    m = new()
    _inject(m, toc)
    lead, bass, tempo = _song_decode(toc)
    check("a loaded song applies its patch (CLOCK 16-BIT, TEMPO, organ envelope)",
          m.get("clock15") == 2 and m.get("tempo") == tempo and m.get("sus_level") == 13,
          f"clk {m.get('clock15')} tempo {m.get('tempo')} sus {m.get('sus_level')}")
    check("no groove in this song: the empty pattern stays empty", m.get("seq_len") == 0)
    check("16-BIT: the bass takes the second pair, the lead the first",
          m.get("bass_ch") == 1 and m.get("alim") == 1, f"bass_ch {m.get('bass_ch')} alim {m.get('alim')}")
    got, gotb = _song_run(m, 1100)
    want = [n for t, n in lead if n is not None]
    gn = [n for f, n in got]
    k = min(len(gn), 40)
    check("lead notes play in score order", k >= 30 and gn[:k] == want[:k], f"{gn[:12]} want {want[:12]}")
    ticks = [t for t, n in lead if n is not None]
    fpt = 750 / m.get("bpm_tab", tempo) / 4              # frames per tick
    f0 = got[0][0]
    off = [abs((f - f0) - (ticks[i] - ticks[0]) * fpt) for i, (f, n) in enumerate(got[:k])]
    check("lead onsets land on the score's ticks (within a frame)", max(off) <= 1.01, f"worst {max(off):.2f} frames")
    wb = []
    for t, n in bass:
        if n is not None and (not wb or wb[-1] != n):
            wb.append(n)
    gb = []
    for f, n in gotb:
        if not gb or gb[-1] != n:
            gb.append(n)
    kb = min(len(gb), 20)
    check("bass notes play in score order", kb >= 10 and gb[:kb] == wb[:kb], f"{gb[:10]} want {wb[:10]}")
    pk = {}
    for f in range(m.nframe - 30, m.nframe + 1):
        for _, a, v in m.frame_writes(f):
            pk[a] = v
    bn = m.get("bass_note")
    check("bass pair: AUDF3/AUDF4 = the 16-bit divider, SQUARE at the bass level on ch4",
          (pk.get(0xD204), pk.get(0xD206)) == (m.get("chrom16_lo", bn), m.get("chrom16_hi", bn))
          and pk.get(0xD207) == (0xA0 | m.get("bass_lvl")) and not (pk.get(0xD205, 0) & 15),
          f"AUDF3/4 {pk.get(0xD204)}/{pk.get(0xD206)} want {m.get('chrom16_lo', bn)}/{m.get('chrom16_hi', bn)}")
    _start(m); m.frame(150)                          # (the organ release is ~90 frames)
    check("START stops it: lead released, bass gate off, all quiet",
          m.get("seq_voice") == 0xFF and not m.get("bass_gate")
          and not any(m.get("voice_level", i) for i in range(4)) and not m.get("bass_lvl"))

    # every clock / DRUM / HP FILTER combination: one writer per register a frame
    bad = {}
    for clk in (0, 1, 2, 3):
        for drum in (0, 6):
            for hpf in (0, 6):
                for bv in (0, 10):
                    m = new(); _inject(m, king)
                    m.set("clock15", clk); m.set("drum_dec", drum); m.set("hpf_cut", hpf); m.set("bass_vol", bv)
                    m.frame(3); _start(m); f0 = m.nframe; m.frame(250)
                    c = conflicts(m, f0, m.nframe)
                    want_ch = 0xFF if (not bv or clk == 3 or (clk < 2 and hpf and drum)) else \
                        (1 if clk == 2 else 3 if hpf else 2 if drum else 3)
                    if c or m.get("bass_ch") != want_ch:
                        bad[f"clk{clk} drum{drum} hpf{hpf} bass{bv}"] = c or f"bass_ch {m.get('bass_ch')} want {want_ch}"
    check("32 mode combinations: bass channel as designed, no register written twice a frame", not bad,
          str(list(bad.items())[:2]))

    m = new(); _inject(m, king)
    check("TURCA in 16-BIT: its groove comes into the empty pattern, DRUM set (inert until MIXED)",
          m.get("seq_len") == 16 and m.get("drum_dec") == 5 and m.get("clock15") == 2)
    m.set("octave", 1)
    got, _ = _song_run(m, 200)
    lead, _, _ = _song_decode(king)
    w = [n for t, n in lead if n is not None][:6]
    fold = [(n - 12) if n >= 12 else n for n in w]
    check("OCTAVE -1 moves the lead down an octave (folded at the bottom)",
          [n for f, n in got[:6]] == fold, f"{[n for f, n in got[:6]]} want {fold}")

    hdr = list(b"SNG1") + list(b"QUIET ") + [0, 10, 2, 0, 8, 0, 0, 2, 8, 3, 0, 0, 0, 0, 0, 0, 0, 0, 8, 0, 0] + [0] * 17
    m = new()
    m.set("seq_len", 4)
    for i in range(4):
        m.set("seq_notes", i * 2, i)
    _inject(m, bytes(hdr + [0xFE, 250, 0xFE, 250, 0xFF])); _start(m)
    sv = set()
    for _ in range(120):
        m.frame(); sv.add(m.get("seq_voice"))
    check("with a song loaded the pattern's note lane is silent", sv == {0xFF}, str(sv))
    m = new(); _inject(m, bytes(hdr + [0x10, 0x90] * 200 + [0xFF])); _start(m)
    mx = 0
    for _ in range(100):
        c0 = m.cpu.cycles; m.frame(); mx = max(mx, m.cpu.cycles - c0)
    check("a song without waits can't hang a frame (32 events a tick at most)", mx < 20000, f"max {mx} cycles")
    m = new(); _inject(m, toc)
    tap_console(m, 2)
    early = []
    while m.get("seq_cnt") or m.get("seq_first"):
        m.frame()
        if m.get("seq_voice") != 0xFF and (m.get("seq_cnt") or m.get("seq_first")):
            early.append(m.nframe)
        if m.nframe > 2000:
            break
    m.frame(2)
    check("the song waits for the count-in and starts with step 0",
          not early and m.get("seq_voice") != 0xFF, f"early {early[:3]} seq_voice {m.get('seq_voice')}")

    print("[MIXED clock: one 16-bit melody voice (ch1+2) + the drum on ch4; no bass]")
    m = new(); m.set("clock15", 3); m.set("drum_dec", 6); m.set("detune", 8); m.set("porta_rate", 5)
    m.frame(3)
    check("MIXED: one voice, no unison, the bass gets no channel",
          (m.get("vlimit"), m.get("alim"), m.get("unison")) == (1, 1, 0), f"{(m.get('vlimit'), m.get('alim'), m.get('unison'))}")
    m.set("octave", 4); m.frame(3)
    check("MIXED: OCTAVE +2 allowed (the lead is 16-bit)", m.get("octave") == 4)
    m.set("octave", 2)
    m.key = 0x2B; m.frame(10)                                     # Y = A (semitone 9)
    pk = {}
    for f in range(m.nframe - 3, m.nframe + 1):
        for _, a_, val in m.frame_writes(f):
            pk[a_] = val
    n = m.get("voice_note", 0)
    check("MIXED: a key plays on the 16-bit pair with chrom16's divider (in tune), AUDCTL $50",
          pk.get(0xD208) == 0x50 and (pk.get(0xD200), pk.get(0xD202)) == (m.get("chrom16_lo", n), m.get("chrom16_hi", n))
          and pk.get(0xD203, 0) & 15 and not pk.get(0xD201, 0) & 15,
          f"AUDCTL {pk.get(0xD208)} AUDF1/2 {pk.get(0xD200)}/{pk.get(0xD202)} AUDC2 {pk.get(0xD203)}")
    m.key = 0x1F; m.frame(4); m.key = None; m.frame(2)            # '1' = snare
    pk = {}
    for f in range(m.nframe - 2, m.nframe + 1):
        for _, a_, val in m.frame_writes(f):
            pk[a_] = val
    check("MIXED: the drum key sounds on channel 4; channel 3 stays silent",
          pk.get(0xD207, 0) & 15 and not pk.get(0xD205, 0) & 15, f"AUDC3 {pk.get(0xD205)} AUDC4 {pk.get(0xD207)}")
    m = new(); m.set("clock15", 3); m.frame(3)
    king = _sng("KING.SNG")
    _inject(m, king); m.set("clock15", 3); m.frame(3)
    _start(m)
    hits, lead, bassw = 0, set(), 0
    for _ in range(300):
        m.frame()
        if m.get("drum_level"): hits += 1
        v = m.get("seq_voice")
        if v != 0xFF: lead.add(m.get("voice_note", v))
        bassw += any(a_ in (0xD204, 0xD205) and val & 15 for _, a_, val in m.frame_writes() if a_ == 0xD205)
    check("a song switched to MIXED: its groove drums ring, the melody plays, no bass",
          hits > 30 and len(lead) >= 4 and m.get("bass_ch") == 0xFF and not bassw and m.get("seq_len") == 16,
          f"drum frames {hits} lead notes {len(lead)} bass_ch {m.get('bass_ch')} ch3 writes {bassw}")

    print("[song low notes: A0..B1 in 16-BIT (chrom16x), safe everywhere else]")
    def hdr(clk):
        return list(b"SNG1") + list(b"LOW   ") + [0, 12, 2, clk, 8, 0, 0, 2, 15, 3, 0, 0, 0, 0, 0, 0, 0, 0, 8, 0, 0] + [0] * 17
    xlo = [m.get("chrom16x_lo", i) for i in range(15)]; xhi = [m.get("chrom16x_hi", i) for i in range(15)]
    m = new(); _inject(m, bytes(hdr(2) + [0x41, 0xC4, 0xFE, 250, 0xFF]))      # lead A0, bass A0
    _start(m); m.frame(10)
    v = m.get("seq_voice"); pk = {}
    for f in range(m.nframe - 3, m.nframe + 1):
        for _, a_, val in m.frame_writes(f):
            pk[a_] = val
    check("16-BIT: lead A0 = note 65, its pair gets the A0 divider (27.5 Hz)",
          v != 0xFF and m.get("voice_note", v) == 65 and (pk.get(0xD200), pk.get(0xD202)) == (xlo[0], xhi[0]),
          f"note {m.get('voice_note', v) if v != 0xFF else None} AUDF1/2 {pk.get(0xD200)}/{pk.get(0xD202)} want {xlo[0]}/{xhi[0]}")
    check("16-BIT: bass A0 on the second pair (AUDF3/4 = the A0 divider)",
          m.get("bass_note") == 65 and (pk.get(0xD204), pk.get(0xD206)) == (xlo[0], xhi[0]),
          f"bass_note {m.get('bass_note')} AUDF3/4 {pk.get(0xD204)}/{pk.get(0xD206)}")
    got = {}
    for octv, byte, want in ((1, 0x00, 65 + 3), (3, 0x4F, 11), (0, 0x41, 65), (4, 0x40, 64)):
        m = new(); _inject(m, bytes(hdr(2) + [byte, 0xFE, 250, 0xFF])); m.set("octave", octv)
        _start(m); m.frame(5); v = m.get("seq_voice")
        got[(octv, byte)] = (m.get("voice_note", v) if v != 0xFF else None, want)
    check("OCTAVE across the C2 boundary: C2 at -1 -> C1 (65+3), B1 at +1 -> B2 (11), "
          "A0 at -2 and E7 at +2 stay at the ends of the range (folded by octaves)",
          all(g == w for g, w in got.values()), f"{got}")
    m = new(); _inject(m, bytes(hdr(1) + [0x41, 0xC4, 0xFE, 250, 0xFF]))      # 15 KHZ
    _start(m); m.frame(10)
    pk = {}
    for f in range(m.nframe - 3, m.nframe + 1):
        for _, a_, val in m.frame_writes(f):
            pk[a_] = val
    c15 = [m.get("chrom15", i) for i in range(65)]
    check("8-bit (15 KHZ): a low note plays two octaves up (A2) -- no read past the table",
          pk.get(0xD200) == c15[9], f"AUDF1 {pk.get(0xD200)} want chrom15[9]={c15[9]}")
    m = new(); m.set("song_low", 0)
    m.call("trigger_note", a=70)
    check("live notes are still clamped to E7 (64): only a song may use 65..79",
          max(m.get("voice_note", i) for i in range(4)) <= 64, f"{[m.get('voice_note', i) for i in range(4)]}")

    print("[song dynamics, BASS byte, song save (Shift+S on SONG)]")
    base = list(b"SNG1") + list(b"DYN   ") + [0, 12, 2, 2, 8, 0, 0, 2, 15, 3, 0, 0, 0, 0, 0, 0, 0, 0, 8, 0, 0]
    m = new(); _inject(m, bytes(base + [0] + [0] * 16 + [0x56, 24, 0xFE, 60, 0x50, 26, 0xFE, 250, 0xFF]))
    _start(m)
    lv = []                                  # the volume POKEY gets (AUDC2: the pair's output)
    for _ in range(120):
        m.frame(); v = m.get("seq_voice")
        vol = [val & 15 for _, a_, val in m.frame_writes() if a_ == 0xD203]
        if v != 0xFF and vol: lv.append((m.get("voice_note", v), vol[-1]))
    first = max(l for n, l in lv if n == 24); second = max(l for n, l in lv if n == 26)
    check("dynamics: $56 plays the melody 6 levels below VOLUME, $50 at VOLUME (AUDC2)",
          (first, second) == (12 - 6, 12), f"{(first, second)}")
    m = new(); m.set("bass_vol", 10); _inject(m, bytes(base + [7] + [0] * 16 + [24, 0xFE, 60, 0xFF]))
    a7 = m.get("bass_vol")
    m = new(); m.set("bass_vol", 10); _inject(m, bytes(base + [0] + [0] * 16 + [24, 0xFE, 60, 0xFF]))
    check("the header's BASS byte sets BASS (7); 0 leaves it alone (10)", (a7, m.get("bass_vol")) == (7, 10),
          f"{(a7, m.get('bass_vol'))}")
    # song save: load TURCA from a fake disk, change the sound, Shift+S
    turca = _sng("TURCA.SNG")
    m = new(); m.disk = {"TURCA.SNG": turca}
    m.set("cur_param", 23); m.frame(5)
    m.set("song_sel", 1); m.frame(70)
    m.set("wave_idx", 2); m.set("lfo_depth", 7); m.set("bass_vol", 13); m.set("seq_drum", 0x82, 0)
    m.key = 0x3E | 0x40; m.frame(3); m.key = None; m.frame(3)          # Shift+S
    saved = m.disk.get("TURCA.SNG", b"")
    flash = _names(m, 2)[1]
    want = bytearray(turca)
    for i, x in enumerate([p for p in range(22) if p != 15]):
        want[4 + 6 + i] = m.get("param_lo", 0) and m.cpu.mem[m.cpu.mem[m.L["param_lo"] + x] | (m.cpu.mem[m.L["param_hi"] + x] << 8)]
    want[4 + 27] = 13
    want[4 + 28:4 + 44] = bytes(m.get("seq_drum", i) for i in range(16))
    check("Shift+S on SONG writes the song back: same stream, header = the current patch, BASS 13, the drum lane",
          saved == bytes(want) and saved[4 + 6] == 2 and saved[4 + 6 + 5] == 7,
          f"{len(saved)} bytes, diff at {[i for i in range(min(len(saved), len(want))) if saved[i] != want[i]][:6]}")
    m.frame(80)
    check("the SONG cell flashes SAVED, then shows the name again", flash == "SAVED " and _names(m, 2)[1] == "TURCA ",
          f"{flash!r} then {_names(m, 2)[1]!r}")
    m.disk = None
    m.key = 0x3E | 0x40; m.frame(3); m.key = None; m.frame(3)
    check("no drive: ERROR", _names(m, 2)[1] == "ERROR ", f"{_names(m, 2)[1]!r}")
    m.set("song_ld", 0); n0 = len(m.cio_log)
    m.key = 0x3E | 0x40; m.frame(3); m.key = None; m.frame(3)
    check("Shift+S with no song loaded does nothing", len(m.cio_log) == n0)

    print("[song menu: the directory of D:*.SNG, the knob, loading (a fake D: device)]")
    m = new()
    m.disk = {"TURCA.SNG": king, "TOCCATA.SNG": toc, "SYNTH.PRE": b"x" * 122, "BROKEN.SNG": b"NOPE" + b"\0" * 60}
    m.set("cur_param", m.L["SONG_IDX"] if "SONG_IDX" in m.L else 23); m.frame(5)
    check("selecting SONG reads the directory: only the .SNG files, OFF first",
          m.get("song_cnt") == 3 and _names(m, 4) == ["OFF   ", "BROKEN", "TOCCAT", "TURCA "],
          f"{m.get('song_cnt')} {_names(m, 4)}")
    check("the knob's range follows the menu (0..3)", m.get("param_max", 23) == 3 and m.get("param_maxp1", 23) == 4)
    m.set("song_sel", 3); n0 = len(m.cio_log); m.frame(30)
    check("turning the knob does not load at once", len(m.cio_log) == n0 and m.get("song_ld") == 0)
    m.frame(30)
    check("... it loads once the knob has rested: TURCA.SNG, its patch applied",
          m.get("song_ld") == 3 and m.get("song_base_hi") and m.get("clock15") == 2, f"ld {m.get('song_ld')}")
    m.set("song_sel", 2); m.frame(3)
    m.key = 0x0C; m.frame(3); m.key = None; m.frame(5)            # Return: load now
    check("Return loads the song shown at once (TOCCAT)", m.get("song_ld") == 2 and m.get("tempo") == _song_decode(toc)[2])
    m.set("song_sel", 1); m.frame(60)
    check("a file that is not a song: ERROR in the menu, no song",
          _names(m, 2)[1] == "ERROR " and m.get("song_base_hi") == 0 and m.get("song_ld") == 0, f"{_names(m, 2)}")
    m.set("song_sel", 0); m.frame(3)
    check("OFF: no song (the note lane plays again)", m.get("song_base_hi") == 0)
    m.disk = {"TURCA.SNG": king}
    m.key = 0x0C; m.frame(3); m.key = None; m.frame(5)            # Return at OFF: read again
    check("Return at OFF reads the directory again (a new disk)", m.get("song_cnt") == 1 and _names(m, 2) == ["OFF   ", "TURCA "])
    m.disk = {}
    m.key = 0x0C; m.frame(3); m.key = None; m.frame(5)
    check("a disk without songs: NONE", m.get("song_cnt") == 0 and _names(m, 1) == ["NONE  "])
    m = new(); m.set("cur_param", 23); m.frame(5)
    check("no D: at all: NODISK, nothing to pick", m.get("song_cnt") == 0 and _names(m, 1) == ["NODISK"]
          and m.get("param_max", 23) == 0)


def main(argv):
    seeds = int(argv[argv.index("--seeds") + 1]) if "--seeds" in argv else 3
    frames = int(argv[argv.index("--frames") + 1]) if "--frames" in argv else 6000
    if not (os.path.exists(XEX) and os.path.exists(LST)):
        raise SystemExit("offline check: build synth.xex / synth.lst first (./build.sh)")
    boot_and_step_entry()
    channel_ownership()
    write_survey()
    features()
    swing_accent()
    transpose()
    help_page()
    ntsc()
    disk_pattern()
    song_player()
    print(f"[chaos fuzz: {seeds} seeds x {frames} frames, engine only; 1 seed with the display code]")
    for sd in range(1, seeds + 1):
        errs, first, mc = fuzz(sd, frames)
        check(f"seed {sd}", not errs, f"max {mc} cycles/frame" if not errs else f"{dict(errs)} first {first}")
    errs, first, mc = fuzz(101, min(frames, 2000), display=True)
    check("seed 101 (display code running: no write outside owned RAM)", not errs,
          f"max {mc} cycles/frame" if not errs else f"{dict(errs)} first {first}")
    print(f"\n==== offline: {sum(results)}/{len(results)} checks passed ====")
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
