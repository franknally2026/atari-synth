"""Scenarios for the features added after the third review (docs/ROADMAP.md):
BPM tempo clock, nearest-step recording, count-in + metronome, drum lane and
three drum sounds, LFO shapes/destinations, pitch envelope, octave keys, the
NOTE field, the envelope picture, the focus bar, and SYN1 disk files.

(The paddle knob cannot be driven through the emulator bridge; it is covered by
tools/offline/check.py.)
"""
import os
import shutil
import tempfile

from ..harness import Synth, A, P
from .review2 import _quiet

PRESET_IDX = 15


def _text(s, col, scan, n):
    """Read n character cells off the screen (ROM font, normal video)."""
    out = ""
    for i in range(n):
        cell = s.cell(col + i, scan)
        ch = "?"
        for code in range(0x40):
            if cell == s.glyph(code):
                ch = chr(0x20 + code)
                break
        out += ch
    return out


def _clean(s):
    _quiet(s)
    for k in ("lfo_dest", "lfo_shape", "pitch_env"):
        s.set(k, 0)
    for i in range(16):
        s.set("seq_notes", 0xFF, i); s.set("seq_drum", 0, i)
    s.set("seq_len", 0); s.set("seq_wpos", 0); s.set("seq_pos", 0)
    s.poke(A.seq_cnt, 0); s.poke(A.rec_latch, 0xFF); s.poke(A.drum_latch, 0xFF)
    s.poke(A.seq_voice, 0xFF); s.poke(A.prev_sx, 0xFF)
    s.set("tempo", 8); s.poke(A.cur_param, 0)
    s.frame(4)


def f1_tempo_is_bpm(s, rep):
    rep.section("F1: TEMPO is a BPM clock (a step = a sixteenth note)")
    _clean(s)
    bpm = s.peek(A.bpm_tab, 16)
    rep.check("16 tempos from 30 to 200 BPM, rising", bpm == sorted(bpm) and (bpm[0], bpm[8], bpm[15]) == (30, 110, 200),
              f"{bpm}")
    bad = []
    for t in (0, 8, 15):
        s.set("tempo", t); s.set("seq_len", 16); s.set("seq_pos", 0)
        s.fire_step(); s.set("seq_play", 1)
        steps, last = 0, 0
        for _ in range(375):                        # 7.5 s -> BPM / 2 steps
            s.frame(1)
            p = s.get("seq_pos")
            steps += p != last
            last = p
        s.set("seq_play", 0); s.frame(2)
        if abs(steps * 2 - bpm[t]) > 2:
            bad.append((t, bpm[t], steps))
    rep.check("steps counted over 7.5 s match the BPM", not bad, f"(tempo, bpm, steps) {bad}")
    s.set("tempo", 9); s.poke(A.cur_param, P("tempo")); s.settle_display()
    col, scan = s.peek(A.p_numcol + P("tempo")), s.peek(A.p_scan + P("tempo"))
    rep.check("the TEMPO cell shows the BPM", _text(s, col, scan, 3) == "120", repr(_text(s, col, scan, 3)))
    s.set("tempo", 2); s.settle_display()
    rep.check("... with a blank leading digit under 100", _text(s, col, scan, 3) == " 50", repr(_text(s, col, scan, 3)))
    _clean(s)


def f2_count_in_and_metronome(s, rep):
    rep.section("F2: SELECT from stopped counts in one bar, with clicks; metronome while armed")
    _clean(s)
    s.set("tempo", 12)
    c0 = s.peek(A.click_n)
    s.consol(select=True); s.frame(3); s.consol(); s.frame(2)
    pos = set()
    with s.frozen("read_keyboard"):
        s.set("note_idx", 4); s.frame(6); s.set("note_idx", 0xFF)     # played too early
        for _ in range(200):
            s.frame(1); pos.add(s.get("seq_pos"))
            if s.peek(A.seq_cnt) == 0:
                break
    clicks = (s.peek(A.click_n) - c0) & 0xFF
    rep.check("armed + running, 4 count-in clicks, head parked on step 0",
              (s.get("seq_rec"), s.get("seq_play")) == (1, 1) and clicks == 4 and pos == {0},
              f"clicks={clicks} pos={sorted(pos)}")
    rep.check("a key played during the count-in is not recorded",
              s.peek(A.seq_notes, 16) == [0xFF] * 16)
    c1 = s.peek(A.click_n); s.frame(70)
    rep.check("the metronome clicks on the beat while armed", (s.peek(A.click_n) - c1) & 0xFF >= 2,
              f"{(s.peek(A.click_n) - c1) & 0xFF} clicks in 70 frames")
    s.consol(select=True); s.frame(3); s.consol(); s.frame(2)
    c2 = s.peek(A.click_n); s.frame(70)
    rep.check("silent once disarmed (the loop keeps playing)",
              s.peek(A.click_n) == c2 and s.get("seq_play") == 1 and s.get("seq_rec") == 0)
    rep.check("console keys still read after clicking (CONSOL bits 0-2 left clear)", s.peek(A.con_now) == 0,
              f"con_now={s.peek(A.con_now)}")
    s.set("seq_play", 0); _clean(s)


