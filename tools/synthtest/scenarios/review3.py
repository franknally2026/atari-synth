"""Regression scenarios for the third deep review (docs/DEEP_REVIEW_2026-11c.md).

T1 re-boots the emulator, so these run LAST and start from a true boot state.
"""
from ..harness import A  # addresses/constants from the listing
import math

from ..harness import Synth
from .. import notes
from .review2 import _quiet, SEQ_VOICE, CUR

DRUM_LEVEL = A.drum_level
HELD = A.held_voice
MASTER = 1773447.0          # PAL POKEY clock, Hz
C2 = 65.406391325


def _console(s, **kw):
    s.consol(**kw); s.frame(3); s.consol(); s.frame(3)


def t1_boot_state_and_step_entry_from_boot(s, rep):
    rep.section("T1: fresh boot defaults; step entry from boot grows the loop (real console keys)")
    s.boot()                                    # true boot state, nothing poked
    want = {"wave": 0, "volume": 10, "octave": 2, "clock15": 0, "lfor": 8, "lfod": 0,
            "atk": 0, "dec": 2, "sus": 8, "rel": 3, "arp": 0, "arp_mode": 0, "detune": 0,
            "hpf_cut": 0, "porta_rate": 0, "preset": 0, "tempo": 8, "drum_dec": 0,
            "drum_beat": 0, "seq_play": 0, "seq_rec": 0, "seq_len": 0, "seq_wpos": 0,
            "held": 0xFF, "note_idx": 0xFF}
    got = {k: s.get(k) for k in want}
    diff = {k: (got[k], v) for k, v in want.items() if got[k] != v}
    rep.check("boot defaults (params, transport, empty loop length 0)", not diff, f"(got, want) {diff}")
    rep.check("pattern is 16 rests", s.peek(A.seq_notes, 16) == [0xFF] * 16)
    rep.check("sequencer gate free", s.peek(SEQ_VOICE) == 0xFF)
    _console(s, select=True)                    # arm -> real-time (clock runs)
    _console(s, start=True)                     # stop while armed -> step entry
    rep.check("SELECT then START = step entry (armed, stopped)",
              (s.get("seq_rec"), s.get("seq_play")) == (1, 0),
              f"rec={s.get('seq_rec')} play={s.get('seq_play')}")
    for k in "QWE":
        s.play(k)
    s.drain()
    st = (s.get("seq_len"), s.get("seq_wpos"), s.peek(A.seq_notes, 4))
    rep.check("3 notes entered on a fresh boot -> a 3-step loop", st == (3, 3, [0, 2, 4, 0xFF]), f"{st}")
    for _ in range(4):                          # one more Backspace than there are steps
        before = s.get("seq_len")
        s.drain(); s.key("BACKSPACE")
        for _ in range(80):                     # (the bridge delivers keys late)
            s.frame(1)
            if before and s.get("seq_len") != before:
                break
    st = (s.get("seq_len"), s.get("seq_wpos"), s.peek(A.seq_notes, 3))
    rep.check("Backspace down to (and on) an empty pattern leaves length 0",
              st == (0, 0, [0xFF] * 3), f"{st}")
    _console(s, select=True)
    s.set("seq_rec", 0); s.set("seq_play", 0); s.frame(3)


def t2_note_leaves_a_channel_the_filter_takes(s, rep):
    rep.section("T2: switching HP FILTER on under a held note moves it to a free voice")
    for lastv, name in ((1, "voice 2 / channel 3"), (2, "voice 3 / channel 4")):
        _quiet(s)
        s.set("lastv", lastv)
        with s.held_key(4):
            v0 = s.peek(HELD)
            s.set("hpf_cut", 8); s.frame(8)
            v1 = s.peek(HELD)
            lv = [s.get("vlevel", i) for i in range(4)]
            p = s.pokey()
            rep.check(f"{name}: the note started there", v0 == lastv + 1, f"held_voice={v0}")
            rep.check(f"{name}: re-struck on a filtered voice (0/1)", v1 in (0, 1) and lv[v1] > 0,
                      f"held_voice={v1} levels={lv}")
            rep.check(f"{name}: voices 2/3 stopped", lv[2] == 0 and lv[3] == 0, f"levels={lv}")
            rep.check(f"{name}: audible on its channel", p[f"AUDC{v1 + 1}"] & 15 > 0,
                      f"AUDC{v1 + 1}={p[f'AUDC{v1 + 1}']:#x}")
            rep.check(f"{name}: both filter clocks = cutoff, silent",
                      (p["AUDF3"], p["AUDF4"], p["AUDC3"], p["AUDC4"]) == (32, 32, 0xA0, 0xA0),
                      f"AUDF3/4={p['AUDF3']}/{p['AUDF4']} AUDC3/4={p['AUDC3']:#x}/{p['AUDC4']:#x}")
        s.set("hpf_cut", 0); s.frame(4)
    _quiet(s)


