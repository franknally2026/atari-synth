"""Regression scenarios for the second deep review (docs/DEEP_REVIEW_2026-11b.md).

Each scenario is named after its finding id (R1..). Registered LAST; every
scenario puts back what it touches.
"""
from ..harness import A  # addresses/constants from the listing
import collections

from ..harness import Synth, PH_SUSTAIN

SEQ_VOICE = A.seq_voice
CUR = A.cur_param
PAGE = A.page


def _quiet(s, clock=0):
    s.set("clock15", clock); s.poke(A.prev_clkm, clock)
    for k in ("lfod", "detune", "arp", "drum_dec", "hpf_cut", "drum_beat",
              "porta_rate", "seq_play", "seq_rec", "sustain_ped"):
        s.set(k, 0)
    s.set("wave", 0); s.set("volume", 12); s.set("atk", 0); s.set("dec", 2)
    s.set("sus", 10); s.set("rel", 1); s.set("octave", 2)
    s.set("held", 0xFF); s.set("prevheld", 0xFF); s.poke(SEQ_VOICE, 0xFF)
    for k in ("lfo_dest", "lfo_shape", "pitch_env"):
        s.set(k, 0)
    s.poke(A.seq_cnt, 0)
    s.set("swing", 0); s.poke(A.swing_pend, 0); s.poke(A.seq_xmode, 0); s.poke(A.seq_xpose, 0)
    for i in range(4):
        s.set("vlevel", 0, i); s.set("vphase", 0, i); s.poke(A.vatt + i, 0)
    s.frame(15)


def r1_allocator_never_steals_a_held_voice(s, rep):
    rep.section("R1: the sequencer never steals the voice of a held live note (and back)")
    cases = [("NORMAL 4 voices", 0, {}), ("16-BIT", 2, {}),
             ("HP FILTER (2 voices)", 0, {"hpf_cut": 8}),
             ("unison DETUNE", 0, {"detune": 15})]
    # (16-BIT + DETUNE and HPF + DRUM have a single voice / pair: the live key
    # and the sequencer must share it -- documented, not tested here)
    for name, clk, extra in cases:
        _quiet(s, clk)
        for k, v in extra.items():
            s.set(k, v)
        s.frame(3)
        bad = []
        with s.frozen("read_keyboard"):
            s.set("note_idx", 0); s.frame(3)                 # hold live C (idx 24)
            hv = s.get("held")
            s.step_seq([4, 5, 7, 9, 11, 12, 14, 16], tempo=9)
            for _ in range(60):                              # ~10 steps
                s.frame(1)
                h = s.get("held")
                if h == 0xFF or s.get("vnote", h) != 24 or s.get("vlevel", h) == 0:
                    bad.append((h, s.get("vnote", h if h != 0xFF else 0)))
            s.set("seq_play", 0); s.poke(SEQ_VOICE, 0xFF)
            s.set("note_idx", 0xFF); s.frame(3)
        for k in extra:
            s.set(k, 0)
        rep.check(f"{name}: held note keeps its voice + pitch over 10 steps",
                  not bad, f"held voice {hv}; first bad {bad[:3]} ({len(bad)} frames)")
    _quiet(s, 0)


DBEAT_CNT = A.dbeat_cnt
PREV_SPOS = A.prev_spos
SEQ_DIRTY = A.seq_dirty
FB1, FB2 = 0x4000, 0x5000


def _fb(s, scan):
    base = FB1 + scan * 40 if scan < 102 else FB2 + (scan - 102) * 40
    return s.peek(base, 40)


