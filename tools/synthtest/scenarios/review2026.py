"""Regression scenarios for the November-2026 deep review (docs/DEEP_REVIEW_2026-11.md).

One scenario per fix, named after its item (A1..A16, B1..B5, C1..C2), so a
failure points straight at the review entry it protects. Registered LAST in
scenarios/__init__.py (after input), and every scenario puts back the params
it touches.
"""
from ..harness import A  # addresses/constants from the listing
from .. import dsp
from ..harness import PH_SUSTAIN, PH_ATTACK

SEQ_VOICE = A.seq_voice
ALIM = A.alim
UNISON = A.unison
LFO_PHASE = A.lfo_phase
LFO_OFFSET = A.lfo_offset
PORTA_CUR = A.porta_cur
GLIDE = A.porta_rate
HPF = A.hpf_cut
DRUM = A.drum_dec
DBEAT = A.drum_beat
CUR = A.cur_param
PAGE = A.page


def _quiet(s):
    """Known engine state: 8-bit NORMAL, no FX, all voices idle, gates open."""
    s.set("clock15", 0); s.poke(A.prev_clkm, 0)
    for k in ("lfod", "detune", "arp", "drum_dec", "hpf_cut", "drum_beat",
              "porta_rate", "seq_play", "seq_rec", "sustain_ped"):
        s.set(k, 0)
    s.set("wave", 0); s.set("volume", 12); s.set("atk", 0); s.set("dec", 2)
    s.set("sus", 10); s.set("rel", 1); s.set("octave", 2)
    s.set("held", 0xFF); s.set("prevheld", 0xFF); s.poke(SEQ_VOICE, 0xFF)
    s.set("lastv", 3)
    for i in range(4):
        s.set("vlevel", 0, i); s.set("vphase", 0, i)
    s.poke(LFO_PHASE, 0); s.poke(LFO_OFFSET, 0)
    s.poke(A.porta_timer, 1)            # porta_timer: boot value (earlier pokes can leave it stale)
    s.frame(3)


def _reg(s, name):
    return s.pokey()[name]


def a1_16bit_switch_keeps_pokey_control(s, rep):
    rep.section("review A1: switching CLOCK to 16-BIT never writes SKCTL/IRQEN")
    _quiet(s)
    irq0, sk0 = _reg(s, "IRQEN"), _reg(s, "SKCTL")
    with s.frozen("trigger_voices"):
        s.set("clock15", 1); s.poke(A.prev_clkm, 1); s.frame(2)      # 15 kHz, stable
        for v in range(4):                                     # all 4 voices ringing
            s.set("vnote", 20 + v, v); s.set("vlevel", 12, v)
            s.set("vphase", PH_SUSTAIN, v); s.set("vcount", 8, v)
        s.set("sustain_ped", 1)
        s.poke(CUR, 3); s.frame(4)                              # select CLOCK
        s.joy(0, "right")                                      # 15K -> 16-BIT
        seen = []                    # sample EVERY frame: the stray write lands on the
        for _ in range(12):          # switch frame and the per-frame SKCTL=$03 rewrite
            s.frame(1)               # heals it one frame later (old code: SKCTL=$AC)
            p = s.pokey()
            seen.append((p["IRQEN"], p["SKCTL"]))
            if s.get("clock15") == 2 and len(seen) > 3:
                break
        s.joy(0, "centre"); s.frame(2)
        clk = s.get("clock15")
        s.set("sustain_ped", 0)
    irq_ok = all(i == irq0 for i, _ in seen)
    sk_ok = all(k == sk0 for _, k in seen)
    rep.check("CLOCK reached 16-BIT", clk == 2, f"clock15={clk}")
    rep.check("IRQEN untouched on every frame of the switch", irq_ok, f"{irq0}: {seen}")
    rep.check("SKCTL untouched on every frame of the switch", sk_ok, f"{sk0}: {seen}")
    s.set("clock15", 0); s.frame(3); s.poke(CUR, 0); s.frame(3)