def t3_note_leaves_the_drum_channel(s, rep):
    rep.section("T3: switching DRUM on under a note on channel 4 moves it off the drum channel")
    _quiet(s)
    s.set("lastv", 2)
    with s.held_key(4):
        v0 = s.peek(HELD)
        s.set("drum_dec", 8); s.frame(8)
        v1 = s.peek(HELD)
        lv = [s.get("vlevel", i) for i in range(4)]
        rep.check("live note moved from voice 3 to a free voice", v0 == 3 and v1 in (0, 1, 2) and lv[v1] > 0,
                  f"held_voice {v0}->{v1} levels={lv}")
        rep.check("voice 3 stopped (channel 4 is the drum's)", lv[3] == 0, f"levels={lv}")
    s.set("drum_dec", 0); s.frame(4)
    # the sequencer's note is handed back too (its next step takes a free voice)
    _quiet(s)
    s.set("lastv", 2); s.step_seq([4, 0xFE, 0xFE, 0xFE] * 4, tempo=0); s.frame(6)
    sv0 = s.peek(SEQ_VOICE)
    s.set("drum_dec", 8); s.frame(3)
    sv1, lv3 = s.peek(SEQ_VOICE), s.get("vlevel", 3)
    rep.check("sequencer note on voice 3 is released when DRUM takes channel 4",
              sv0 == 3 and sv1 == 0xFF and lv3 == 0, f"seq_voice {sv0}->{sv1:#x} level3={lv3}")
    s.set("seq_play", 0); s.set("drum_dec", 0)
    _quiet(s)


def t4_one_writer_per_channel(s, rep):
    rep.section("T4: a ringing drum hit is the only writer of channel 4")
    _quiet(s)
    s.set("drum_dec", 15); s.frame(3)
    with s.frozen("read_keyboard"):
        s.set("note_idx", 0xFD); s.frame(3)     # live drum hit, level 15 held 15 frames
        ringing = s.peek(DRUM_LEVEL)
        a0 = s.pokey()["AUDC4"]
        # With drum_tick frozen nothing rewrites AUDC4 after update_sound, so the
        # register shows whether the voice loop touched it. It used to write 0
        # (voice 3 idle) every frame just before the drum wrote its level: the
        # drum dropped out for ~90 cycles 50 times a second.
        with s.frozen("drum_tick"):
            s.frame(2)
            a1 = s.pokey()["AUDC4"]
        s.set("note_idx", 0xFF)
    rep.check("drum ringing at full level", ringing == 15 and a0 & 15 == 15, f"level={ringing} AUDC4={a0:#x}")
    rep.check("the voice loop leaves channel 4 alone while the drum rings", a1 == a0, f"AUDC4 {a0:#x}->{a1:#x}")
    s.frame(2)
    s.set("drum_dec", 0); s.frame(1)            # DRUM switched off mid-hit
    a2 = s.pokey()["AUDC4"]
    rep.check("DRUM switched off mid-hit silences channel 4 in the same frame",
              a2 & 15 == 0 and s.peek(DRUM_LEVEL) == 0, f"AUDC4={a2:#x}")
    _quiet(s)


def t5_playhead_past_a_short_loop_wraps(s, rep):
    rep.section("T5: a play head left past the loop end wraps (never walks through page 6)")
    _quiet(s)
    s.step_seq([0, 4, 7, 12], tempo=15)
    s.set("seq_pos", 9); s.set("seq_timer", 1)
    seen = []
    for _ in range(40):
        s.frame(1); seen.append(s.get("seq_pos"))
    s.set("seq_play", 0); s.frame(2)
    rep.check("head returns inside the 4-step loop within one step", max(seen[6:]) < 4, f"{seen}")
    _quiet(s)