def r2_diagonal_does_not_adjust(s, rep):
    rep.section("R2: a joystick diagonal moves the selection but adjusts nothing")
    _quiet(s)
    before = [s.get_param(i) for i in range(A.NPARAM)]
    s.poke(CUR, 1); s.frame(6)
    s.joy(0, "downleft"); s.frame(2); s.joy(0, "centre"); s.frame(6)
    after = [s.get_param(i) for i in range(A.NPARAM)]
    moved = s.get("curparam")
    changed = {i: (b, a) for i, (b, a) in enumerate(zip(before, after)) if a != b and i != 15}
    rep.check("selection moved one param down", moved == 2, f"cur={moved}")
    rep.check("no parameter value changed", not changed, f"{changed}")
    s.poke(CUR, 0); s.frame(6)


def r3_drum_peak_is_heard(s, rep):
    rep.section("R3: the drum's full-level peak is emitted (DRUM 1 used to start at 14)")
    _quiet(s)
    peaks = {}
    for dd in (1, 4):
        s.set("drum_dec", dd); s.frame(3)
        lv = []
        with s.frozen("read_keyboard"):
            s.set("note_idx", 0xFD)
            for _ in range(6):
                s.frame(1); lv.append(s.chan(4)[1] & 0x0F)
            s.set("note_idx", 0xFF); s.frame(30)
        peaks[dd] = (max(lv), lv.count(15))
    s.set("drum_dec", 0); s.frame(3)
    rep.check("DRUM 1: level 15 emitted", peaks[1][0] == 15, f"{peaks[1]}")
    rep.check("DRUM 4: level 15 held for 4 frames", peaks[4][1] == 4, f"{peaks[4]}")


def r4_select_restarts_rhythm(s, rep):
    rep.section("R4: SELECT from stopped restarts RHYTHM with the pattern (like START)")
    _quiet(s)
    s.poke(CUR, A.PG2BASE); s.frame(4)
    s.consol(); s.frame(3); s.consol(select=True); s.frame(4); s.consol(); s.frame(4)  # prime
    s.set("seq_play", 0); s.set("seq_rec", 0); s.frame(2)
    s.poke(DBEAT_CNT, 7)
    s.consol(select=True)
    for _ in range(20):
        s.frame(1)
        if s.get("seq_rec"):
            break
    cnt = s.peek(DBEAT_CNT)
    s.consol(); s.frame(3)
    rep.check("dbeat_cnt reset to 1 on the arm frame", cnt == 1, f"{cnt}")
    s.set("seq_play", 0); s.set("seq_rec", 0); s.poke(SEQ_VOICE, 0xFF); s.poke(CUR, 0); s.frame(6)


def r5_release_starts_at_once(s, rep):
    rep.section("R5: release starts on the key-up frame (no leftover-count delay)")
    _quiet(s)
    s.set("volume", 15); s.set("atk", 0); s.set("dec", 15); s.set("sus", 2); s.set("rel", 0)
    worst = 0
    with s.frozen("read_keyboard"):
        for hold in (3, 9, 14, 20):
            s.set("note_idx", 0); s.frame(hold)
            h = s.get("held"); lv0 = s.get("vlevel", h)
            s.set("note_idx", 0xFF)
            n = 0
            while n < 30:
                s.frame(1); n += 1
                if s.get("vlevel", h) < lv0:
                    break
            worst = max(worst, n)
            s.frame(40)
    s.set("dec", 2); s.set("sus", 10); s.set("rel", 1); s.set("volume", 12)
    rep.check("level drops within 2 frames of key-up (DECAY 15)", worst <= 2, f"worst {worst} frames")


def r6_backspace_after_full_entry(s, rep):
    rep.section("R6: Backspace after a full 16-step entry deletes step 15")
    _quiet(s)
    for i in range(16):
        s.set("seq_notes", i % 12, i)
    s.set("seq_len", 16); s.set("seq_wpos", 0); s.set("seq_rec", 1); s.set("seq_play", 0)
    s.poke(CUR, A.PG2BASE); s.frame(6)
    s.drain(); s.key("BACKSPACE")
    for _ in range(60):
        s.frame(1)
        if s.get("seq_len") != 16:
            break
    st = (s.get("seq_len"), s.get("seq_wpos"), s.get("seq_notes", 15), s.get("seq_notes", 14))
    s.set("seq_rec", 0); s.poke(CUR, 0); s.frame(6)
    rep.check("len 15, head 15, step 15 blank, step 14 kept", st == (15, 15, 0xFF, 2), f"{st}")


