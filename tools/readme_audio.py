"""Record the README sound demos (docs/media/*.mp4: screen + sound).

    python3 -m tools.readme_audio            # all demos
    python3 -m tools.readme_audio beat pad   # only demos whose name matches

Boots the test build under headless AltirraSDL through the synthtest harness,
plays each demo through the real engine (notes go in through note_idx with
read_keyboard frozen, exactly like a held key), records the emulator's POKEY
output with AUDIO_RECORD and grabs a screenshot every other frame. ffmpeg
then muxes the frames (25 fps, scaled 2x nearest-neighbour) and the audio
(loudness-normalised, AAC) into an H.264 mp4.
"""
import glob
import os
import shutil
import subprocess
import sys

from tools.synthtest.harness import Synth, A, P, SHOTS
from tools.readme_shots import quiet, goto, load_preset, load_riff, pick_song, SONGS

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, "..", "docs", "media"))
TMP = os.path.join(SHOTS, "_media")

C, D, E, F, G, A_, B = 0, 2, 4, 5, 7, 9, 11      # semitones from the Q key (C)


class Take:
    """Step frames one at a time, grabbing every other one as a video frame."""

    def __init__(self, s, name):
        self.s, self.name, self.n, self.k = s, name, 0, 0
        self.dir = os.path.join(TMP, name)
        shutil.rmtree(self.dir, ignore_errors=True)
        os.makedirs(self.dir)

    def run(self, frames):
        for _ in range(frames):
            self.s.frame(1)
            self.n += 1
            if self.n % 2 == 0:
                self.s.a.screenshot(os.path.join(self.dir, f"f{self.k:05d}.png"))
                self.k += 1

    def note(self, semi, on, off=4):
        """Hold a key for `on` frames, then lift it for `off` frames."""
        self.s.set("note_idx", semi); self.run(on)
        if off:
            self.s.set("note_idx", 0xFF); self.run(off)


def record(s, name, body, tail=40):
    """Run body(take) under the audio recorder and write docs/media/<name>.mp4."""
    take = Take(s, name)
    s.set("seq_play", 0); s.set("seq_rec", 0)
    s.set("prevheld", 0xFF); s.set("held", 0xFF)
    with s.frozen("read_keyboard"):
        s.set("note_idx", 0xFF); s.frame(2)
        with s.recording("_media_" + name) as wav:
            body(take)
            s.set("note_idx", 0xFF)
            take.run(tail)
    s.frame(2)
    os.makedirs(OUT, exist_ok=True)
    out = os.path.join(OUT, name + ".mp4")
    subprocess.run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-framerate", "25", "-i", os.path.join(take.dir, "f%05d.png"),
        "-i", wav,
        "-vf", "scale=iw*2:ih*2:flags=neighbor,format=yuv420p",
        "-af", "loudnorm=I=-16:TP=-1.5:LRA=11",
        "-c:v", "libx264", "-preset", "slow", "-crf", "20", "-tune", "animation",
        "-c:a", "aac", "-b:a", "128k", "-ar", "44100",
        "-shortest", "-movflags", "+faststart", out], check=True)
    print("wrote", os.path.relpath(out), f"({take.k / 25:.1f} s)")
    quiet(s)


# -- demos ------------------------------------------------------------------

def demo_pad(s):
    """PAD preset: chords built note by note under the sustain pedal (OPTION)."""
    quiet(s); load_preset(s, 1); s.set("clock15", 1); goto(s, "atk")

    def body(t):
        for chord in ((C, E, G), (A_, C + 12, E + 12), (F, A_, C + 12), (G, B, D + 12)):
            s.consol(option=True)
            for n in chord:
                t.note(n, 10, 2)
            t.run(70)
            s.consol(); t.run(6)
    record(s, "01_pad_chords", body, tail=80)
    load_preset(s, 0)