def a2_hpf_every_note_sounds(s, rep):
    rep.section("review A2: HP FILTER -> every note audible, all filtered")
    _quiet(s)
    s.poke(HPF, 8); s.frame(2)
    rep.check("HPF on -> allocator limited to voices 0-1", s.peek(ALIM) == 2,
              f"alim={s.peek(ALIM)}")
    used, audible = set(), True
    with s.frozen("read_keyboard"):
        for n in range(6):
            s.set("note_idx", 0xFF); s.frame(2)
            s.set("note_idx", n); s.frame(3)
            v = s.get("held"); used.add(v)
            if (s.chan(v + 1)[1] & 0x0F) == 0:
                audible = False
        s.set("note_idx", 0xFF)
    rep.check("notes rotate over voices 0-1 only", used == {0, 1}, f"used={sorted(used)}")
    rep.check("every HPF note is audible (none on the clock channel)", audible)
    rep.check("AUDCTL filters ch1<-ch3 AND ch2<-ch4", (s.audctl() & 0x06) == 0x06,
              hex(s.audctl()))
    s.poke(DRUM, 6); s.frame(2)
    rep.check("HPF + DRUM -> voice 0 only", s.peek(ALIM) == 1, f"alim={s.peek(ALIM)}")
    rep.check("HPF + DRUM -> ch2 filter off (ch4 is the drum)", (s.audctl() & 0x06) == 0x04,
              hex(s.audctl()))
    s.poke(DRUM, 0); s.poke(HPF, 0); s.frame(4)


def a3_a5_separate_gates(s, rep):
    rep.section("review A3/A5: live key and sequencer have separate gates")
    _quiet(s)
    with s.frozen("read_keyboard"):
        # a live note held through a playing pattern of rests must keep ringing
        s.step_seq([0, 0xFF, 0xFF, 0xFF], tempo=9)
        s.set("note_idx", 7); s.frame(40)
        live = s.get("held")
        lv = s.get("vlevel", live) if live != 0xFF else 0
        rep.check("held live note survives the pattern's rest steps",
                  live != 0xFF and lv > 0, f"held={live} level={lv}")
        s.set("note_idx", 0xFF); s.set("seq_play", 0); s.frame(4)
    # ARP on, no key: sequencer notes must sustain (not be cut every frame)
    _quiet(s)
    s.set("arp", 9); s.set("sus", 12)
    s.step_seq([0, 0xFE, 0xFE, 0xFE], tempo=0)
    s.frame(25)
    sv = s.peek(SEQ_VOICE)
    ph = s.get("vphase", sv) if sv < 4 else 0
    rep.check("ARP on: sequencer note still gated mid-tie", sv < 4 and ph != 4,
              f"seq_voice={sv} phase={ph}")
    s.set("seq_play", 0); s.set("arp", 0); s.frame(4)


def a4_drum_key_does_not_arpeggiate(s, rep):
    rep.section("review A4: drum key '1' with ARP on plays no pitched note")
    _quiet(s)
    s.set("arp", 12)
    with s.frozen("read_keyboard"):
        s.set("note_idx", 0xFD); s.frame(20)
        lv = [s.get("vlevel", v) for v in range(4)]
        s.set("note_idx", 0xFF)
    rep.check("no melody voice triggered by the drum key", max(lv) == 0, f"levels={lv}")
    s.set("arp", 0); s.frame(2)


def a6_b2_vibrato_never_wraps(s, rep):
    rep.section("review A6/B2: deep vibrato on the top note never wraps AUDF")
    _quiet(s)
    with s.frozen("trigger_voices"):
        s.set("lfod", 15); s.set("lfor", 12)
        s.hold_voice(0, note=64, level=12)
        top = s.timeline(80, voices=(0,)).audf(0)
        s.hold_voice(0, note=0, level=12)
        low = s.timeline(80, voices=(0,)).audf(0)
        s.set("lfod", 0); s.frame(2)
    rep.check("top note: AUDF stays near the note (no 8-bit wrap)", max(top) < 20,
              f"AUDF {min(top)}..{max(top)}")
    rep.check("low note: vibrato clearly present", max(low) - min(low) >= 8,
              f"swing={max(low) - min(low)}")