def r9_clear_leaves_one_head(s, rep):
    rep.section("R9: CLEAR redraws the head marker (no stray second arrow)")
    _quiet(s)
    op = Synth.label_addr("hi_navkeys") + 9
    for i in range(16):
        s.set("seq_notes", 0xFF, i)
    s.set("seq_len", 0); s.set("seq_wpos", 0); s.set("seq_rec", 1); s.set("seq_play", 0)
    s.poke(CUR, A.PG2BASE)
    for _ in range(40):
        s.frame(1)
    with s.frozen("read_keyboard"):
        for n in (0, 4, 7, 9, 11):
            s.set("note_idx", n); s.frame(3); s.set("note_idx", 0xFF); s.frame(3)
    s.frame(10)
    s.poke(op, 0x01)
    s.drain(); s.a.key("J", shift=True)
    for _ in range(40):
        s.frame(1)
        if s.get("seq_len") == 0:
            break
    s.poke(op, 0x36)
    s.frame(10)
    row = [_fb(s, 48 + r) for r in range(8)]
    heads = [st for st in range(16) if any(row[r][4 + st * 2] for r in range(8))]
    s.set("seq_rec", 0); s.poke(CUR, 0); s.frame(10)
    rep.check("exactly one head arrow, on step 0", heads == [0], f"arrows at {heads}")


def r10_key_indicator_keeps_keys_whole(s, rep):
    rep.section("R10: the key indicator no longer cuts 2 rows off the piano keys")
    _quiet(s)
    with s.frozen("read_keyboard"):
        s.set("note_idx", 3); s.frame(4); s.set("note_idx", 0xFF); s.frame(4)
        s.set("note_idx", 7); s.frame(4)
        r175, r186, r187 = _fb(s, 175), _fb(s, 186), _fb(s, 187)
        bar = [_fb(s, 189 + r) for r in range(3)]
        s.set("note_idx", 0xFF); s.frame(4)
    rep.check("key rows 186-187 intact (same as the key body)", r186 == r175 and r187 == r175)
    rep.check("indicator bar drawn below the keys (rows 189-191)", all(any(b) for b in bar))


def r11_strike_visible_on_focus(s, rep):
    rep.section("R11: 16-BIT strike-through is visible on the focused (inverse) label")
    _quiet(s, 2)
    s.poke(CUR, 13)                                    # HP FILTER, col 21 scan 16
    for _ in range(60):
        s.frame(1)
    strike = _fb(s, 19)[21:30]
    body = _fb(s, 16)[21:30]                           # inverse glyphs: top row lit
    _quiet(s, 0); s.poke(CUR, 0); s.frame(30)
    rep.check("focused label is inverse (lit background)", body == [0xFF] * 9, f"{body}")
    rep.check("strike row is a dark line through it", strike == [0] * 9, f"{strike}")


def r12_dodge_keeps_unison_apart(s, rep):
    rep.section("R12: a dodged dead divider never lands on its unison partner")
    _quiet(s)
    res = []
    with s.frozen("trigger_voices"):
        for wave, clk in ((2, 0), (2, 1), (1, 0)):
            s.set("clock15", clk); s.poke(A.prev_clkm, clk); s.frame(12)
            s.set("wave", wave); s.set("detune", 9); s.frame(2)
            for v, note in ((0, 24), (1, 24)):
                s.hold_voice(v, note=note, level=12)
            s.frame(3)
            f0, f1 = s.chan(1)[0], s.chan(2)[0]
            res.append((wave, clk, f0, f1))
        s.set("detune", 0); s.set("wave", 0); s.set("clock15", 0); s.poke(A.prev_clkm, 0); s.frame(12)
    rep.check("base and partner dividers always differ", all(a != b for _, _, a, b in res), f"{res}")