def demo_lead(s):
    """LEAD preset (HP FILTER off): glide and vibrato on a melody."""
    # HP FILTER off: in the emulator the filter adds a steady tone at twice
    # its clock (646 Hz in NORMAL), which buries the line. To be checked on
    # real hardware. 15 KHZ clock, one octave below the keyboard default.
    quiet(s); load_preset(s, 2); s.set("hpf_cut", 0); s.set("clock15", 1)
    goto(s, "porta_rate")
    line = [(E, 14), (G, 14), (A_, 28), (G, 14), (E, 14), (D, 28), (E, 14), (G, 14),
            (C + 12, 28), (B, 14), (G, 14), (A_, 56)]

    def body(t):
        for n, ln in line:
            t.note(n, ln, 0)          # legato: no gap, so GLIDE slides between notes
    record(s, "02_lead_glide", body, tail=60)
    load_preset(s, 0)


def demo_arp(s):
    """ARP preset: hold a root and the arpeggiator plays the chord; all 4 modes."""
    quiet(s); load_preset(s, 3); s.set("clock15", 1); goto(s, "arp_mode")

    def body(t):
        for mode, root in ((0, C), (1, F), (2, A_), (3, G)):
            s.set("arp_mode", mode)
            t.note(root, 90, 4)
    record(s, "03_arpeggiator", body, tail=40)
    load_preset(s, 0)


def demo_waves(s):
    """The four POKEY waveforms on the same phrase: SQUARE, GRIT, BUZZ, NOISE."""
    quiet(s); s.set("clock15", 1); goto(s, "wave")
    s.set("dec", 4); s.set("sus", 6); s.set("rel", 4)

    def body(t):
        for w in range(4):
            s.set("wave", w); t.run(6)
            for n in (C, E, G, C + 12, G, E):
                t.note(n, 9, 3)
            t.run(14)
    record(s, "04_waveforms", body, tail=30)
    s.set("wave", 0); s.set("dec", 2); s.set("sus", 8); s.set("rel", 3); s.set("clock15", 0)


def demo_detune(s):
    """16-BIT clock: a held note, dry, then with unison DETUNE (beating chorus)."""
    quiet(s)
    s.set("clock15", 2); s.set("octave", 1); s.set("lfod", 0)
    s.set("atk", 2); s.set("sus", 12); s.set("rel", 8)
    goto(s, "detune")

    def body(t):
        for det in (0, 6, 12):
            s.set("detune", det); t.run(4)
            t.note(C, 90, 6)
            t.note(G, 60, 10)
    record(s, "05_detune_16bit", body, tail=50)
    s.set("detune", 0); s.set("clock15", 0); s.set("octave", 2)
    s.set("atk", 0); s.set("sus", 8); s.set("rel", 3)
    s.settle_display()


def demo_beat(s):
    """The sequencer: a riff with kick / snare / hat, accents, then swing, then
    transposed (as X + a piano key would)."""
    quiet(s)
    s.set("drum_dec", 8); s.set("swing", 0); s.set("tempo", 9)   # 120 BPM
    s.set("dec", 3); s.set("sus", 6); s.set("rel", 2)
    load_riff(s)
    goto(s, "tempo")
    bar = 6 * 16 + 4       # ~frames per 16 steps at 120 BPM (6.25 a step)

    def body(t):
        s.set("seq_pos", 0); s.fire_step(); s.set("seq_play", 1)
        t.run(2 * bar)
        s.set("swing", 10); t.run(2 * bar)
        s.poke(A.seq_xpose, 5); t.run(bar)
        s.poke(A.seq_xpose, 7); t.run(bar)
        s.poke(A.seq_xpose, 0); t.run(bar)
        s.set("seq_play", 0)
    record(s, "06_sequencer_beat", body, tail=30)
    s.set("swing", 0); s.set("dec", 2); s.set("sus", 8); s.set("rel", 3)


# -- the song player (src/song.asm) -------------------------------------------

def song_frames(s):
    """Frames one pass of the loaded song lasts, from its stream and tempo events."""
    a = A.song_buf + 4 + 44
    bpm = lambda i: s.peek(A.bpm_tab + i)
    tempo, ticks_f, t = s.get("tempo"), 0.0, 0
    while True:
        b = s.peek(a); a += 1
        if b == 0xC3:
            tempo = s.peek(a); a += 1
        elif 0xE0 <= b <= 0xFD:
            ticks_f += (b - 0xDF) * 750 / bpm(tempo) / 4
        elif b == 0xFE:
            ticks_f += s.peek(a) * 750 / bpm(tempo) / 4; a += 1
        elif b == 0xFF:
            return int(ticks_f) + 2


