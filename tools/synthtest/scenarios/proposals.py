"""Regression scenarios for the P1-P6 proposals (docs/DEEP_REVIEW_2026-11.md, E).

P1 GRIT waveform (replaces PURE) + silent-divider dodging (8-bit and 16-bit)
P2 non-destructive record arm + Shift+< CLEAR
P3 OCTAVE capped at +0 in the 8-bit clock modes
P5 disk presets (D:SYNTH.PRE): error path in the shared session, full
   round trip in a private emulator with the host device installed as D:
P6 colour: DLI bands, PMG focus bar, PMG sequencer playhead

Registered LAST (after review2026); every scenario puts back what it touches.
"""
from ..harness import A  # addresses/constants from the listing
import os
import shutil
import tempfile

from .. import dsp
from ..harness import Synth

CUR = A.cur_param
PAGE = A.page
SEQ_VOICE = A.seq_voice
PORTA_CUR = A.porta_cur
FLASH_MSG = A.flash_msg
PM_PREVP = A.pm_prevp
BANK = 0x6180
NSAVE = A.NSAVE
PRESET_IDX = 15
SAVED_FLASH = A.saved_flash


def _quiet(s):
    s.set("clock15", 0); s.poke(A.prev_clkm, 0)
    for k in ("lfod", "detune", "arp", "drum_dec", "hpf_cut", "drum_beat",
              "porta_rate", "seq_play", "seq_rec", "sustain_ped"):
        s.set(k, 0)
    s.set("wave", 0); s.set("volume", 12); s.set("atk", 0); s.set("dec", 2)
    s.set("sus", 10); s.set("rel", 1); s.set("octave", 2)
    s.set("held", 0xFF); s.set("prevheld", 0xFF); s.poke(SEQ_VOICE, 0xFF)
    for i in range(4):
        s.set("vlevel", 0, i); s.set("vphase", 0, i)
    s.frame(3)


def _loud(s, name, frames, tries=4):
    """capture() occasionally returns an all-silent buffer (bridge artifact);
    retry a few times before believing silence."""
    c = None
    for _ in range(tries):
        c = s.capture(name, frames)
        if dsp.rms(c) > 4e-3:
            return c
    return c


def _sel_press(s):
    """Press+release SELECT; return once read_console toggled seq_rec once."""
    before = s.get("seq_rec")
    s.consol(); s.frame(3)
    s.consol(select=True)
    for _ in range(30):
        s.frame(1)
        if s.get("seq_rec") != before:
            break
    s.consol(); s.frame(3)
    return s.get("seq_rec") != before


def _shift_key(s, name, done, frames=150):
    """Tap Shift+<name> and step frames until done() (or the limit)."""
    s.drain()
    s.a.key(name, shift=True)
    for _ in range(frames):
        s.frame(1)
        if done():
            break


# ---- P1 -------------------------------------------------------------------
def p1_grit_is_a_distinct_timbre(s, rep):
    rep.section("P1: GRIT (5-bit poly) replaces PURE and sounds different from SQUARE")
    _quiet(s)
    feats = {}
    with s.frozen("trigger_voices"):
        for wave, name in ((0, "SQUARE"), (1, "GRIT")):
            s.set("wave", wave)
            s.hold_voice(0, note=12, level=12); s.frame(4)
            if wave == 1:
                audc = s.chan(1)[1]
            c = _loud(s, f"p1_{name}", 26)
            feats[name] = (dsp.rms(c), dsp.spectral_features(c), dsp.median_pitch(c))
        s.set("wave", 0)
    rep.check("GRIT drives POKEY distortion $20 (5-bit poly)", (audc & 0xF0) == 0x20,
              f"AUDC1=${audc:02X}")
    rep.check("GRIT is audible", feats["GRIT"][0] > 0.02, f"rms={feats['GRIT'][0]:.4f}")
    sq, gr = feats["SQUARE"][1], feats["GRIT"][1]
    rep.check("GRIT spectrum differs from SQUARE (centroid or pitch)",
              abs(gr["centroid"] - sq["centroid"]) > 0.2 * sq["centroid"]
              or abs((feats["GRIT"][2] or 0) - (feats["SQUARE"][2] or 0)) > 0.1 * (feats["SQUARE"][2] or 1),
              f"centroid SQ={sq['centroid']:.0f} GR={gr['centroid']:.0f} "
              f"pitch SQ={feats['SQUARE'][2]:.0f} GR={feats['GRIT'][2]:.0f}")


