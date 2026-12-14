"""Capture the README screenshots (docs/img/*.png) from the emulator.

    python3 -m tools.readme_shots            # all scenes
    python3 -m tools.readme_shots seq help   # only scenes whose name matches

Boots the test build (synth_emu.xex, identical on screen to synth.xex) under
headless AltirraSDL through the synthtest harness, drives the synth into each
state by pokes / keys / console buttons, waits for the panel to finish
redrawing and saves the frame scaled 2x (nearest neighbour, so the pixels stay
sharp). The sequencer scene also writes an animated GIF.
"""
import os
import sys

from PIL import Image

from tools.synthtest.harness import Synth, A, P, SHOTS

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, "..", "docs", "img"))
SONGS = os.path.abspath(os.path.join(HERE, "..", "docs", "songs"))
SCALE = 2


def _grab(s, name):
    raw = os.path.join(SHOTS, "_readme_" + name + ".png")
    s.a.screenshot(raw)
    im = Image.open(raw).convert("RGB")
    return im.resize((im.width * SCALE, im.height * SCALE), Image.NEAREST)


def save(s, name):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".png")
    _grab(s, name).save(path, optimize=True)
    print("wrote", os.path.relpath(path))


def quiet(s):
    """Stop everything, empty the pattern, back to the Voice page."""
    s.set("seq_play", 0); s.set("seq_rec", 0); s.poke(A.seq_xmode, 0); s.poke(A.seq_xpose, 0)
    for i in range(16):
        s.set("seq_notes", 0xFF, i); s.set("seq_drum", 0, i)
    s.set("seq_len", 0); s.set("seq_wpos", 0); s.set("seq_pos", 0)
    s.poke(A.seq_cnt, 0)
    s.drain()
    s.frame(10)


def goto(s, param):
    s.poke(A.cur_param, P(param)); s.settle_display()


def load_preset(s, slot):
    """Select PRESET and step the knob to `slot` the way a player would."""
    goto(s, "preset")
    while s.get("preset") != slot:
        s.joy(0, "right" if s.get("preset") < slot else "left"); s.frame(3)
        s.joy(0, "centre"); s.frame(12)
    s.settle_display()


# A short riff with drums: semitones from C (0xFF rest, 0xFE tie);
# drum lane 1 snare / 2 kick / 3 hat, $80 = accent mark.
RIFF = [0, 0xFE, 7, 0xFF, 12, 10, 7, 0xFE, 3, 0xFE, 5, 7, 0xFF, 0, 3, 5]
DRUMS = [2, 3, 3, 3, 1, 3, 2, 3, 2, 3, 3, 3, 1, 3, 1, 3]
ACCENT = {0, 4, 8, 12}


def load_riff(s):
    for i in range(16):
        s.set("seq_notes", RIFF[i], i)
        s.set("seq_drum", DRUMS[i] | (0x80 if i in ACCENT else 0), i)
    s.set("seq_len", 16)
    s.poke(A.seq_dirty, 3)


# -- scenes -----------------------------------------------------------------

def scene_voice(s):
    """Boot screen: the Voice page, INIT patch, nothing playing."""
    quiet(s); goto(s, "volume")
    save(s, "01_voice_page")


def scene_voice_play(s):
    """Voice page with the PAD patch and a held note: key lit, meters, NOTE."""
    quiet(s); load_preset(s, 1)
    goto(s, "atk")
    with s.held_key(9):          # A
        s.frame(40)
        save(s, "02_voice_playing")
    quiet(s); load_preset(s, 0)


def scene_fx(s):
    """FX / Patch page with a few effects dialled in, PRESET focused."""
    quiet(s)
    s.set("detune", 6); s.set("porta_rate", 5); s.set("lfo_dest", 1); s.set("lfo_shape", 2)
    s.set("pitch_env", 4)
    goto(s, "preset")
    save(s, "03_fx_page")
    for k in ("detune", "porta_rate", "lfo_dest", "lfo_shape", "pitch_env"):
        s.set(k, 0)