def f3_record_to_nearest_step(s, rep):
    rep.section("F3: real-time recording lands on the NEAREST step")
    def take(offset):
        _clean(s)
        s.set("tempo", 5); s.set("seq_len", 16)     # 80 BPM: ~9.4 frames a step
        s.set("seq_pos", 0); s.fire_step(); s.set("seq_play", 1); s.set("seq_rec", 1)
        with s.frozen("read_keyboard"):
            last = 0
            for _ in range(200):                    # the tick that plays step 4
                s.frame(1)
                p = s.get("seq_pos")
                if p != last and last == 4:
                    break
                last = p
            if offset:
                s.frame(offset)
            s.set("note_idx", 4); s.frame(2); s.set("note_idx", 0xFF); s.frame(30)
        got = [i for i in range(16) if s.get("seq_notes", i) == 4]
        s.set("seq_play", 0); s.set("seq_rec", 0); s.frame(2)
        return got
    early, late = take(1), take(7)
    rep.check("struck 1 frame after step 4's tick -> step 4 (it used to go to step 5)", early == [4], f"{early}")
    rep.check("struck 7 frames after (nearer the next tick) -> step 5", late == [5], f"{late}")
    _clean(s)


def f4_drum_lane(s, rep):
    rep.section("F4: the drum lane - a step holds a note AND a drum; old $FD steps still play")
    _clean(s)
    s.set("drum_dec", 6); s.set("seq_rec", 1); s.set("seq_play", 0); s.frame(3)
    for k in "Q148":
        s.play(k)
    s.drain()
    st = (s.peek(A.seq_notes, 4), s.peek(A.seq_drum, 4), s.get("seq_len"))
    rep.check("step entry Q 1 4 8: note lane [C, rest, rest, rest], drum lane [-, S, K, H]",
              st == ([0, 0xFF, 0xFF, 0xFF], [0, 1, 2, 3], 4), f"{st}")
    s.set("seq_rec", 0)
    # melody first, drums on a second take: neither erases the other
    _clean(s)
    s.set("drum_dec", 6); s.set("tempo", 5); s.set("seq_len", 8)
    s.set("seq_notes", 7, 2)
    s.set("seq_pos", 0); s.fire_step(); s.set("seq_play", 1); s.set("seq_rec", 1)
    with s.frozen("read_keyboard"):
        last = 0
        for _ in range(200):
            s.frame(1)
            p = s.get("seq_pos")
            if p != last and last == 2:
                break
            last = p
        s.frame(1); s.set("note_idx", 0xFC); s.frame(2); s.set("note_idx", 0xFF); s.frame(20)
    rep.check("a kick overdubbed on step 2 keeps the note there",
              s.get("seq_notes", 2) == 7 and s.get("seq_drum", 2) == 2,
              f"note={s.get('seq_notes', 2)} drum={s.get('seq_drum', 2)}")
    s.set("seq_rec", 0); s.set("seq_pos", 2); s.fire_step(); s.frame(1)
    rep.check("playback fires both on that step",
              s.peek(A.drum_level) == 15 and s.peek(A.drum_id) == 1 and s.peek(A.seq_voice) != 0xFF,
              f"drum_level={s.peek(A.drum_level)} id={s.peek(A.drum_id)} seq_voice={s.peek(A.seq_voice):#x}")
    s.set("seq_play", 0)
    s.poke(A.cur_param, A.PG2BASE); s.poke(A.seq_dirty, 3); s.settle_display()
    rep.check("the grid's second row shows the lane (K under step 2, blank elsewhere)",
              _text(s, 4 + 2 * 2, 64, 1) == "K" and _text(s, 4, 64, 1) == " " and s.peek(A.seq_dirty) == 0,
              repr(_text(s, 4, 64, 6)))
    # (CLEAR is Shift+<; the bridge has no '<' key: point the compare at J for one tap)
    op = Synth.label_addr("hi_navkeys") + 9
    orig = s.peek(op)
    try:
        s.poke(op, 0x01)
        s.drain(); s.a.key("J", shift=True)
        for _ in range(60):
            s.frame(1)
            if s.get("seq_len") == 0:
                break
    finally:
        s.poke(op, orig)
    rep.check("CLEAR wipes the drum lane too", s.peek(A.seq_drum, 16) == [0] * 16 and s.get("seq_len") == 0)
    _clean(s)
    s.set("drum_dec", 6); s.step_seq([0xFF, 0xFD, 0xFF, 0xFF], tempo=12)
    hit = False
    for _ in range(40):
        s.frame(1); hit = hit or s.peek(A.drum_level) == 15
    rep.check("a $FD step in the note lane (old patterns) still hits the snare", hit)
    s.set("seq_play", 0); _clean(s)