def p1_grit_dodges_dead_dividers_8bit(s, rep):
    rep.section("P1: GRIT steps off (AUDF+1)%31==0 dividers in NORMAL")
    tab = s.peek(Synth.label_addr("grit_dead"), 32)
    want = [0] * 32
    for a in range(256):
        if (a + 1) % 31 == 0:
            want[a >> 3] |= 0x80 >> (a & 7)
    rep.check("grit_dead bitmap == (AUDF+1)%31==0", tab == want)
    _quiet(s)
    seen = []
    with s.frozen("trigger_voices"):
        s.set("wave", 1); s.set("porta_rate", 15)          # slow glide: holds porta_cur
        s.hold_voice(0, note=0, level=12)
        for _ in range(6):
            s.poke(PORTA_CUR, 30); s.frame(1)                # dead divider 30
            seen.append(s.chan(1)[0])
        s.set("porta_rate", 0); s.set("wave", 0)
    # (review 2: voice 0 is a base voice -> it steps SHARPER, 30 -> 29)
    rep.check("AUDF 30 is never emitted (moved to 29)", 30 not in seen and 29 in seen, f"{seen}")


def p1_poly_never_silent_16bit(s, rep):
    rep.section("P1: 16-BIT BUZZ/GRIT step off (N+7)%15 / %31 dividers (were silent)")
    _quiet(s)
    s.set("clock15", 2); s.frame(15)
    lo, hi = Synth.label_addr("chrom16_lo"), Synth.label_addr("chrom16_hi")
    res = {}
    with s.frozen("trigger_voices"):
        s.set("wave", 0); s.hold_voice(0, note=20, level=12); s.frame(4)
        s.capture("p1_warm16", 10)
        for wave, note in ((2, 3), (2, 15), (2, 27), (1, 33)):
            s.set("wave", wave); s.hold_voice(0, note=note, level=12); s.frame(4)
            base = s.peek(lo + note) | (s.peek(hi + note) << 8)
            f = s.chan(1)[0] | (s.chan(2)[0] << 8)
            c = _loud(s, f"p1_16_{wave}_{note}", 20)
            res[(wave, note)] = (base, f, dsp.rms(c))
        s.set("wave", 0)
    s.set("clock15", 0); s.frame(15)
    for (wave, note), (base, f, r) in res.items():
        m = 15 if wave == 2 else 31
        nm = "BUZZ" if wave == 2 else "GRIT"
        rep.check(f"16-BIT {nm} note {note}: divider moved off the dead one",
                  (base + 7) % m == 0 and f == base - 1, f"base={base} out={f}")  # base voice: N-1
        rep.check(f"16-BIT {nm} note {note}: audible", r > 0.02, f"rms={r:.4f}")


# ---- P2 -------------------------------------------------------------------
def p2_rearm_keeps_pattern(s, rep):
    rep.section("P2: re-arming keeps the pattern; arming while playing doesn't restart")
    _quiet(s)
    s.poke(CUR, A.PG2BASE); s.frame(4)
    s.consol(); s.frame(3); s.consol(select=True); s.frame(4); s.consol(); s.frame(4)  # prime
    s.set("seq_play", 0); s.set("seq_rec", 0)
    pat = [4, 0xFF, 7, 0xFE, 0xFD]
    for i in range(16):
        s.set("seq_notes", pat[i] if i < len(pat) else 0xFF, i)
    s.set("seq_len", 5); s.set("seq_wpos", 0)
    ok1 = _sel_press(s)
    st = ([s.get("seq_notes", i) for i in range(5)], s.get("seq_play"), s.get("seq_len"),
          s.get("seq_wpos"))
    _sel_press(s)                                    # disarm, keep playing
    rep.check("SELECT arms from stopped: pattern kept, clock runs, append after step 5",
              ok1 and st == (pat, 1, 5, 5), f"{st}")
    s.wait_count_in()                                # (arming from stopped counts in a bar)
    for _ in range(80):                              # let the loop get away from step 0
        s.frame(1)
        if s.get("seq_pos") >= 2:
            break
    pos0 = s.get("seq_pos")
    ok2 = _sel_press(s)                              # arm while PLAYING
    pos1 = s.get("seq_pos")
    rep.check("arming while playing punches in on the running loop (no restart)",
              ok2 and pos0 >= 2 and pos1 != 0 and s.get("seq_rec") == 1,
              f"pos before={pos0} after={pos1}")
    _sel_press(s)
    s.set("seq_play", 0); s.set("seq_rec", 0); s.poke(CUR, 0); s.frame(4)