def a7_drum_key_display(s, rep):
    rep.section("review A7: drum key shows DRM, no stray indicator bar")
    _quiet(s)
    with s.frozen("read_keyboard"):
        s.set("note_idx", 0xFD); s.frame(4)
        drm = [s.cell(35 + i, 0) for i in range(3)]
        strip = [s.px(x, 190) for x in range(0, 320, 4)]
        s.set("note_idx", 0xFF); s.frame(4)
    want = [s.glyph(c) for c in (0x24, 0x32, 0x2D)]       # D R M
    rep.check("NOTE field reads DRM", drm == want)
    rep.check("key-indicator strip stays empty", not any(strip))


def a8_long_labels_intact(s, rep):
    rep.section("review A8: 9-letter labels keep their last letter")
    s.poke(CUR, 0); s.frame(8)
    s.set("lfod", 3); s.frame(4); s.set("lfod", 0); s.frame(4)   # force a knob redraw
    rep.check("LFO DEPTH: final H drawn (col 9, scan 110)",
              s.cell(9, 110) == s.glyph(0x28))
    s.poke(CUR, 13); s.frame(10)
    s.set("hpf_cut", 2); s.frame(4); s.set("hpf_cut", 0); s.frame(4)
    rep.check("HP FILTER: final R drawn (col 29, scan 16), focused",
              s.cell(29, 16) == s.glyph(0x32, inv=True))
    s.poke(CUR, 0); s.frame(8)


def a10_glide_ignored_in_16bit(s, rep):
    rep.section("review A10: GLIDE doesn't force mono in 16-BIT")
    _quiet(s)
    s.set("clock15", 2); s.poke(A.prev_clkm, 2); s.frame(2)
    s.poke(GLIDE, 6)
    used = set()
    with s.frozen("read_keyboard"):
        for n in range(4):
            s.set("note_idx", 0xFF); s.frame(2)
            s.set("note_idx", n); s.frame(3)
            used.add(s.get("held"))
        s.set("note_idx", 0xFF)
    rep.check("16-bit + GLIDE uses both voices", used == {0, 1}, f"used={sorted(used)}")
    s.poke(GLIDE, 0); s.set("clock15", 0); s.frame(4)


def a11_b3_unison_detune(s, rep):
    rep.section("review A11/B3: DETUNE = unison pair, base voice in tune")
    _quiet(s)
    s.set("detune", 12)
    s.frame(12)            # a preceding CLOCK change triggers a multi-frame panel redraw
    u = s.peek(UNISON)
    rep.check("DETUNE>0 -> unison flag", u == 1,
              f"unison={u} alim={s.peek(ALIM)} det={s.get('detune')} clk={s.get('clock15')}")
    with s.frozen("read_keyboard"):
        s.set("note_idx", 0); s.frame(6)
        b = s.get("held")
        base_f, part_f = s.chan(b + 1)[0], s.chan((b ^ 1) + 1)[0]
        lv = (s.get("vlevel", b), s.get("vlevel", b ^ 1))
        # every note's base voice must be exactly in tune
        tune = []
        for n in (2, 4, 5, 7):
            s.set("note_idx", 0xFF); s.frame(2)
            s.set("note_idx", n); s.frame(4)
            hv = s.get("held")
            tune.append(s.chan(hv + 1)[0] == s.peek(s.label_addr("chromatic") + 24 + n))
        s.set("note_idx", 0xFF)
    rep.check("note sounds on a voice pair", min(lv) > 0, f"levels={lv}")
    rep.check("partner is pulled flat (larger AUDF)", part_f > base_f, f"{base_f} vs {part_f}")
    rep.check("base voice of every note is in tune", all(tune), f"{tune}")
    s.set("detune", 0); s.frame(4)


def a13_preset_bank_clear_of_dos(s, rep):
    rep.section("review A13: preset bank lives above linetab, not in DOS RAM")
    bank = 0x6180
    fac = s.label_addr("preset_factory")
    rep.check("bank slot 1 holds the factory PAD patch",
              [s.peek(bank + A.NSAVE + i) for i in range(A.NSAVE)] == [s.peek(fac + A.NSAVE + i) for i in range(A.NSAVE)])