def f5_three_drum_sounds(s, rep):
    rep.section("F5: three drum sounds - snare (1), kick (4), hat (8)")
    for key, code, did, dist, name in (("1", 0xFD, 0, 0x00, "DRM"), ("4", 0xFC, 1, 0xA0, "KIK"), ("8", 0xFB, 2, 0x80, "HAT")):
        _clean(s)
        s.set("drum_dec", 8); s.frame(3)
        hit = s.play(key); seen = s.get("note_idx")
        rep.check(f"key {key} reads as drum code {code:#x}", bool(hit) and seen == code, f"note_idx={seen:#x}")
        with s.frozen("read_keyboard"):
            s.set("note_idx", 0xFF); s.frame(12); s.poke(A.drum_level, 0); s.frame(2)
            s.set("note_idx", code)
            f, c = [], []
            for _ in range(6):
                s.frame(1); p = s.pokey(); f.append(p["AUDF4"]); c.append(p["AUDC4"])
            s.set("note_idx", 0xFF)
        ok = s.peek(A.drum_id) == did and all(x & 0xF0 == dist for x in c) and c[0] & 15 == 15
        ok = ok and (f == sorted(f) and f[-1] > f[0] if did == 1 else len(set(f)) == 1)
        rep.check(f"key {key}: sound {did}, distortion {dist:#04x}" + (", pitch falling" if did == 1 else ", fixed pitch"),
                  ok, f"AUDF4={f} AUDC4={[hex(x) for x in c]}")
        s.frame(3)
        rep.check(f"key {key}: NOTE field shows {name}", _text(s, 35, 0, 3) == name or s.peek(A.prev_dnote) == 0xFF,
                  repr(_text(s, 35, 0, 3)))
    # hat decays twice as fast as the snare
    def ring(code):
        _clean(s); s.set("drum_dec", 6); s.frame(2)
        with s.frozen("read_keyboard"):
            s.set("note_idx", code); n = 0
            for _ in range(200):
                s.frame(1); n += 1
                if s.peek(A.drum_level) == 0:
                    break
            s.set("note_idx", 0xFF)
        return n
    sn, hat = ring(0xFD), ring(0xFB)
    rep.check("the hat rings about half as long as the snare", 0.4 < hat / sn < 0.6, f"snare {sn} frames, hat {hat}")
    _clean(s)