def p2_clear_key(s, rep):
    rep.section("P2: Shift+< (CLEAR) wipes the pattern")
    # The bridge has no '<' key, so point hi_navkeys' key compare at J for the
    # test (same code path), then put it back. hi_navkeys = lda nav_shift (3),
    # beq (2), lda nav_base (3), cmp #$36 -> the operand is at +9.
    op = Synth.label_addr("hi_navkeys") + 9
    orig = s.peek(op)
    rep.check("CLEAR key code is '<' ($36)", orig == 0x36, f"${orig:02X}")
    _quiet(s)
    for i in range(16):
        s.set("seq_notes", (i % 12) if i % 3 == 0 else 0xFF, i)
    s.set("seq_len", 16); s.set("seq_wpos", 7)
    s.set("seq_play", 1); s.set("seq_rec", 1)
    s.poke(op, 0x01)                                  # J
    _shift_key(s, "J", lambda: s.get("seq_len") == 0, 60)
    s.poke(op, orig)
    notes = [s.get("seq_notes", i) for i in range(16)]
    rep.check("all 16 steps are rests", notes == [0xFF] * 16, f"{notes}")
    rep.check("loop length + write head reset", (s.get("seq_len"), s.get("seq_wpos")) == (0, 0),
              f"len={s.get('seq_len')} wpos={s.get('seq_wpos')}")
    rep.check("transport untouched (still playing + armed)",
              (s.get("seq_play"), s.get("seq_rec")) == (1, 1))
    s.set("seq_play", 0); s.set("seq_rec", 0); s.frame(3)


# ---- P3 -------------------------------------------------------------------
def p3_octave_capped_in_8bit(s, rep):
    rep.section("P3: OCTAVE capped at +0 in NORMAL / 15 KHZ, full range in 16-BIT")
    _quiet(s)
    got = {}
    for clk in (0, 1, 2):
        s.set("clock15", clk); s.frame(12)
        s.set("octave", 4); s.frame(3)
        got[clk] = s.get("octave")
    s.set("clock15", 0); s.frame(12)
    after = s.get("octave")
    rep.check("NORMAL: octave 4 -> 2", got[0] == 2, f"{got[0]}")
    rep.check("15 KHZ: octave 4 -> 2", got[1] == 2, f"{got[1]}")
    rep.check("16-BIT: octave 4 kept", got[2] == 4, f"{got[2]}")
    rep.check("16-BIT -> NORMAL pulls octave 4 down to 2", after == 2, f"{after}")
    lead = s.peek(BANK + 2 * NSAVE + 2)
    rep.check("factory LEAD preset stores octave 2 (was 3)", lead == 2, f"{lead}")
    s.set("octave", 2); s.frame(2)


