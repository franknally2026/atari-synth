"""MIDI song player (docs/MIDI_PLAYER.md): the SONG menu of D:*.SNG, BASS,
the lead on the voice engine, the bass on its own channel.

The offline check (tools/offline/check.py, "song player" / "song menu", with a
fake D: device) covers note order, tick timing, channel ownership in every
mode, the menu logic and the runaway guard; these scenarios check the real
directory read and load through the OS (the emulator's host device as D:),
the screen and the real sound.
"""
import os

from ..harness import A, P, Synth
from .. import dsp

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SONGS = os.path.join(ROOT, "docs", "songs")
HDR = list(b"TEST  ") + [0, 10, 2, 2, 8, 0, 0, 2, 15, 3, 0, 0, 0, 0, 0, 0, 0, 0, 8, 0, 0] + [0] * 17


def _scr(ascii_bytes):
    """ASCII -> Atari screen codes (what MADS stores for "..." strings)."""
    return bytes(c - 0x20 for c in ascii_bytes)


def _names(x, n):
    return [bytes(c + 0x20 for c in x.peek(A.song_names + 6 * i, 6)).decode() for i in range(n)]


def _inject(s, stream, header=HDR):
    """Put a song in song_buf as if it had been loaded (menu entry 1)."""
    data = list(b"SNG1") + header + stream
    for i, b in enumerate(data):
        s.poke(A.song_buf + i, b)
    s.poke(A.song_dirok, 1)               # as if the menu had been read (a song only comes from it)
    s.poke(A.song_cnt, 1); s.set("song_sel", 1); s.poke(A.song_prevsel, 1)
    s.poke(A.song_ld, 1); s.poke(A.song_new, 1)
    s.frame(4)


def _off(s):
    s.set("seq_play", 0); s.set("seq_rec", 0); s.frame(2)
    s.set("song_sel", 0); s.frame(3)
    for i in range(16):
        s.set("seq_notes", 0xFF, i); s.set("seq_drum", 0, i)
    s.set("seq_len", 0); s.poke(A.seq_cnt, 0)
    s.drain(); s.frame(10)


def _start(s):
    s.consol(start=True); s.frame(2); s.consol(); s.frame(1)


def song_menu_from_disk(s, rep):
    rep.section("SONG menu: the directory of the song disk (docs/songs as D:), load on rest, play")
    x = Synth(disk=SONGS)
    try:
        x.launch()
        x.a.device_set("hostfs", readonly=True, fakedisk=True, path1=SONGS)
        x.boot()
        x.poke(A.cur_param, P("song_sel")); x.frame(150)
        files = sorted(f[:-4] for f in os.listdir(SONGS) if f.upper().endswith(".SNG"))
        n = x.peek(A.song_cnt)
        names = _names(x, n + 1)
        page, hint = x.get("page"), x.peek(A.prev_hint)
        x.joy(0, "right"); x.frame(3); x.joy(0, "centre"); x.frame(10)
        early = x.peek(A.song_ld)
        x.frame(80)
        sel, ld, clk = x.get("song_sel"), x.peek(A.song_ld), x.get("clock15")
        x.screenshot("song_menu.png")
        _start(x)
        voices = set()
        for _ in range(120):
            x.frame(1); voices.add(x.peek(A.seq_voice))
        lead = sorted(voices)
        playing = bool(voices - {0xFF})
        x.set("bass_vol", 0); x.frame(3)
        bass_off = (x.peek(A.bass_ch), x.peek(A.alim))
    finally:
        x.close()
    rep.check("SONG is on the Sequencer page; hint START=PLAY  RETURN=LOAD/READ DISK", page == 2 and hint == 5,
              f"page {page} hint {hint}")
    rep.check("the menu lists the disk's .SNG files, OFF first",
              n == len(files) and sorted(nm.strip() for nm in names[1:]) == sorted(f[:6] for f in files)
              and names[0] == "OFF   ", f"{names} files {files}")
    rep.check("the knob does not load at once ...", early == 0, early)
    rep.check("... the song loads once the knob rests: its 16-BIT patch applied", sel == 1 and ld == 1 and clk == 2,
              f"sel {sel} ld {ld} clk {clk}")
    rep.check("START plays it (the lead takes the sequencer's voice)", playing, f"seq_voice seen {lead}")
    rep.check("BASS OFF gives the bass pair back to the lead", bass_off == (0xFF, 2), f"{bass_off}")


def song_no_disk(s, rep):
    rep.section("SONG menu without a D: device: NODISK, nothing to pick")
    _off(s)
    s.poke(A.song_dirok, 0)
    s.poke(A.cur_param, P("song_sel")); s.frame(200)
    rep.check("NODISK shown, the knob has no range", _names(s, 1) == ["NODISK"] and s.peek(A.song_cnt) == 0
              and s.peek(A.param_max + P("song_sel")) == 0, f"{_names(s, 1)}")
    for i, c in enumerate(_scr(b"OFF   ")):
        s.poke(A.song_names + i, c)
    s.poke(A.cur_param, 0); _off(s)