def r13_15k_in_tune(s, rep):
    rep.section("R13: 15 KHZ has its own pitch table (was ~30 cents flat)")
    import math
    tab = s.peek(Synth.label_addr("chrom15"), 65)
    f15 = 1773447 / 114
    cents = [1200 * math.log2(f15 / (2 * (a + 1)) / (65.40639 * 2 ** (i / 12))) for i, a in enumerate(tab)]
    mean = sum(cents[:41]) / 41
    rep.check("mean error over C2..E5 within 6 cents", abs(mean) < 6, f"{mean:.1f}c")
    _quiet(s, 1)
    with s.frozen("trigger_voices"):
        s.hold_voice(0, note=24, level=12); s.frame(3)
        f = s.chan(1)[0]
    _quiet(s, 0)
    rep.check("a held 15 KHZ note uses chrom15", f == tab[24], f"AUDF {f} vs {tab[24]}")


def r14_frame_budget(s, rep):
    rep.section("R14: the main loop never overruns a frame (page flips, focus, presets, CLOCK)")
    _quiet(s)
    wv = Synth.label_addr("wait_vbl")
    for i in range(16):
        s.set("seq_notes", [0, 4, 7, 12, 0xFD, 16, 2, 9][i % 8], i)
    s.set("drum_dec", 5)
    s.step_seq([0, 4, 7, 12, 0xFD, 16, 2, 9] * 2, tempo=9)
    s.frame(20)
    def run(name, during, frames):
        n = 0
        for i in range(frames):
            during(i); s.frame(1)
            pc = int(s.a.regs()["PC"].lstrip("$"), 16)
            n += not (wv <= pc <= wv + 7)
        rep.check(f"{name}: no overrun frames", n == 0, f"{n}/{frames}")
    run("page flips", lambda i: s.poke(CUR, [12, A.PG2BASE, 0][(i // 30) % 3]) if i % 30 == 0 else None, 180)
    run("focus scrolling", lambda i: s.joy(0, "down" if i % 40 < 38 else "centre"), 200)
    s.joy(0, "centre"); s.poke(CUR, 15); s.frame(30)
    run("PRESET knob", lambda i: s.joy(0, ["right", "right", "left", "left"][(i // 25) % 4]), 150)
    s.joy(0, "centre"); s.poke(CUR, 3); s.frame(30)
    run("CLOCK cycling", lambda i: s.joy(0, "right" if (i // 40) % 2 == 0 else "left"), 160)
    s.joy(0, "centre")
    s.set("seq_play", 0); s.poke(SEQ_VOICE, 0xFF)
    _quiet(s, 0); s.set("preset", 0); s.poke(CUR, 0); s.frame(40)


def matrix_all_modes(s, rep):
    """Every CLOCK x WAVEFORM x HPF x DRUM x DETUNE x GLIDE x ARP combination
    (384), a held note each: register-level hardware rules."""
    rep.section("Matrix: all 384 mode combinations - POKEY register rules")
    import itertools
    _quiet(s)
    bad = collections.defaultdict(list)
    combos = list(itertools.product((0, 1, 2), (0, 1, 2, 3), (0, 8), (0, 6), (0, 12), (0, 6), (0, 12)))
    for clk, wave, hpf, drum, det, glide, arp in combos:
        s.set("clock15", clk); s.poke(A.prev_clkm, clk)
        for k, v in (("wave", wave), ("hpf_cut", hpf), ("drum_dec", drum), ("detune", det),
                     ("porta_rate", glide), ("arp", arp)):
            s.set(k, v)
        s.frame(2)
        tag = f"clk{clk} w{wave} hpf{hpf} drm{drum} det{det} gl{glide} arp{arp}"
        with s.frozen("read_keyboard"):
            s.set("note_idx", 4); s.frame(14)
            for _ in range(3):
                s.frame(1)
                p = s.pokey()
                au = p["AUDCTL"]
                want = {0: 0x00, 1: 0x01, 2: 0x78}[clk]
                if clk < 2 and hpf:
                    want |= 0x04 | (0 if drum else 0x02)
                if au != want:
                    bad["AUDCTL"].append(f"{tag}: {au:#x}!={want:#x}")
                alim = s.peek(A.alim)
                for ch in range(1, 5):
                    f, c = p[f"AUDF{ch}"], p[f"AUDC{ch}"]
                    vol = c & 0x0F
                    if clk == 2:
                        if ch in (1, 3) and vol:
                            bad["16-bit low channel audible"].append(f"{tag} ch{ch}")
                        if ch in (2, 4) and vol and wave in (1, 2):
                            n = p[f"AUDF{ch-1}"] | (f << 8)
                            m = 31 if wave == 1 else 15
                            if (n + 7) % m == 0:
                                bad["16-bit dead divider"].append(f"{tag} ch{ch} N={n}")
                        continue
                    if vol and ch > alim and not (ch == 4 and drum):
                        bad["voice on a reserved channel"].append(f"{tag} ch{ch} alim {alim}")
                    if ch == 3 and hpf and vol:
                        bad["HPF clock channel audible"].append(f"{tag}")
                    if vol and ch <= alim and wave in (1, 2):
                        per = 28 if clk == 0 else 114
                        m = 31 if wave == 1 else 15
                        if ((f + 1) * per) % m == 0:
                            bad["8-bit dead divider"].append(f"{tag} ch{ch} AUDF={f}")
                if s.get("vlevel", 2) and clk == 2 or s.get("vlevel", 3) and clk == 2:
                    bad["16-bit voice 2/3 active"].append(tag)
            s.set("note_idx", 0xFF)
        s.set("arp", 0); s.frame(4)
        for _ in range(40):
            s.frame(1)
            if not any(s.get("vlevel", v) for v in range(4)):
                break
        if any(s.get("vlevel", v) for v in range(4)):
            bad["not silent after release"].append(tag)
    for k in ("hpf_cut", "drum_dec", "detune", "porta_rate", "arp"):
        s.set(k, 0)
    _quiet(s, 0)
    for name in ("AUDCTL", "voice on a reserved channel", "HPF clock channel audible",
                 "8-bit dead divider", "16-bit dead divider", "16-bit low channel audible",
                 "16-bit voice 2/3 active", "not silent after release"):
        rep.check(f"{len(combos)} combos: {name}", not bad[name],
                  f"{len(bad[name])} e.g. {bad[name][:3]}")


def r15_seq_gate_self_heals(s, rep):
    rep.section("R15: a stopped clock never leaves the sequencer's note ringing")
    _quiet(s)
    s.step_seq([0, 4, 7, 12], tempo=4); s.frame(30)
    s.set("seq_play", 0)                 # stopped WITHOUT seq_toggle_play
    s.frame(60)
    lv = [s.get("vlevel", i) for i in range(4)]
    rep.check("all voices released, seq_voice = $FF",
              not any(lv) and s.peek(SEQ_VOICE) == 0xFF, f"{lv} seq_voice={s.peek(SEQ_VOICE):#x}")


SCENARIOS = [
    r1_allocator_never_steals_a_held_voice,
    r2_diagonal_does_not_adjust,
    r3_drum_peak_is_heard,
    r4_select_restarts_rhythm,
    r5_release_starts_at_once,
    r6_backspace_after_full_entry,
    r9_clear_leaves_one_head,
    r10_key_indicator_keeps_keys_whole,
    r11_strike_visible_on_focus,
    r12_dodge_keeps_unison_apart,
    r13_15k_in_tune,
    r14_frame_budget,
    r15_seq_gate_self_heals,
    matrix_all_modes,
]
