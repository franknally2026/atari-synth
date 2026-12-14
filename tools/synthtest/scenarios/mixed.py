"""MIXED clock mode: one 16-bit melody voice on channels 1+2 (AUDCTL $50,
in tune like 16-BIT) plus the drum on channel 4; channel 3 idle, no bass.
HP FILTER and GLIDE are inert (struck through), DRUM / RHYTHM are not."""
from ..harness import A, P
from .. import dsp

CUR = A.cur_param


def _row_byte(s, param, row=3):
    """Framebuffer byte at the middle row of a param's label (first label byte)."""
    x = s.peek(A.p_lblcol + param) * 8
    return s.peek(s.fb_addr(x, s.peek(A.p_scan + param) + row))


def mixed_strike(s, rep):
    rep.section("MIXED: GLIDE / HP FILTER struck through, DRUM / RHYTHM live")
    s.set("clock15", 3); s.poke(CUR, P("porta_rate")); s.settle_display()     # GLIDE focused
    struck = s.peek(s.fb_addr(16, 39)); top = s.peek(s.fb_addr(16, 36))
    rep.check("GLIDE struck through in MIXED", struck == 0x00 and top == 0xFF, f"{struck:#x}/{top:#x}")
    s.poke(CUR, P("clock15")); s.settle_display()
    col, scan = s.peek(A.p_knobcx + 3) // 8, s.peek(A.p_scan + 3)
    name = "".join(next((chr(0x20 + c) for c in range(0x40) if s.cell(col + i, scan) == s.glyph(c)), "?")
                   for i in range(6))
    rep.check("CLOCK shows MIXED", name == "MIXED ", repr(name))
    s.poke(CUR, P("tempo")); s.settle_display()
    drum_mixed = _row_byte(s, P("drum_dec"))
    s.set("clock15", 2); s.frame(4); s.poke(A.seq_dirty, 1); s.settle_display()
    drum_16 = _row_byte(s, P("drum_dec"))
    rep.check("DRUM not struck in MIXED (it is in 16-BIT)", drum_mixed != 0xFF and drum_16 == 0xFF,
              f"MIXED {drum_mixed:#x} 16-BIT {drum_16:#x}")
    s.set("clock15", 0); s.poke(A.prev_clkm, 0); s.poke(CUR, 0); s.settle_display()


def mixed_sound(s, rep):
    rep.section("MIXED: a held A4 is in tune on the 16-bit pair while the drum plays on channel 4")
    s.set("clock15", 3); s.set("drum_dec", 6); s.set("drum_beat", 12); s.set("volume", 12)
    s.set("lfod", 0); s.set("sus", 12); s.frame(4)
    with s.held_key(9):                                   # Y = A, OCTAVE +0 -> A4 in 16-bit
        s.frame(20)
        clip = s.capture("mixed_a4_drums", 150)
        hits = 0
        for _ in range(100):
            s.frame(1)
            p = s.pokey()
            hits += (p["AUDC4"] & 15) > 0
            assert (p["AUDC3"] & 15) == 0, "channel 3 sounded in MIXED"
        audctl = s.audctl()
    rep.check("AUDCTL = $50 (ch1+2 joined on 1.79 MHz; ch3/4 8-bit)", audctl == 0x50, f"{audctl:#x}")
    rep.check("melody A4 = 440 Hz (16-bit tuning)", dsp.has_tone_at(clip, 440.0, tol_frac=0.003),
              f"{dsp.spectral_peaks(clip, 4)}")
    rep.check("the drum sounds on channel 4 (RHYTHM)", hits > 10, f"{hits} frames")
    s.set("drum_beat", 0); s.set("drum_dec", 0); s.set("clock15", 0); s.poke(A.prev_clkm, 0); s.frame(10)


SCENARIOS = [mixed_strike]
AUDIO = [mixed_sound]