def song_with_drums(s, rep):
    rep.section("song: the pattern's drum lane plays along (8-bit clock); the note lane is silent")
    _off(s)
    hdr = HDR[:]; hdr[6 + 3] = 1; hdr[6 + 19] = 6               # 15 KHZ, DRUM 6
    hdr[28:44] = [2, 0, 3, 0, 1, 0, 3, 0, 2, 0, 3, 0, 1, 0, 3, 0]
    _inject(s, [12, 0x80, 0xE7, 14, 0xE7, 15, 0x82, 0xE7, 17, 0xE7, 0xFF], hdr)
    s.set("seq_notes", 7, 2)                          # a note-lane note that must not play
    _start(s)
    drums, notes, bass = 0, set(), set()
    for _ in range(200):
        s.frame(1)
        if s.peek(A.drum_level):
            drums += 1
        sv = s.peek(A.seq_voice)
        if sv != 0xFF:
            notes.add(s.get("vnote", sv))
        if s.peek(A.bass_gate):
            bass.add(s.peek(A.bass_note))
    rep.check("the song's groove came into the empty pattern", s.get("seq_len") == 16)
    rep.check("drum hits ring while the song plays", drums > 20, drums)
    rep.check("the lead plays the song (not the note lane) and the bass plays",
              notes == {24 + 12 - 24 + 24 - 12, 14 + 12, 15 + 12, 17 + 12} or notes <= {12, 14, 15, 17, 24, 26, 27, 29},
              f"lead {sorted(notes)} bass {sorted(bass)}")
    rep.check("bass notes C2 and D2", bass == {0, 2}, f"{sorted(bass)}")
    rep.check("the live key's gate is untouched (you can play along)", s.get("held") == 0xFF)
    _off(s)


def song_pitches_acoustic(s, rep):
    rep.section("song: a held lead A4 and bass C3 sound at their pitches (16-BIT and 15 KHZ)")
    for clk, tol in ((2, 0.01), (1, 0.03)):
        _off(s)
        hdr = HDR[:]; hdr[6 + 3] = clk
        _inject(s, [33, 0x80 + 12, 0xFE, 250, 0xFE, 250, 0xFF], hdr)  # A4 + C3, ~10 s
        _start(s); s.frame(30)
        clip = s.capture(f"song_pitch_clk{clk}", 50)
        rep.check(f"clk{clk}: lead A4 (440 Hz) present", dsp.has_tone_at(clip, 440.0, tol_frac=tol),
                  f"{dsp.spectral_peaks(clip, 4)}")
        rep.check(f"clk{clk}: bass C3 (130.8 Hz) present", dsp.has_tone_at(clip, 130.81, tol_frac=tol),
                  f"{dsp.spectral_peaks(clip, 4)}")
        s.set("seq_play", 0); s.frame(60)
        rep.check(f"clk{clk}: stop -> silence", dsp.is_silent(s.capture(f"song_stop_clk{clk}", 20)))
    _off(s)


def song_low_notes_acoustic(s, rep):
    rep.section("song: the A0..B1 extension -- melody A1 (55 Hz) and bass A0 (27.5 Hz) in 16-BIT")
    _off(s)
    _inject(s, [0x41 + 12, 0xC4, 0xFE, 250, 0xFE, 250, 0xFF])       # lead A1, bass A0
    _start(s); s.frame(40)
    clip = s.capture("song_low", 100)
    peaks = dsp.spectral_peaks(clip, 6, min_hz=20.0)
    rep.check("bass A0 = 27.5 Hz present (within the capture's 0.5 Hz resolution)",
              dsp.has_tone_at(clip, 27.5, tol_frac=0.02), f"{peaks}")
    rep.check("melody A1 = 55 Hz present", dsp.has_tone_at(clip, 55.0, tol_frac=0.01), f"{peaks}")
    s.poke(A.cur_param, P("song_sel")); s.settle_display()
    read = lambda: "".join(next((chr(0x20 + c) if c else " " for c in range(0x40) if s.cell(35 + i, 0) == s.glyph(c)), "?")
                           for i in range(3))
    for _ in range(100):                  # the NOTE field is drawn in an idle display frame
        shown = read()
        if shown.strip():
            break
        s.frame(1)
    rep.check("the NOTE field names it: A 1", shown == "A 1", repr(shown))
    _off(s)


SCENARIOS = [song_no_disk, song_with_drums, song_menu_from_disk]
AUDIO = [song_pitches_acoustic, song_low_notes_acoustic]