def a14_step_entry_after_realtime(s, rep):
    rep.section("review A14: step edit after a real-time take keeps the 16-step loop")
    _quiet(s)
    for i in range(16):
        s.set("seq_notes", 0xFF, i)
    s.set("seq_len", 0); s.set("seq_pos", 3); s.set("seq_timer", 1)
    s.set("seq_rec", 1); s.set("seq_play", 1)
    with s.frozen("read_keyboard"):
        s.set("note_idx", 4)
        for _ in range(60):
            s.frame(1)
            if s.get("seq_notes", 3) != 0xFF:
                break
        s.set("note_idx", 0xFF); s.frame(2)
        s.set("seq_play", 0); s.frame(2)                       # stop while armed
        s.set("note_idx", 2); s.frame(3); s.set("note_idx", 0xFF); s.frame(3)
    ln = s.get("seq_len")
    s.set("seq_rec", 0); s.frame(2)
    rep.check("loop length stays 16", ln == 16, f"seq_len={ln}")


def a18_buzz_never_silent(s, rep):
    rep.section("review A18: BUZZ dodges POKEY's silent dividers (Q-key C)")
    _quiet(s)
    with s.frozen("trigger_voices"):
        s.set("wave", 2)
        s.hold_voice(0, note=24, level=12)                     # C, AUDF 29: (29+1)%15==0
        s.frame(3)
        f_n = s.chan(1)[0]
        s.set("clock15", 1); s.poke(A.prev_clkm, 1); s.hold_voice(0, note=24, level=12); s.frame(3)
        f_15 = s.chan(1)[0]                                    # 15 kHz: 29 -> (30)%5==0
        s.set("clock15", 0); s.poke(A.prev_clkm, 0); s.frame(2)
        s.set("wave", 0)
    # (review 2 / R12: a base voice now steps SHARPER, 29 -> 28, so it can never
    # land on its unison partner, which sits flatter)
    rep.check("NORMAL: the Q-key C moved off the dead divider 29", f_n == 28, f"AUDF={f_n}")
    rep.check("15 KHZ: moved off a (AUDF+1)%5 divider", (f_15 + 1) % 5 != 0, f"AUDF={f_15}")


def b1_attack_zero_is_instant(s, rep):
    rep.section("review B1: ATTACK 0 reaches the peak on the first frame")
    _quiet(s)
    with s.frozen("trigger_voices"):
        s.set("volume", 12); s.set("sus", 12)
        s.set("vnote", 24, 0); s.set("vlevel", 0, 0)
        s.set("vphase", PH_ATTACK, 0); s.set("vcount", 1, 0); s.set("held", 0)
        lv = s.timeline(3, voices=(0,)).level(0)
    rep.check("level hits VOLUME immediately", lv[0] == 12, f"levels={lv}")


def b2_lfo_rate_independent_of_depth(s, rep):
    rep.section("review B2: LFO rate no longer slows at full depth")
    import numpy as np
    _quiet(s)
    with s.frozen("trigger_voices"):
        s.set("lfod", 15); s.set("lfor", 12)
        s.hold_voice(0, note=0, level=12)
        af = s.timeline(100, voices=(0,)).audf(0)
        s.set("lfod", 0); s.frame(2)
    m = dsp.modulation(np.arange(len(af)) / 50.0, af, rate_band=(0.3, 25.0))
    rep.check("full-depth vibrato at RATE 12 is a real vibrato (>= 4 Hz)",
              m["present"] and m["rate_hz"] >= 4.0, f"{m['rate_hz']:.2f}Hz")


def b4_glide_big_leap_and_legato(s, rep):
    rep.section("review B4: octave glide is quick, and legato (no envelope restart)")
    _quiet(s)
    s.poke(GLIDE, 1)
    with s.frozen("read_keyboard"):
        s.set("note_idx", 0); s.frame(20)
        lv_before = s.get("vlevel", 0)
        s.set("note_idx", 12)                                   # +1 octave, legato
        target = s.peek(s.label_addr("chromatic") + 36)
        n, dipped = 0, False
        for _ in range(120):
            s.frame(1); n += 1
            if s.get("vlevel", 0) < lv_before:
                dipped = True
            if s.chan(1)[0] == target:
                break
        s.set("note_idx", 0xFF)
    rep.check("octave glide at GLIDE 1 lands in < 40 frames", n < 40, f"{n} frames")
    rep.check("legato: level never dips below the held level", not dipped)
    s.poke(GLIDE, 0); s.frame(4)