# ---- P5 -------------------------------------------------------------------
def p5_disk_error_path(s, rep):
    rep.section("P5: disk save/load without a D: device -> ERROR, bank untouched")
    _quiet(s)
    bank0 = s.peek(BANK, 4 * NSAVE)
    pokmsk = s.peek(0x0010)
    s.poke(CUR, PRESET_IDX); s.frame(20)
    s.poke(FLASH_MSG, 0); s.poke(SAVED_FLASH, 0)
    _shift_key(s, "S", lambda: s.peek(SAVED_FLASH) > 0)
    e1 = s.peek(FLASH_MSG)
    s.frame(110); s.poke(FLASH_MSG, 0)
    _shift_key(s, "G", lambda: s.peek(SAVED_FLASH) > 0)
    e2 = s.peek(FLASH_MSG)
    s.frame(110)
    rep.check("Shift+S with no disk -> ERROR flash", e1 == 3, f"flash_msg={e1}")
    rep.check("Shift+G with no disk -> ERROR flash", e2 == 3, f"flash_msg={e2}")
    rep.check("bank unchanged", s.peek(BANK, 4 * NSAVE) == bank0)
    rep.check("POKMSK put back after SIO", s.peek(0x0010) == pokmsk, f"{s.peek(0x0010):02X}")
    s.poke(CUR, 0); s.frame(10)
    s.drain()
    rep.check("keyboard plays after the I/O", s.play("Q"))


def p5_disk_roundtrip(s, rep):
    rep.section("P5: save -> scribble -> load restores the bank (private emulator, H: as D:)")
    d = tempfile.mkdtemp(prefix="synthdisk_")
    x = Synth()
    try:
        x.launch()
        x.a.device_set("hostfs", readonly=False, fakedisk=True, path1=d)
        x.boot()
        bank0 = x.peek(BANK, 4 * NSAVE)
        pat0 = ([0, 4, 0xFE, 7, 0xFF, 12, 16, 0xFD] + [0xFF] * 8, [1, 0x80, 0, 0x82, 3, 0, 0, 0] + [0] * 8)
        for i in range(16):
            x.set("seq_notes", pat0[0][i], i); x.set("seq_drum", pat0[1][i], i)
        x.set("seq_len", 8); x.set("swing", 6)
        x.poke(CUR, PRESET_IDX); x.frame(30)
        _shift_key(x, "S", lambda: x.peek(SAVED_FLASH) > 0)
        saved = x.peek(FLASH_MSG)
        # AltirraSDL's host device joins paths with a Windows '\\' on Linux, so
        # the file can land next to the folder as "<dir>\\synth.pre". Move it in.
        stray = d + "\\synth.pre"
        if os.path.exists(stray):
            shutil.move(stray, os.path.join(d, "synth.pre"))
        files = os.listdir(d)
        data = open(os.path.join(d, files[0]), "rb").read() if files else b""
        x.frame(110)
        x.poke(BANK + 0, 3); x.poke(BANK + 1, 1); x.poke(BANK + NSAVE, 2)
        for i in range(16):
            x.set("seq_notes", 9, i); x.set("seq_drum", 2, i)
        x.set("seq_len", 16); x.set("swing", 0)
        _shift_key(x, "G", lambda: x.peek(SAVED_FLASH) > 0)
        loaded = x.peek(FLASH_MSG)
        bank1 = x.peek(BANK, 4 * NSAVE)
        pat1 = (x.peek(A.seq_notes, 16), x.peek(A.seq_drum, 16), x.get("seq_len"), x.get("swing"))
        cur = (x.get("wave"), x.get("volume"))
    finally:
        x.close()
        shutil.rmtree(d, ignore_errors=True)
    rep.check("save -> WROTE", saved == 1, f"flash_msg={saved}")
    want = b"SYN3" + bytes(bank0) + bytes([8, 6]) + bytes(pat0[0]) + bytes(pat0[1])
    rep.check("file = 'SYN3' + the 84-byte bank + length, SWING, 16 notes, 16 drum-lane bytes (122 bytes)",
              data == want, f"{len(data)} bytes {data[:4]!r}")
    rep.check("load -> READ", loaded == 2, f"flash_msg={loaded}")
    rep.check("bank restored from disk", bank1 == bank0)
    rep.check("pattern, loop length and SWING restored from disk", pat1 == (pat0[0], pat0[1], 8, 6), f"{pat1}")
    rep.check("selected slot applied live", cur == (bank0[0], bank0[1]), f"{cur}")