def t6_overrun_costs_no_tick(s, rep):
    rep.section("T6: a pass that overruns the frame does not also waste the next frame")
    _quiet(s)
    lp = Synth.label_addr("loop")
    ud = Synth.label_addr("update_display")
    # find the main loop's `jsr update_display` and detour it through a delay
    # (~1.3 frames) parked in the unused cassette buffer
    code = s.peek(lp, 160)                           # (the loop grows: search well past it)
    at = next(i for i in range(len(code) - 2)
              if code[i] == 0x20 and code[i + 1] == (ud & 0xFF) and code[i + 2] == (ud >> 8))
    stub = [0xA0, 24, 0xA2, 0x00, 0xCA, 0xD0, 0xFD, 0x88, 0xD0, 0xF8, 0x4C, ud & 0xFF, ud >> 8]
    for i, b in enumerate(stub):
        s.poke(0x0480 + i, b)
    s.set("lfor", 0); s.set("lfod", 1); s.frame(3)       # lfo_phase += 1 per pass
    try:
        s.poke(lp + at + 1, 0x80); s.poke(lp + at + 2, 0x04)
        s.frame(10)
        p0 = s.peek(A.lfo_phase)
        s.frame(200)
        passes = (s.peek(A.lfo_phase) - p0) & 0xFF
    finally:
        s.poke(lp + at + 1, ud & 0xFF); s.poke(lp + at + 2, ud >> 8)
    s.set("lfod", 0); s.frame(5)
    # waiting for "the next tick" after every overrun gave exactly 100 passes
    rep.check("the detour really overruns the frame (fewer than 195 passes in 200 frames)",
              passes < 195, f"{passes} passes")
    rep.check("overrunning passes run back to back (> 115 passes in 200 frames)", passes > 115,
              f"{passes} passes")
    _quiet(s)


def _asm_table(name):
    return list(notes._parse_byte_table(name))


def t7_tables_match_the_hardware_rules(s, rep):
    rep.section("T7: pitch tables vs equal temperament; dead-divider bitmaps vs the poly period rule")
    cents = lambda f, t: 1200 * math.log2(f / t)
    # every entry must be (within 4 cents of) the best divider the register allows
    for name, base, fn in (("chromatic", C2 * 4, lambda n: MASTER / 28 / 2 / (n + 1)),
                           ("chrom15", C2, lambda n: MASTER / 114 / 2 / (n + 1))):
        tab, bad = _asm_table(name), []
        for i, v in enumerate(tab):
            t = base * 2 ** (i / 12)
            best = min(abs(cents(fn(n), t)) for n in range(256))
            if abs(cents(fn(v), t)) > best + 4:
                bad.append((i, v))
        rep.check(f"{name}: 65 entries, each the best available divider", len(tab) == 65 and not bad, f"{bad}")
    lo, hi = _asm_table("chrom16_lo"), _asm_table("chrom16_hi")
    err = [abs(cents(MASTER / 2 / ((l | (h << 8)) + 7), C2 * 2 ** (i / 12))) for i, (l, h) in enumerate(zip(lo, hi))]
    rep.check("chrom16: every note within 3 cents of equal temperament", len(err) == 65 and max(err) < 3,
              f"max {max(err):.2f}c")
    for name, rule in (("buzz_dead_n", lambda a: (a + 1) % 15 == 0),
                       ("buzz_dead_15", lambda a: (a + 1) % 5 == 0),
                       ("grit_dead", lambda a: (a + 1) % 31 == 0)):
        bm = s.peek(Synth.label_addr(name), 32)
        bad = [a for a in range(256) if bool(bm[a >> 3] & (0x80 >> (a & 7))) != rule(a)]
        rep.check(f"{name}: bitmap == period rule for all 256 dividers", not bad, f"{bad[:8]}")


def t8_decay_rate_is_timed(s, rep):
    rep.section("T8: DECAY n drops one level every n+1 frames down to SUSTAIN")
    for dec in (0, 3):
        _quiet(s)
        s.set("volume", 12); s.set("sus", 6); s.set("dec", dec); s.set("atk", 0); s.frame(2)
        s.set("lastv", 3)
        with s.frozen("read_keyboard"):
            s.set("note_idx", 0xFF); s.frame(2)
            s.set("note_idx", 4)
            lv = []
            for _ in range(60):
                s.frame(1); lv.append(s.get("vlevel", 0))
            s.set("note_idx", 0xFF)
        first = {l: lv.index(l) for l in range(12, 5, -1) if l in lv}
        gaps = [first[l - 1] - first[l] for l in range(12, 6, -1) if l in first and l - 1 in first]
        rep.check(f"DECAY {dec}: 12 -> 6 in steps of {dec + 1} frame(s), then holds",
                  gaps == [dec + 1] * 6 and lv[-1] == 6, f"gaps={gaps} end={lv[-1]}")
    _quiet(s)


SCENARIOS = [t1_boot_state_and_step_entry_from_boot,
             t2_note_leaves_a_channel_the_filter_takes,
             t3_note_leaves_the_drum_channel,
             t4_one_writer_per_channel,
             t5_playhead_past_a_short_loop_wraps,
             t6_overrun_costs_no_tick,
             t7_tables_match_the_hardware_rules,
             t8_decay_rate_is_timed]