def scene_seq(s):
    """Sequencer page with a pattern playing (still + animated GIF)."""
    quiet(s)
    s.set("drum_dec", 8); s.set("swing", 0); s.set("tempo", 9)
    load_riff(s)
    goto(s, "tempo")
    s.set("seq_pos", 0); s.fire_step(); s.set("seq_play", 1)
    s.frame(5 * 7 + 3)
    save(s, "04_sequencer")
    frames = []
    for _ in range(48):
        frames.append(_grab(s, "gif").convert("P", palette=Image.ADAPTIVE, colors=32))
        s.frame(3)
    path = os.path.join(OUT, "sequencer.gif")
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=60, loop=0, optimize=True)
    print("wrote", os.path.relpath(path))
    quiet(s)


def scene_step_entry(s):
    """Record armed with the clock stopped = step entry (hint line changes)."""
    quiet(s)
    load_riff(s)
    s.set("seq_len", 9); s.set("seq_wpos", 9)
    for i in range(9, 16):
        s.set("seq_notes", 0xFF, i); s.set("seq_drum", 0, i)
    goto(s, "drum_dec")
    s.set("seq_rec", 1); s.frame(4); s.settle_display()
    save(s, "05_step_entry")
    quiet(s)


def scene_16bit(s):
    """16-BIT clock: the parameters it disables are struck through."""
    quiet(s)
    goto(s, "clock15")
    s.joy(0, "right"); s.frame(3); s.joy(0, "centre"); s.frame(12)
    s.joy(0, "right"); s.frame(3); s.joy(0, "centre"); s.frame(12)
    goto(s, "hpf_cut")
    save(s, "06_fx_16bit")
    goto(s, "clock15")
    s.joy(0, "left"); s.frame(3); s.joy(0, "centre"); s.frame(12)
    s.joy(0, "left"); s.frame(3); s.joy(0, "centre"); s.frame(12)
    s.settle_display()


def scene_help(s):
    """HELP / ? : every key on one screen."""
    quiet(s); goto(s, "volume")
    s.drain(); s.a.key("SLASH", shift=True)
    for _ in range(200):
        s.frame(1)
        if s.peek(A.help_on) and s.peek(A.help_ln) == A.HELP_N and s.peek(A.hint_pos) == 0xFF:
            break
    s.frame(5)
    save(s, "07_help")
    s.drain(); s.key("SPACE"); s.frame(40); s.settle_display()


def pick_song(s, name):
    """Select SONG (reads the directory), turn to `name`, let it load."""
    goto(s, "song_sel")
    s.frame(60)
    for i in range(1, s.peek(A.song_cnt) + 1):
        if bytes(c + 0x20 for c in s.peek(A.song_names + 6 * i, 6)).decode().strip() == name:
            s.set("song_sel", i); s.frame(90); s.settle_display()
            return
    raise SystemExit(f"song {name} not on the disk (docs/songs)")


def scene_song(s):
    """The song player: the SONG menu on the Sequencer page, SPRING playing."""
    quiet(s)
    pick_song(s, "SPRING")
    s.consol(start=True); s.frame(3); s.consol(); s.frame(150)
    save(s, "08_song_player")
    s.consol(start=True); s.frame(3); s.consol(); s.frame(10)
    s.set("song_sel", 0); s.frame(4)
    for i in range(16):
        s.set("seq_drum", 0, i)
    s.set("seq_len", 0)
    load_preset(s, 0)


SCENES = [scene_voice, scene_voice_play, scene_fx, scene_seq, scene_step_entry, scene_16bit, scene_help, scene_song]


def main(argv):
    want = argv[1:]
    with Synth(audio=False, disk=SONGS) as s:
        for sc in SCENES:
            if not want or any(w in sc.__name__ for w in want):
                sc(s)


if __name__ == "__main__":
    main(sys.argv)