def f6_lfo_shapes_and_destinations(s, rep):
    rep.section("F6: LFO SHAPE and LFO DEST")
    def run(dest, shape, hpf=0, frames=70):
        _clean(s)
        for k, v in (("lfod", 15), ("lfor", 12), ("lfo_dest", dest), ("lfo_shape", shape),
                     ("hpf_cut", hpf), ("volume", 12), ("sus", 12)):
            s.set(k, v)
        s.set("lastv", 3)
        vals, f1, c1, f3 = [], [], [], []
        with s.held_key(4):
            for _ in range(frames):
                s.frame(1); p = s.pokey()
                v = s.peek(A.lfo_val); vals.append(v - 256 if v > 127 else v)
                f1.append(p["AUDF1"]); c1.append(p["AUDC1"] & 15); f3.append(p["AUDF3"])
        return vals, f1, c1, f3
    vals, f1, c1, f3 = run(0, 0)
    rep.check("PITCH (default): AUDF wobbles, level steady", len(set(f1)) >= 3 and len(set(c1)) == 1, f"AUDF {sorted(set(f1))}")
    vals, f1, c1, f3 = run(1, 0)
    rep.check("VOLUME: tremolo - the level dips, the pitch does not move",
              len(set(f1)) == 1 and max(c1) == 12 and 4 <= min(c1) <= 6, f"levels {min(c1)}..{max(c1)} AUDF {set(f1)}")
    vals, f1, c1, f3 = run(2, 0, hpf=8)
    rep.check("FILTER: the cutoff clock sweeps around 32, note pitch and level steady",
              len(set(f1)) == 1 and len(set(c1)) == 1 and min(f3) <= 26 and max(f3) >= 38, f"AUDF3 {min(f3)}..{max(f3)}")
    vals, *_ = run(0, 1)
    rep.check("SQUARE: jumps between two values", len(set(vals)) == 2 and min(vals) < 0 < max(vals), f"{sorted(set(vals))}")
    vals, *_ = run(0, 2)
    rises = sum(b >= a for a, b in zip(vals, vals[1:]))
    rep.check("RAMP: rises steadily, then snaps back", rises >= len(vals) - 12 and min(vals) <= -7 and max(vals) >= 7,
              f"{rises}/{len(vals) - 1} rising")
    vals, *_ = run(0, 3)
    rep.check("RANDOM: several held values", len(set(vals)) >= 4, f"{sorted(set(vals))}")
    _clean(s)
    for idx, want in ((16, "PITCH "), (17, "TRIANG")):
        s.poke(A.cur_param, idx); s.settle_display()
        col = s.peek(A.p_knobcx + idx) // 8
        rep.check(f"param {idx} shows its value by name", _text(s, col, s.peek(A.p_scan + idx), 6) == want,
                  repr(_text(s, col, s.peek(A.p_scan + idx), 6)))
    s.set("lfo_dest", 2); s.poke(A.cur_param, 16); s.settle_display()
    rep.check("... and follows the value", _text(s, s.peek(A.p_knobcx + 16) // 8, s.peek(A.p_scan + 16), 6) == "FILTER")
    _clean(s)


def f7_pitch_envelope(s, rep):
    rep.section("F7: PITCH ENV - a new note starts sharp and falls onto pitch")
    for clk in (0, 2):
        _clean(s)
        s.set("clock15", clk); s.poke(A.prev_clkm, clk); s.frame(12)
        s.set("pitch_env", 12); s.set("lastv", 3 if clk == 0 else 1); s.frame(2)
        div = []
        with s.frozen("read_keyboard"):
            s.set("note_idx", 0xFF); s.frame(2); s.set("note_idx", 0)
            for _ in range(18):
                s.frame(1); p = s.pokey()
                div.append(p["AUDF1"] if clk == 0 else p["AUDF1"] | (p["AUDF2"] << 8))
            s.set("note_idx", 0xFF)
        end = div[-1]
        rep.check(f"{'NORMAL' if clk == 0 else '16-BIT'}: divider starts >= 10% low, rises every frame, settles in 12",
                  div[0] < end * 0.9 and div[:13] == sorted(div[:13]) and div[12] == end and len(set(div[12:])) == 1,
                  f"{div[:14]}")
    _clean(s)
    s.set("lastv", 3)
    with s.frozen("read_keyboard"):
        s.set("note_idx", 0); f = []
        for _ in range(6):
            s.frame(1); f.append(s.pokey()["AUDF1"])
        s.set("note_idx", 0xFF)
    rep.check("PITCH ENV 0 (default): on pitch from the first frame", len(set(f)) == 1, f"{f}")
    _clean(s)


def f8_octave_keys_and_note_field(s, rep):
    rep.section("F8: < and > step OCTAVE; the NOTE field shows what sounds")
    _clean(s)
    op = Synth.label_addr("nav_more")
    code = s.peek(op, 40)
    lt, gt = code.index(0x36), code.index(0x37)             # the cmp #'<' / cmp #'>' operands
    def tap(letter, expect_change=True):
        before = s.get("octave")
        s.drain(); s.key(letter)
        seen = False
        for _ in range(150):                        # (the bridge delivers keys late)
            s.frame(1)
            seen = seen or s.peek(A.nav_prev) != 0xFF
            if seen and s.peek(A.nav_prev) == 0xFF:   # pressed and released again
                break
        return s.get("octave")
    try:
        # the bridge has no < or > key: point the two compares at free letters
        s.poke(op + lt, 0x15); s.poke(op + gt, 0x16)          # B, X
        s.poke(A.cur_param, 6)
        o1 = tap("B"); o2 = tap("B"); o3 = tap("B"); o4 = tap("X")
    finally:
        s.poke(op + lt, 0x36); s.poke(op + gt, 0x37)
    rep.check("< steps down to -2 and stops; > steps up; the selected param stays",
              (o1, o2, o3, o4, s.peek(A.cur_param)) == (1, 0, 0, 1, 6), f"{(o1, o2, o3, o4)}")
    s.set("octave", 2); s.frame(3)
    with s.held_key(0):
        s.frame(4); n1 = _text(s, 35, 0, 3)
        s.set("octave", 1); s.frame(6); n2 = _text(s, 35, 0, 3)     # still the old note sounding
        s.set("clock15", 1); s.frame(14); n3 = _text(s, 35, 0, 3)   # re-struck in the new mode
    s.frame(6)
    rep.check("held key: the name is the SOUNDING note - unchanged by OCTAVE until re-struck (a CLOCK change does)",
              (n1, n2, n3) == ("C 6", "C 6", "C 3"), f"{(n1, n2, n3)}")
    rep.check("blank when nothing sounds", _text(s, 35, 0, 3) == "   ", repr(_text(s, 35, 0, 3)))
    _clean(s)
    s.step_seq([9, 0xFF], tempo=0); s.frame(4)
    n4 = _text(s, 35, 0, 3)
    for _ in range(60):
        s.frame(1)
        if s.peek(A.seq_voice) == 0xFF:
            break
    s.frame(4)
    rep.check("no key down: it shows the sequencer's note, and clears on a rest",
              n4 == "A 6" and _text(s, 35, 0, 3) == "   ", f"{n4!r} then {_text(s, 35, 0, 3)!r}")
    s.set("seq_play", 0); _clean(s)


def f9_envelope_picture_and_focus_bar(s, rep):
    rep.section("F9: envelope picture on the Voice page; the focus bar waits for its label")
    _clean(s)
    s.set("volume", 12); s.set("atk", 4); s.set("dec", 4); s.set("sus", 6); s.set("rel", 6)
    s.poke(A.cur_param, 12); s.settle_display()
    s.poke(A.cur_param, 0); s.settle_display(); s.frame(6)
    box = lambda: [s.peek(s.fb_addr(128, y), 4) for y in range(40, 72)]
    b = box()
    peak, sus = 71 - 2 * 12 - 40, 71 - 2 * 6 - 40
    rep.check("drawn: starts on the base line, peaks on VOLUME's row, nothing above it",
              any(b[31]) and any(b[peak]) and not any(x for row in b[:peak] for x in row), f"peak row {b[peak]}")
    rep.check("the sustain shelf is 8 pixels wide on SUSTAIN's row",
              sum(bin(x).count("1") for x in b[sus]) >= 8, f"{b[sus]}")
    s.set("sus", 10); s.frame(6)
    rep.check("it follows a param change", box() != b)
    rep.check("nothing else on the page was touched (gap columns blank outside the box)",
              not any(s.peek(s.fb_addr(128, y), 4) != [0, 0, 0, 0] for y in (30, 38, 73, 74)))
    s.screenshot("40_envelope.png")
    early = 0
    s.poke(A.cur_param, A.PG2BASE + 1)
    for _ in range(60):
        s.frame(1)
        cur = s.peek(A.cur_param)
        if s.peek(A.pm_prevp) == cur and (s.peek(A.rd_clr) < 124 or s.peek(A.rd_lbl) <= cur):
            early += 1
    rep.check("page change: the bar appears only once its label is drawn",
              early == 0 and s.peek(A.pm_prevp) == A.PG2BASE + 1, f"{early} early frames")
    _clean(s)


def f10_syn1_file_still_loads(s, rep):
    rep.section("F10: a SYN1 preset file (18 params a slot) loads into the 21-param bank")
    d = tempfile.mkdtemp(prefix="synthdisk_")
    old = [[(3 * sl + i) % 3 if i in (0, 3, 11) else (sl + i) % 16 for i in range(18)] for sl in range(4)]
    for o in old:
        o[2] = 2                                     # OCTAVE within the 8-bit cap
    with open(os.path.join(d, "SYNTH.PRE"), "wb") as f:
        f.write(b"SYN1" + bytes(v for o in old for v in o))
    x = Synth()
    try:
        x.launch()
        x.a.device_set("hostfs", readonly=False, fakedisk=True, path1=d)
        x.boot()
        x.poke(A.cur_param, PRESET_IDX); x.frame(30)
        x.drain(); x.a.key("G", shift=True)
        for _ in range(200):
            x.frame(1)
            if x.peek(A.saved_flash) > 0:
                break
        msg = x.peek(A.flash_msg)
        bank = x.peek(A.preset_bank, 4 * A.NSAVE)
        live = [x.get_param(i) for i in range(A.NSAVE + 1) if i != PRESET_IDX]
    finally:
        x.close()
        shutil.rmtree(d, ignore_errors=True)
    want = [v for o in old for v in (o[:15] + [0, 0, 0] + o[15:])]
    rep.check("load -> READ", msg == 2, f"flash_msg={msg}")
    rep.check("every old value lands on its param; the three new ones are 0", bank == want,
              f"slot0 {bank[:21]} want {want[:21]}")
    rep.check("slot 0 applied live", live == want[:21], f"{live}")


def f11_swing(s, rep):
    rep.section("F11: SWING holds back the off-beat steps, the bar keeps its length")
    def ticks(sw, frames=230):
        _clean(s)
        s.set("tempo", 5); s.set("swing", sw); s.set("seq_len", 16)     # 80 BPM
        s.set("seq_pos", 0); s.fire_step(); s.set("seq_play", 1)
        ev, od, last = [], [], 0
        for f in range(frames):
            s.frame(1)
            p = s.get("seq_pos")
            if p != last:
                (od if last & 1 else ev).append(f)
                last = p
        s.set("seq_play", 0); s.set("swing", 0); s.frame(2)
        return ev, od
    def lag(ev, od):
        d = [o - max(e for e in ev if e < o) for o in od if any(e < o for e in ev)]
        return sum(d) / len(d)
    e0, o0 = ticks(0); e1, o1 = ticks(10)
    step = s.step_frames(5)
    want = step * (1 + 10 * 8 / 256)
    rep.check("SWING 0: off-beat steps one step after the on-beat ones", abs(lag(e0, o0) - step) < 0.7,
              f"{lag(e0, o0):.2f} frames (step {step:.2f})")
    rep.check("SWING 10: they come 10/32 of a step later", abs(lag(e1, o1) - want) < 0.9,
              f"{lag(e1, o1):.2f} frames (want {want:.2f})")
    rep.check("the on-beat steps stay on the grid", len(e0) == len(e1) and all(abs(a - b) <= 1 for a, b in zip(e0, e1)),
              f"{e0[:5]} / {e1[:5]}")
    s.poke(A.cur_param, P("tempo")); s.settle_display()     # (a focused label is inverse)
    rep.check("SWING is on the Sequencer page, labelled, 0 shown as OFF",
              s.peek(A.page) == 2 and _text(s, 21, 36, 5) in ("SWING", "SWI?G") and _text(s, 33, 36, 3) == "OFF",
              f"page {s.peek(A.page)} {_text(s, 21, 36, 5)!r} {_text(s, 33, 36, 3)!r}")
    _clean(s)


def f12_accent(s, rep):
    rep.section("F12: OPTION marks an accent while armed; unmarked steps play 3 levels down")
    _clean(s)
    s.set("seq_rec", 1); s.set("seq_play", 0); s.frame(3)
    s.consol(option=True); s.frame(3)
    sus = s.get("sustain_ped")
    s.play("Q"); s.drain()
    s.consol(); s.frame(3)
    s.play("E"); s.drain()
    st = (s.peek(A.seq_notes, 2), s.peek(A.seq_drum, 2))
    rep.check("step entry: OPTION+Q -> marked step, plain E -> unmarked", st == ([0, 4], [0x80, 0]), f"{st}")
    rep.check("OPTION does not sustain while record is armed", sus == 0, f"sustain_ped={sus}")
    s.set("seq_rec", 0); s.frame(2)
    s.poke(A.cur_param, A.PG2BASE); s.poke(A.seq_dirty, 3); s.settle_display()
    rep.check("the marked step is drawn inverse on the drum row",
              s.cell(4, 64) == s.glyph(0, inv=True) and s.cell(6, 64) == s.glyph(0),
              f"{s.cell(4, 64)[:2]} / {s.cell(6, 64)[:2]}")
    def peaks(drum):
        _clean(s)
        s.set("volume", 10); s.set("atk", 0); s.set("tempo", 3)
        s.set("seq_notes", 0, 0); s.set("seq_notes", 4, 1); s.set("seq_len", 2)
        for i, v in enumerate(drum):
            s.set("seq_drum", v, i)
        s.set("seq_pos", 0); s.fire_step(); s.set("seq_play", 1)
        pk = {}
        for _ in range(36):
            s.frame(1)
            v = s.peek(A.seq_voice)
            if v == 0xFF:
                continue
            stp = (s.get("seq_pos") - 1) % 2
            pk[stp] = max(pk.get(stp, 0), s.chan(v + 1)[1] & 15)
        s.set("seq_play", 0); s.frame(2)
        return pk
    pk = peaks([0x80, 0])
    rep.check("accented step at VOLUME (10), the other at 7", pk == {0: 10, 1: 7}, f"{pk}")
    pk = peaks([0, 0])
    rep.check("no marks in the pattern -> every step at VOLUME", pk == {0: 10, 1: 10}, f"{pk}")
    _clean(s)


def f13_transpose(s, rep):
    rep.section("F13: TRANSPOSE mode (X) - a key re-roots the playing pattern")
    _clean(s)
    s.poke(A.cur_param, A.PG2BASE); s.settle_display()
    s.set("seq_notes", 0, 0); s.set("seq_notes", 7, 1); s.set("seq_len", 2); s.set("tempo", 8)
    s.set("seq_pos", 0); s.fire_step(); s.set("seq_play", 1)
    s.drain(); s.key("X")
    for _ in range(40):
        s.frame(1)
        if s.peek(A.seq_xmode):
            break
    rep.check("X switches TRANSPOSE mode on", s.peek(A.seq_xmode) == 1)
    s.play("E")
    hv = s.get("held")
    s.drain()
    base = 12 * s.get("octave")
    seen = set()
    for _ in range(30):
        s.frame(1)
        v = s.peek(A.seq_voice)
        if v != 0xFF:
            seen.add(s.get("vnote", v))
    rep.check("E sets the root (+4) and does not sound", s.peek(A.seq_xpose) == 4 and hv == 0xFF,
              f"xpose={s.peek(A.seq_xpose)} held={hv:#x}")
    rep.check("the pattern plays 4 semitones up", seen == {base + 4, base + 11}, f"{sorted(seen)} (base {base})")
    s.drain(); s.key("X")
    for _ in range(40):
        s.frame(1)
        if not s.peek(A.seq_xmode):
            break
    s.frame(6)
    rep.check("mode off: the transposition stays and the badge reads XPOSE 04",
              s.peek(A.seq_xmode) == 0 and s.peek(A.seq_xpose) == 4 and _text(s, 18, 72, 8) == "XPOSE 04",
              f"mode={s.peek(A.seq_xmode)} xpose={s.peek(A.seq_xpose)} {_text(s, 18, 72, 8)!r}")
    ok = s.play("Q")
    rep.check("... and keys play live again", bool(ok) and s.get("held") != 0xFF, f"held={s.get('held'):#x}")
    s.drain()
    s.consol(select=True); s.frame(3); s.consol(); s.frame(3)
    rep.check("arming record puts the transposition back to 0", s.peek(A.seq_xpose) == 0)
    s.frame(6)
    rep.check("the badge is gone", _text(s, 18, 72, 8) == " " * 8, repr(_text(s, 18, 72, 8)))
    s.set("seq_rec", 0); s.set("seq_play", 0)
    _clean(s)


def _shot_rows(s, name):
    """Screenshot -> {scanline: [RGB of every pixel on that line]} (PIL)."""
    from PIL import Image
    from ..harness import SHOTS
    s.screenshot(name)
    im = Image.open(os.path.join(SHOTS, name)).convert("RGB")
    x0, y0 = (im.width - 320) // 2, 24               # playfield origin in the 336x240 frame
    return lambda x, y: im.getpixel((x0 + x, y0 + y))


def f14_colour(s, rep):
    rep.section("F14: colour - title-bar kernel, a DLI band per panel row, key light, beat pulse")
    _clean(s)
    dl = Synth.label_addr("dlist")
    raw = s.peek(dl, 3 + 3 + 101 + 3 + 89)
    lines, i = [], 3
    while len(lines) < 192:                          # one entry per scanline (mode byte)
        lines.append(raw[i]); i += 3 if raw[i] & 0x40 else 1
    dli = [n for n, b in enumerate(lines) if b & 0x80]
    rep.check("DLIs: the last blank line + scanlines 30/50/70/90/105/123/131/183",
              raw[2] == 0xF0 and dli == [30, 50, 70, 90, 105, 123, 131, 183], f"{raw[2]:02X} {dli}")
    rep.check("the DLI vector points at the colour handler",
              s.peek(0x0200) | (s.peek(0x0201) << 8) == A.dli_h)
    s.poke(A.cur_param, 0); s.settle_display()
    px = _shot_rows(s, "f14_voice.png")
    title = [px(2, y) for y in range(8)]
    rep.check("the title bar is a gradient (>= 3 colours over its 8 lines, mirrored)",
              len(set(title)) >= 3 and title[1] == title[6] and title[0] == title[7], f"{title[:4]}")
    bands = [px(2, y) for y in (20, 40, 60, 80, 100, 115)]
    rep.check("the panel has at least 5 differently tinted bands", len(set(bands)) >= 5, f"{bands}")
    hint, kbd = px(2, 126), px(2, 150)
    rep.check("hint strip tinted, keyboard background black", hint != (0, 0, 0) and max(kbd) < 16 and hint not in bands,
              f"hint {hint} kbd {kbd}")
    top, front = px(20, 175), px(20, 186)            # inside the first white key
    rep.check("white keys: bright, with a darker front edge", min(top) > 180 and max(front) < min(top) - 30,
              f"{top} / {front}")
    # key light: live key (white E, black C#), then the sequencer's note
    pp3 = 0x6C00 + 0x300
    with s.frozen("read_keyboard"):
        s.set("note_idx", 4); s.frame(3)
        pm = s.a.pmg()
        w = (int(pm["hposp"][3].lstrip("$"), 16), s.peek(pp3 + 32 + 170), s.peek(pp3 + 32 + 140))
        px = _shot_rows(s, "f14_key.png")
        lit, unlit = px(10 + 30 * 2 + 14, 180), px(10 + 30 * 3 + 14, 180)
        s.set("note_idx", 1); s.frame(3)
        pm = s.a.pmg()
        b = (int(pm["hposp"][3].lstrip("$"), 16), s.peek(pp3 + 32 + 170), s.peek(pp3 + 32 + 140))
        s.set("note_idx", 0xFF); s.frame(3)
        off = (s.peek(A.kl_prev), s.peek(pp3 + 32 + 140), s.peek(pp3 + 32 + 170))
    rep.check("white key E: player 3 over the lower key (x 83, $FE), nothing on the black-key rows",
              w == (83, 0xFE, 0), f"{w}")
    rep.check("... and the key is tinted on screen, its neighbour is not",
              max(lit) - min(lit) > 40 and max(unlit) - min(unlit) < 16, f"{lit} / {unlit}")
    rep.check("black key C#: player 3 over the black key (x 64, $F0)", b == (64, 0, 0xF0), f"{b}")
    rep.check("released: the light is erased", off == (0xFF, 0, 0), f"{off}")
    s.set("seq_notes", 7, 0); s.set("seq_len", 1); s.set("tempo", 3)
    s.set("seq_pos", 0); s.fire_step(); s.set("seq_play", 1); s.frame(2)
    pulse = s.peek(A.title_add)
    seqkey = (s.peek(A.kl_prev), s.peek(0x02C3))
    for _ in range(8):
        s.frame(1)
    rep.check("a beat brightens the title bar for a few frames (6 on step 0)",
              pulse == 6 and s.peek(A.title_add) == 0, f"title_add {pulse} -> {s.peek(A.title_add)}")
    rep.check("the sequencer's note lights its key (G) in the second colour",
              seqkey == (7, A.SEQL_COL), f"{seqkey}")
    s.set("seq_play", 0); s.frame(4)
    rep.check("stopped: light off", s.peek(A.kl_prev) == 0xFF)
    _clean(s)


def f15_help_page(s, rep):
    rep.section("F15: the help page (HELP or ?) - every key on one screen, any key goes back")
    _clean(s)
    s.poke(A.cur_param, 0); s.settle_display()
    s.drain(); s.a.key("SLASH", shift=True)
    for _ in range(40):
        s.frame(1)
        if s.peek(A.help_on):
            break
    for _ in range(150):
        s.frame(1)
        if s.peek(A.help_ln) == A.HELP_N and s.peek(A.hint_pos) == 0xFF:
            break
    s.frame(3)
    first, last = _text(s, 0, 16, 23), _text(s, 0, 16 + 8 * (A.HELP_N - 1), 18)
    rep.check("? opens it: the key list is on screen",
              s.peek(A.page) == 3 and first == "KEYS    Q-P WHITE NOTES" and last == "OPTION  HOLD NOTES", f"{first!r} / {last!r}")
    pm = s.a.pmg()
    rep.check("focus bar and playhead hidden", [int(h.lstrip("$"), 16) for h in pm["hposp"][:3]] == [0, 0, 0], f"{pm['hposp']}")
    rep.check("hint line: ANY KEY = BACK TO THE PANEL", _text(s, 6, A.HINTSCAN, 27) == "ANY KEY = BACK TO THE PANEL",
              repr(_text(s, 6, A.HINTSCAN, 27)))
    s.screenshot("f15_help.png")
    s.drain(); s.key("SPACE")
    for _ in range(40):
        s.frame(1)
        if not s.peek(A.help_on):
            break
    s.settle_display()
    rep.check("a key goes back to the panel (VOLUME label is there again)",
              s.peek(A.page) == 0 and _text(s, 2, 36, 5) == "OLUME", repr(_text(s, 1, 36, 6)))
    _clean(s)


def f16_older_and_damaged_files(s, rep):
    rep.section("F16: a SYN2 file loads the bank and leaves the pattern; a damaged SYN3 pattern is made safe")
    d = tempfile.mkdtemp(prefix="synthdisk_")
    slot = [1, 9, 2, 0, 5, 3, 2, 4, 9, 6, 0, 1, 0, 0, 0, 1, 2, 5, 11, 0, 0]
    bank = bytes(slot * 4)
    def load(x, blob):
        with open(os.path.join(d, "SYNTH.PRE"), "wb") as f:
            f.write(blob)
        x.poke(A.saved_flash, 0); x.poke(A.flash_msg, 0)
        x.poke(A.cur_param, PRESET_IDX); x.frame(10)
        x.drain(); x.a.key("G", shift=True)
        for _ in range(200):
            x.frame(1)
            if x.peek(A.saved_flash) > 0:
                break
        m = x.peek(A.flash_msg); x.frame(110)
        return m
    x = Synth()
    try:
        x.launch()
        x.a.device_set("hostfs", readonly=False, fakedisk=True, path1=d)
        x.boot()
        for i in range(16):
            x.set("seq_notes", 5, i); x.set("seq_drum", 1, i)
        x.set("seq_len", 12); x.set("swing", 4)
        m2 = load(x, b"SYN2" + bank)
        st2 = (x.peek(A.preset_bank, 21), x.peek(A.seq_notes, 16), x.get("seq_len"), x.get("swing"))
        bad = bytes([40, 99]) + bytes([3, 17, 0x80, 0xFC, 0xFD, 0xFE, 0xFF, 16] * 2) + bytes([0, 3, 4, 0x83, 0x84, 0xFF, 1, 2] * 2)
        m3 = load(x, b"SYN3" + bank + bad)
        st3 = (x.get("seq_len"), x.get("swing"), x.peek(A.seq_notes, 8), x.peek(A.seq_drum, 8))
        m4 = load(x, b"SYN3" + bank + bad[:20])              # wrong length
    finally:
        x.close()
        shutil.rmtree(d, ignore_errors=True)
    rep.check("SYN2 (88 bytes): READ, bank loaded, pattern untouched",
              m2 == 2 and st2 == (slot, [5] * 16, 12, 4), f"msg {m2} {st2[2:]}")
    rep.check("damaged SYN3 pattern: length capped, SWING reset, bad notes -> rests, bad drums cleared (accent kept)",
              m3 == 2 and st3 == (16, 0, [3, 0xFF, 0xFF, 0xFF, 0xFD, 0xFE, 0xFF, 16], [0, 3, 0, 0x83, 0x80, 0x80, 1, 2]),
              f"msg {m3} {st3}")
    rep.check("a file of any other length is refused (ERROR)", m4 == 3, f"msg {m4}")


SCENARIOS = [f1_tempo_is_bpm, f2_count_in_and_metronome, f3_record_to_nearest_step, f4_drum_lane,
             f5_three_drum_sounds, f6_lfo_shapes_and_destinations, f7_pitch_envelope,
             f8_octave_keys_and_note_field, f9_envelope_picture_and_focus_bar, f10_syn1_file_still_loads,
             f11_swing, f12_accent, f13_transpose, f14_colour, f15_help_page, f16_older_and_damaged_files]