def b5_rhythm_locks_to_pattern(s, rep):
    rep.section("review B5: RHYTHM fires on sequencer steps while a pattern plays")
    _quiet(s)
    s.poke(DRUM, 4); s.poke(DBEAT, 12)                           # every 4 steps
    s.poke(A.dbeat_cnt, 1)                    # dbeat_cnt: earlier scenarios leave it high
    s.step_seq([0xFF] * 16, tempo=2)
    hits, pos_at_hit, prev = 0, set(), 0
    for _ in range(260):
        s.frame(1)
        lvl = s.peek(A.drum_level)
        if lvl == 15 and prev != 15:
            hits += 1; pos_at_hit.add(s.get("seq_pos"))
        prev = lvl
    s.set("seq_play", 0); s.poke(DBEAT, 0); s.poke(DRUM, 0); s.frame(4)
    rep.check("drum hits happen", hits >= 3, f"hits={hits}")
    rep.check("hits always land on the same step phase", len({p % 4 for p in pos_at_hit}) == 1,
              f"positions={sorted(pos_at_hit)}")


def c1_shift_tab_previous_page(s, rep):
    rep.section("review C1/A9: Shift+Tab = previous page, once per press")
    s.poke(CUR, 0); s.frame(6)
    seq = [s.peek(PAGE)]
    for _ in range(3):
        s.drain(); b = s.peek(PAGE); s.a.key("TAB", shift=True)
        for _ in range(90):
            s.frame(1)
            if s.peek(PAGE) != b:
                break
        s.frame(30)
        seq.append(s.peek(PAGE))
    rep.check("Shift+Tab steps back 0->2->1->0", seq == [0, 2, 1, 0], f"seq={seq}")
    s.poke(CUR, 0); s.frame(6)


def c2_step_entry_rest_and_undo(s, rep):
    rep.section("review C2: step entry Space=rest, Backspace=delete")
    _quiet(s)
    for i in range(16):
        s.set("seq_notes", 0xFF, i)
    s.set("seq_len", 0); s.set("seq_wpos", 0); s.set("seq_rec", 1); s.set("seq_play", 0)
    s.poke(CUR, A.PG2BASE); s.frame(6)
    with s.frozen("read_keyboard"):
        s.set("note_idx", 4); s.frame(3); s.set("note_idx", 0xFF); s.frame(3)
    def tap(name):
        s.drain(); w = s.get("seq_wpos"); s.key(name)
        for _ in range(90):
            s.frame(1)
            if s.get("seq_wpos") != w:
                break
        s.frame(20)
    tap("SPACE")
    a = (s.get("seq_wpos"), s.get("seq_len"), s.get("seq_notes", 1))
    with s.frozen("read_keyboard"):
        s.set("note_idx", 7); s.frame(3); s.set("note_idx", 0xFF); s.frame(3)
    tap("BACKSPACE")
    b = (s.get("seq_wpos"), s.get("seq_len"), s.get("seq_notes", 2))
    s.set("seq_rec", 0); s.poke(CUR, 0); s.frame(6)
    rep.check("Space writes a rest and advances (wpos 2, len 2)", a == (2, 2, 0xFF), f"{a}")
    rep.check("Backspace removes the last step (wpos 2, len 2, step2 blank)",
              b == (2, 2, 0xFF), f"{b}")


SCENARIOS = [
    a2_hpf_every_note_sounds,
    a3_a5_separate_gates,
    a4_drum_key_does_not_arpeggiate,
    a6_b2_vibrato_never_wraps,
    a7_drum_key_display,
    a8_long_labels_intact,
    a10_glide_ignored_in_16bit,
    a11_b3_unison_detune,
    a13_preset_bank_clear_of_dos,
    a14_step_entry_after_realtime,
    a18_buzz_never_silent,
    b1_attack_zero_is_instant,
    b2_lfo_rate_independent_of_depth,
    b4_glide_big_leap_and_legato,
    b5_rhythm_locks_to_pattern,
    c1_shift_tab_previous_page,
    c2_step_entry_rest_and_undo,
    # last: drives CLOCK to 16-BIT with the joystick. On the OLD code that
    # frame overwrote IRQEN, which also killed the emulator's cooked-key
    # injection for the rest of the session (the '#72 artifact').
    a1_16bit_switch_keeps_pokey_control,
]