def start_stop(s, t):
    s.consol(start=True); t.run(2); s.consol(); t.run(1)


def song_take(s, song, name, body, tail=60):
    quiet(s)
    pick_song(s, song)

    def run(t):
        start_stop(s, t)
        body(t)
        start_stop(s, t)
    record(s, name, run, tail=tail)
    s.set("song_sel", 0); s.frame(4)
    for i in range(16):
        s.set("seq_drum", 0, i)
    s.set("seq_len", 0)
    load_preset(s, 0)


def song_king(s):
    """Grieg, In the Hall of the Mountain King: the whole piece, accelerando."""
    song_take(s, "KING", "07_song_mountain_king", lambda t: t.run(song_frames(s)))


def song_bach(s):
    """Bach, Toccata in D minor: the opening, on the organ patch."""
    song_take(s, "TOCCAT", "08_song_toccata", lambda t: t.run(song_frames(s)), tail=90)


def song_knobs(s):
    """Vivaldi's Spring playing while the knobs are turned: every change acts
    on the lead at once (the bass keeps its own sound)."""
    def turn(t, param, value, frames):
        s.poke(A.cur_param, P(param)); t.run(4)
        s.set(param, value); t.run(frames)

    def body(t):
        t.run(220)                                   # as written
        turn(t, "wave", 2, 200)                      # BUZZ
        turn(t, "lfod", 6, 200)                      # vibrato
        turn(t, "wave", 1, 150)                      # GRIT
        turn(t, "pitch_env", 6, 200)                 # zap at each note
        turn(t, "wave", 0, 10); turn(t, "pitch_env", 0, 10)
        turn(t, "rel", 8, 220)                       # long release: the notes smear
        turn(t, "octave", 3, 200)                    # lead up an octave (the written pitch)
        turn(t, "bass_vol", 0, 160)                  # bass off: the lead alone
        turn(t, "bass_vol", 12, 10); turn(t, "tempo", 15, 200)   # 200 BPM
    song_take(s, "SPRING", "09_song_experiment", body)


def song_king_mixed(s):
    """The Mountain King in MIXED: the same in-tune 16-bit melody, with the
    song's drum groove instead of the bass."""
    def body(t):
        s.set("clock15", 3); t.run(2000)
    song_take(s, "KING", "11_song_king_mixed", body, tail=40)
    s.set("clock15", 0); s.poke(A.prev_clkm, 0); s.frame(4)


MEDLEY = [("AIR", 800), ("TURCA", 700), ("NACHT", 700), ("NOCTUR", 900), ("WINTER", 800)]


def song_medley(s):
    """About 15 s of each of the newer demo songs, recorded one by one (the disk
    pause while a song loads stays out of the video), then joined."""
    parts = []
    for song, frames in MEDLEY:
        song_take(s, song, f"_medley_{song}", lambda t, f=frames: t.run(f), tail=30)
        parts.append(os.path.join(OUT, f"_medley_{song}.mp4"))
    lst = os.path.join(TMP, "medley.txt")
    os.makedirs(TMP, exist_ok=True)
    with open(lst, "w") as f:
        f.writelines(f"file '{p}'\n" for p in parts)
    out = os.path.join(OUT, "10_song_medley.mp4")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", lst,
                    "-c", "copy", "-movflags", "+faststart", out], check=True)
    for p in parts:
        os.remove(p)
    print("wrote", os.path.relpath(out))


DEMOS = [demo_pad, demo_lead, demo_arp, demo_waves, demo_detune, demo_beat,
         song_king, song_bach, song_knobs, song_medley, song_king_mixed]



def main(argv):
    want = argv[1:]
    with Synth(disk=SONGS) as s:
        if not s.audio_available():
            sys.exit("this AltirraSDL build has no AUDIO_RECORD")
        for d in DEMOS:
            if not want or any(w in d.__name__ for w in want):
                d(s)
    shutil.rmtree(TMP, ignore_errors=True)
    for f in glob.glob(os.path.join(SHOTS, "audio", "_media_*.wav")):
        os.remove(f)


if __name__ == "__main__":
    main(sys.argv)