# ---- P6 -------------------------------------------------------------------
def p6_colour_bands_and_players(s, rep):
    rep.section("P6: DLI colour bands + PMG focus bar + sequencer playhead")
    _quiet(s)
    dl = Synth.label_addr("dlist")
    body = s.peek(dl, 3 + 3 + 101 + 3 + 89)
    # line 0 = LMS at offset 3 (3 bytes), lines 1..101 at 6.., LMS line 102 at 107
    # (which lines carry a DLI is checked by features F14)
    l123 = body[110 + 20]
    rep.check("DLI on scanline 123 (hint strip / keyboard colours)", l123 == 0x8F, f"{l123:02X}")
    rep.check("player DMA on (SDMCTL $3A), players over playfield",
              s.peek(0x022F) == 0x3A and s.peek(0x026F) == 1,
              f"SDMCTL=${s.peek(0x022F):02X} GPRIOR={s.peek(0x026F)}")
    # focus bar under LFO DEPTH (param 5: col 1, scan 110, 9 chars)
    s.poke(CUR, 5); s.frame(15)
    pm = s.a.pmg()
    pp0 = 0x6C00                                     # PM_P0 (PMG + $400)
    row = 110 + 32
    g0, g1 = s.peek(pp0 + row), s.peek(pp0 + 0x100 + row)
    rep.check("focus bar x = label column (48 + col*4)",
              int(pm["hposp"][0].lstrip("$"), 16) == 52 and int(pm["hposp"][1].lstrip("$"), 16) == 84,
              f"{pm['hposp']}")
    rep.check("focus bar width = 9 cells (P0 $FF + P1 $80)", (g0, g1) == (0xFF, 0x80),
              f"{g0:02X} {g1:02X}")
    s.poke(CUR, 1); s.frame(15)                        # VOLUME: 6 cells, old rows erased
    row1 = 36 + 32
    rep.check("moving focus redraws the bar (VOLUME = 6 cells) and erases the old one",
              s.peek(pp0 + row1) == 0xFC and s.peek(pp0 + row) == 0 and s.peek(pp0 + 0x100 + row) == 0,
              f"{s.peek(pp0 + row1):02X}")
    # playhead follows seq_pos on the sequencer page while playing
    s.poke(CUR, A.PG2BASE)
    for _ in range(30):
        s.frame(1)
        if s.peek(PAGE) == 2:
            break
    s.step_seq([4, 5, 7, 9, 11, 12, 14, 16], tempo=9)
    ok = True
    samples = []
    for _ in range(40):
        s.frame(1)
        pos = s.get("seq_pos")
        h = int(s.a.pmg()["hposp"][2].lstrip("$"), 16)
        samples.append((pos, h))
    # HPOS is written at the top of the loop, seq_pos later in the same pass ->
    # the bar may trail by one step; accept pos or pos-1. Entering the page
    # starts a multi-frame redraw, so skip the frames before the first pass.
    live = [(p, h) for i, (p, h) in enumerate(samples)
            if any(hh for _, hh in samples[:i + 1])]
    ok = len(live) >= 20 and all(h in (64 + p * 8, 64 + ((p - 1) % 8) * 8) for p, h in live)
    rep.check("playhead x tracks the playing step", ok, f"{samples[:6]}")
    s.set("seq_play", 0); s.frame(3)
    h = int(s.a.pmg()["hposp"][2].lstrip("$"), 16)
    rep.check("playhead hidden when stopped", h == 0, f"{h}")
    s.poke(CUR, 0); s.frame(15)
    rep.check("focus bar follows to page 0", s.peek(PM_PREVP) == 0, f"{s.peek(PM_PREVP)}")


SCENARIOS = [
    p1_grit_is_a_distinct_timbre,
    p1_grit_dodges_dead_dividers_8bit,
    p1_poly_never_silent_16bit,
    p2_rearm_keeps_pattern,
    p2_clear_key,
    p3_octave_capped_in_8bit,
    p5_disk_error_path,
    p6_colour_bands_and_players,
    p5_disk_roundtrip,
]
