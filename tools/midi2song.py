"""Convert a MIDI file into a synth song (lead + bass stream). See docs/MIDI_PLAYER.md.

    python3 tools/midi2song.py IN.mid --name M.KING --lead 1 --bass 2 \\
        [--from Q] [--to Q] [--transpose N] [--ramp 100:180] \\
        [--ornament Q:0,-2] [--patch v,v,...(21)] [--groove 2,3,3,3,...(16)] \\
        (--asm OUT.asm --label song_x | --sng OUT.SNG)

Times (--from, --to, --ornament) are in quarter notes from the start.
"""
import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.dirname(HERE))
import midi  # noqa: E402
from synthtest import notes as pitch  # noqa: E402  (the synth's own pitch tables)

TICKS_PER_Q = 16                      # a tick = a 64th note
BPM_TAB = [30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130, 140, 150, 160, 180, 200]
IDX_MAX = 64
CLOCKS = {"normal": pitch.MODE_NORMAL, "15k": pitch.MODE_15K, "16bit": pitch.MODE_16BIT}
CLOCK_CHOICES = sorted(CLOCKS) + ["auto"]
CLOCK_NAME = {pitch.MODE_NORMAL: "NORMAL", pitch.MODE_15K: "15 KHZ", pitch.MODE_16BIT: "16-BIT"}
# MIDI note of index 0: index 24 = C4 in 15 KHZ / 16-BIT; NORMAL sounds two octaves up
MIDI_OF_IDX0 = {pitch.MODE_NORMAL: 60, pitch.MODE_15K: 36, pitch.MODE_16BIT: 36}
OUT_OF_TUNE = 25                      # cents: a note further off than this is "out of tune"
LEAD_MAX_BAD = 0.03                   # an 8-bit clock is used only if <= 3 % of lead notes are
BASS_MAX_BAD = 0.10                   # ... the bass is kept only if <= 10 % of its notes are
CLASH = 30                            # cents of mistuning between lead and bass sounding together
HEADER_LEN = 44
# INIT patch: wave vol oct clk lfor lfod atk dec sus rel arp arpm det hpf glide
#             lfodest lfoshape pitchenv tempo drum rhythm
INIT_PATCH = [0, 10, 2, 0, 8, 0, 0, 2, 8, 3, 0, 0, 0, 0, 0, 0, 0, 0, 8, 0, 0]
PATCH_MAX = [3, 15, 4, 2, 15, 15, 15, 15, 15, 15, 15, 3, 15, 15, 15, 2, 3, 15, 15, 15, 15]


def tempo_index(bpm):
    return min(range(16), key=lambda i: abs(BPM_TAB[i] - bpm))


def fold(idx):
    while idx < 0:
        idx += 12
    while idx > IDX_MAX:
        idx -= 12
    return idx


LOW_MIDI = 21                         # A0: 16-BIT songs also have A0..B1 (notes 65..79)


def midi_range(mode):
    """Lowest and highest MIDI note a song can play in a clock mode."""
    lo = MIDI_OF_IDX0[mode]
    return (LOW_MIDI if mode == pitch.MODE_16BIT else lo), lo + IDX_MAX


def fold_midi(k, mode):
    lo, hi = midi_range(mode)
    while k < lo:
        k += 12
    while k > hi:
        k -= 12
    return k


def idx_of(k, mode):
    """The synth's note number for an in-range MIDI note: 0..64 from the mode's
    base, or 65..79 for A0..B1 (16-BIT)."""
    off = MIDI_OF_IDX0[mode]
    return k - off if k >= off else 65 + (k - LOW_MIDI)


def lead_byte(idx):
    return idx if idx < 65 else 0x41 + idx - 65


def bass_byte(idx):
    return 0x80 + idx if idx < 65 else 0xC4 + idx - 65


def note_err(k, mode):
    """(cents off, folded?) for MIDI note k played in a clock mode."""
    f = fold_midi(k, mode)
    return abs(pitch.cents(pitch.predicted_freq(idx_of(f, mode), mode), pitch.et_freq(f))), f != k


def fit(lead_line, bass_line, mode):
    """How well a lead / bass pair of lines plays in a clock mode."""
    def stats(ln):
        ks = [k for _, k in ln if k is not None]
        if not ks:
            return None
        e = sorted(note_err(k, mode) for k in ks)
        cs = sorted(c for c, _ in e)
        return {"n": len(ks), "median": cs[len(cs) // 2], "worst": cs[-1],
                "bad": sum(c > OUT_OF_TUNE for c in cs) / len(cs),
                "folded": sum(f for _, f in e) / len(ks)}
    # clashes: lead and bass sounding together, mistuned against each other
    clashes = 0
    bi, cur_b = 0, None
    for t, k in lead_line:
        while bi < len(bass_line) and bass_line[bi][0] <= t:
            cur_b = bass_line[bi][1]; bi += 1
        if k is not None and cur_b is not None:
            kl, kb = fold_midi(k, mode), fold_midi(cur_b, mode)
            cl = pitch.cents(pitch.predicted_freq(idx_of(kl, mode), mode), pitch.et_freq(kl))
            cb = pitch.cents(pitch.predicted_freq(idx_of(kb, mode), mode), pitch.et_freq(kb))
            clashes += abs(cl - cb) > CLASH
    return {"lead": stats(lead_line), "bass": stats(bass_line), "clashes": clashes}


def fmt(st):
    return "-" if st is None else (f"median {st['median']:4.1f}c, worst {st['worst']:5.1f}c, "
                                   f"{100 * st['bad']:4.1f}% out of tune, {100 * st['folded']:4.1f}% moved an octave")


def choose(lead_line, bass_line, want_drums, force):
    """Pick the clock mode and the parts. The lead is a must; bass and drums
    only if they fit. Returns (mode, keep_bass, keep_drums, report lines)."""
    rep = []
    fits = {m: fit(lead_line, bass_line, m) for m in CLOCKS.values()}
    for m, f in fits.items():
        rep.append(f"  {CLOCK_NAME[m]:7s} lead: {fmt(f['lead'])}")
        if f["bass"]:
            rep.append(f"  {'':7s} bass: {fmt(f['bass'])}; {f['clashes']} lead/bass clashes")
    if force not in (None, "auto"):
        mode = CLOCKS[force]
        rep.append(f"  -> {CLOCK_NAME[mode]} (--clock {force})")
    else:
        ok8 = [m for m in (pitch.MODE_NORMAL, pitch.MODE_15K)
               if fits[m]["lead"]["bad"] <= LEAD_MAX_BAD and fits[m]["lead"]["folded"] <= 0.02]
        if ok8:
            mode = min(ok8, key=lambda m: fits[m]["lead"]["median"])
            rep.append(f"  -> {CLOCK_NAME[mode]}: the lead is in tune on an 8-bit clock (more voices, drums possible)")
        else:
            mode = pitch.MODE_16BIT
            rep.append(f"  -> 16-BIT: the lead is out of tune on both 8-bit clocks")
    f = fits[mode]
    if f["lead"]["bad"] > LEAD_MAX_BAD or f["lead"]["folded"] > 0.10:
        msg = f"lead does not fit ({fmt(f['lead'])})"
        if force in (None, "auto", "16bit"):
            sys.exit("midi2song: " + msg + " -- try --transpose, a shorter --from/--to, or other --lead tracks")
        rep.append("  !! " + msg)
    keep_bass = bool(f["bass"])
    if keep_bass and (f["bass"]["bad"] > BASS_MAX_BAD or f["clashes"] > 0.05 * f["lead"]["n"]):
        keep_bass = False
        rep.append(f"  -> bass DROPPED: out of tune / clashing with the lead in {CLOCK_NAME[mode]}")
    keep_drums = want_drums
    if want_drums and mode == pitch.MODE_16BIT:
        rep.append("  -> drums kept for MIXED: 16-BIT has no drum channel; switch CLOCK to MIXED "
                   "for melody + drums (no bass there)")
    return mode, keep_bass, keep_drums, rep


def frames_per_tick(tempos, t):
    idx = [i for tt, i in tempos if tt <= t]
    return 750 / BPM_TAB[idx[-1] if idx else tempos[0][1]] / 4


def env_frames(patch):
    """(attack, release) of the lead in frames, from the patch (see update_sound)."""
    vol, atk, sus, rel = patch[1], patch[6], patch[8], patch[9]
    level = min(sus, vol)
    return (atk * vol), (rel + 1) * level


def notes_of(ln):
    """[(on, off, key)] from a line of (tick, key or None)."""
    out = []
    for i, (t, k) in enumerate(ln):
        if k is not None:
            nxt = ln[i + 1][0] if i + 1 < len(ln) else t + TICKS_PER_Q
            out.append([t, nxt, k])
    return out


def line_of(notes):
    ln = []
    for on, off, k in notes:
        if ln and ln[-1][0] == on and ln[-1][1] is None:
            ln.pop()
        ln.append((on, k))
        ln.append((off, None))
    return ln


def fit_release(notes, voices, release_f, tempos, min_ring):
    """End notes so a release of release_f frames finishes before the next note on
    the same voice. Returns (new notes, how many could not ring out)."""
    cut = 0
    for i, n in enumerate(notes):
        if i + voices >= len(notes):
            continue
        nxt = notes[i + voices][0]
        rel_t = -(-release_f // frames_per_tick(tempos, n[0]))          # ceil, in ticks
        latest = nxt - int(rel_t)
        if latest < n[1]:
            keep = max(1, int((n[1] - n[0]) * min_ring))
            if latest - n[0] < keep:
                cut += 1
                latest = n[0] + keep
            n[1] = min(n[1], latest)
    return notes, cut


def articulate(lead_line, bass_line, patch, tempos, lead_voices, bass_level, min_ring):
    rep = []
    lead = notes_of(lead_line)
    attack_f, release_f = env_frames(patch)
    rel0 = patch[9]
    # RELEASE too long for this music? Count the notes that can't ring out at
    # every RELEASE value and take the longest that is within 5 % of the best
    # possible (a fast line on one voice can never ring out fully: there the
    # engine joins the notes smoothly instead -- the attack rises from the
    # level the voice still has).
    def joined(r):
        p2 = patch[:]; p2[9] = r
        return fit_release([n[:] for n in lead], lead_voices, env_frames(p2)[1], tempos, min_ring)[1]
    best = joined(0)
    while patch[9] > 0 and joined(patch[9]) > best + 0.05 * max(1, len(lead)):
        patch[9] -= 1
    if patch[9] != rel0:
        rep.append(f"  -> RELEASE lowered {rel0} -> {patch[9]} so the notes can ring out "
                   f"({lead_voices} lead voice{'s' if lead_voices > 1 else ''})")
    lead, cut = fit_release(lead, lead_voices, env_frames(patch)[1], tempos, min_ring)
    # ATTACK too slow for the short notes?
    atk0 = patch[6]
    short = lambda: sum((n[1] - n[0]) * frames_per_tick(tempos, n[0]) < env_frames(patch)[0] for n in lead)
    while patch[6] > 0 and short() > 0.05 * max(1, len(lead)):
        patch[6] -= 1
    if patch[6] != atk0:
        rep.append(f"  -> ATTACK lowered {atk0} -> {patch[6]} so short notes reach their level")
    rep.append(f"  lead: notes end {env_frames(patch)[1]} frames (the release) before the next note on "
               f"their voice where the music allows; {cut} of {len(lead)} join the next note legato")
    bass = notes_of(bass_line)
    if bass:
        bass, bcut = fit_release(bass, 1, bass_level, tempos, min_ring)
        rep.append(f"  bass: release {bass_level} frames; {bcut} of {len(bass)} join the next note legato")
    return line_of(lead), line_of(bass), rep


def line(notes, pick):
    """notes: [(start, end, key)] in song ticks. Return [(t, key or None, strike)]:
    the highest (pick=max) or lowest (pick=min) note sounding at each boundary."""
    bounds = sorted({n[0] for n in notes} | {n[1] for n in notes})
    out, cur = [], None
    for t in bounds:
        active = [n for n in notes if n[0] <= t < n[1]]
        top = pick(n[2] for n in active) if active else None
        restrike = top is not None and any(n[0] == t and n[2] == top for n in active)
        if top != cur or restrike:
            out.append((t, top))
            cur = top
    return out


def convert(a):
    tracks, tempo_map, ppq = midi.read(a.midi)
    q2t = lambda q: q * ppq                                     # quarters -> MIDI ticks
    t0 = q2t(a.from_q)
    t1 = q2t(a.to_q) if a.to_q is not None else None

    vel = {}                                    # (start tick, key) -> MIDI velocity

    def part(spec):
        res = []
        for tn in (int(x) for x in spec.split(",") if x != ""):
            for s, e, k, v in tracks[tn]["notes"]:
                if s < t0 or (t1 is not None and s >= t1):
                    continue
                e = min(e, t1) if t1 is not None else e
                st = round((s - t0) * TICKS_PER_Q / ppq)
                en = max(st + 1, round((e - t0) * TICKS_PER_Q / ppq))
                res.append((st, en, k + a.transpose))
                vel[(st, k + a.transpose)] = max(v, vel.get((st, k + a.transpose), 0))
        return res

    lead = [(s, e, k + 12 * a.lead_octave) for s, e, k in part(a.lead)]
    bass = part(a.bass) if a.bass else []
    if t1 is not None:
        end = round((t1 - t0) * TICKS_PER_Q / ppq)
    else:
        end = max(n[1] for n in lead + bass)            # already in song ticks

    # ornaments: replace the start of the lead note at Q with quick neighbour notes
    for orn in a.ornament or []:
        q, offs = orn.split(":")
        at = round(float(q) * TICKS_PER_Q)
        offs = [int(x) for x in offs.split(",")]
        hits = [i for i, n in enumerate(lead) if n[0] == at]      # all of them: octaves
        if not hits:
            sys.exit(f"--ornament: no lead note starts at quarter {q}")
        step = 2
        for i in hits:
            s, e, k = lead[i]
            lead[i] = (s + len(offs) * step, e, k)
            lead.extend((s + j * step, s + (j + 1) * step, k + o) for j, o in enumerate(offs))

    lead_line, bass_line = line(lead, max), line(bass, min)
    groove = [int(x) for x in a.groove.split(",")] if a.groove else [0] * 16
    if len(groove) != 16:
        sys.exit("--groove needs 16 values")
    patch = INIT_PATCH[:]
    if a.patch:
        patch = [int(x) for x in a.patch.split(",")]
        if len(patch) != 21:
            sys.exit("--patch needs 21 values")
    mode, keep_bass, keep_drums, report = choose(lead_line, bass_line, any(groove) or patch[19] > 0, a.clock)
    if a.strict:
        # a showcase song must be faithful: in the written key (only the melody's
        # --lead-octave allowed), no note moved an octave to fit, every note in tune
        f = fit(lead_line, bass_line, mode)
        why = []
        if a.transpose:
            why.append(f"--transpose {a.transpose} (not the written key)")
        for part_name, st in (("melody", f["lead"]), ("bass", f["bass"])):
            if st and st["folded"] > 0:
                why.append(f"{100 * st['folded']:.1f}% of the {part_name} notes are out of the synth's range "
                           f"(they would have to move an octave)")
            if st and st["worst"] > 5:
                why.append(f"{part_name} worst note {st['worst']:.1f} cents off")
        if bass_line and not keep_bass:
            why.append("the bass would be dropped")
        if why:
            print("\n".join(report), file=sys.stderr)
            sys.exit(f"midi2song --strict: {a.name} is not faithful: " + "; ".join(why))
    if not keep_bass:
        bass_line = []
    if not keep_drums:
        groove = [0] * 16
        patch[19] = patch[20] = 0                          # DRUM, RHYTHM off
    patch[3] = mode                                        # CLOCK
    off = MIDI_OF_IDX0[mode]
    # tempo: the MIDI tempo map, or a linear ramp per quarter note -> [(tick, index)]
    tempos = []
    if a.ramp:
        b0, b1 = (float(x) for x in a.ramp.split(":"))
        nq = max(1, end // TICKS_PER_Q)
        for q in range(nq):
            idx = tempo_index(b0 + (b1 - b0) * q / max(1, nq - 1))
            if not tempos or tempos[-1][1] != idx:
                tempos.append((q * TICKS_PER_Q, idx))
    else:
        us = [u for tk, u in tempo_map if tk <= t0][-1]
        tempos.append((0, tempo_index(60e6 / us)))
        for tk, us in tempo_map:
            t = round((tk - t0) * TICKS_PER_Q / ppq)
            if 0 < t < end and tempo_index(60e6 / us) != tempos[-1][1]:
                tempos.append((t, tempo_index(60e6 / us)))
    if a.tempo is not None:
        tempos = [(0, tempo_index(a.tempo))]

    # articulation: end each note early enough that its release has died away
    # before the next note that needs the same voice starts
    lead_voices = 1 if mode == pitch.MODE_16BIT else (2 if keep_drums else 3)
    lead_line, bass_line, art = articulate(lead_line, bass_line, patch, tempos, lead_voices,
                                           a.bass_level, a.min_ring)
    report += art

    ev = []                                               # (tick, order, bytes)
    for t, idx in tempos:
        ev.append((t, 0, [0xC3, idx]))
    # dynamics: the score's velocities -> "melody n levels below VOLUME" events
    # ($50+n), only when the melody's velocities actually vary
    lead_vel = [vel.get((t, k - 12 * a.lead_octave)) for t, k in lead_line if k is not None]
    lead_vel = [v for v in lead_vel if v is not None]
    dyn = a.dynamics and len(set(lead_vel)) > 1
    vmin, vmax = (min(lead_vel), max(lead_vel)) if dyn else (0, 0)
    att_now, n_dyn = None, 0
    for t, k in lead_line:
        if k is not None and dyn:
            v = vel.get((t, k - 12 * a.lead_octave))
            if v is not None:
                att = round((vmax - v) / (vmax - vmin) * a.dynamics_range)
                if att != att_now:
                    ev.append((t, 1, [0x50 + att]))
                    att_now, n_dyn = att, n_dyn + 1
        ev.append((t, 1, [0xC1] if k is None else [lead_byte(idx_of(fold_midi(k, mode), mode))]))
    if dyn:
        report.append(f"  dynamics: velocities {vmin}..{vmax} -> the melody 0..{a.dynamics_range} levels "
                      f"below VOLUME ({n_dyn} changes)")
    for t, k in bass_line:
        ev.append((t, 1, [0xC2] if k is None else [bass_byte(idx_of(fold_midi(k, mode), mode))]))
    ev.append((end, 2, [0xC1, 0xC2]))
    ev.sort(key=lambda e: (e[0], e[1]))

    out, now = [], 0
    for t, _, b in ev:
        d = t - now
        while d > 0:
            if d <= 30:
                out.append(0xDF + d); d = 0
            else:
                n = min(d, 255); out += [0xFE, n]; d -= n
        now = t
        out += b
    out.append(0xFF)
    if not any(0xE0 <= x <= 0xFE for x in out):
        sys.exit("song has no waits")

    first_tempo = next(e[2][1] for e in ev if e[2][0] == 0xC3)
    patch[18] = first_tempo
    patch = [min(v, m) for v, m in zip(patch, PATCH_MAX)]
    name = a.name.upper()[:6].ljust(6)
    header = list(name.encode("ascii")) + patch + [max(0, min(15, a.bass_level))] + groove
    assert len(header) == HEADER_LEN
    nl = sum(1 for e in ev if e[2][0] <= 0x4F)
    nb = sum(1 for e in ev if 0x80 <= e[2][0] <= 0xC0 or 0xC4 <= e[2][0] <= 0xD2)
    print(f"{a.name}: {nl} lead / {nb} bass notes, {end / TICKS_PER_Q:.0f} quarters, "
          f"{len(header) + len(out)} bytes", file=sys.stderr)
    print("\n".join(report), file=sys.stderr)
    return header, out


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("midi")
    p.add_argument("--name", required=True)
    p.add_argument("--lead", required=True, help="track numbers, comma separated")
    p.add_argument("--bass", default="")
    p.add_argument("--from", dest="from_q", type=float, default=0)
    p.add_argument("--to", dest="to_q", type=float)
    p.add_argument("--transpose", type=int, default=0)
    p.add_argument("--ramp")
    p.add_argument("--ornament", action="append")
    p.add_argument("--patch")
    p.add_argument("--groove")
    p.add_argument("--clock", choices=CLOCK_CHOICES, default="16bit",
                   help="clock mode (default 16bit: lead and bass in tune everywhere); "
                        "'auto' picks an 8-bit clock when the lead stays in tune there")
    p.add_argument("--tempo", type=float, help="play at this BPM (overrides the MIDI tempo)")
    p.add_argument("--lead-octave", type=int, default=0,
                   help="move the melody (lead) by whole octaves, e.g. -1 (the bass stays)")
    p.add_argument("--strict", action="store_true",
                   help="refuse unless faithful: written key, no note moved an octave, all in tune")
    p.add_argument("--bass-level", type=int, default=10,
                   help="the song's BASS level (stored in the header; also the bass release planned for)")
    p.add_argument("--no-dynamics", dest="dynamics", action="store_false",
                   help="ignore the score's velocities (default: use them when they vary)")
    p.add_argument("--dynamics-range", type=int, default=6,
                   help="levels between the softest and the loudest melody note (default 6)")
    p.add_argument("--min-ring", type=float, default=0.5,
                   help="never shorten a note below this fraction of its written length (default 0.5)")
    p.add_argument("--asm")
    p.add_argument("--label")
    p.add_argument("--sng")
    a = p.parse_args(argv)
    header, stream = convert(a)
    if a.asm:
        lab = a.label or "song"
        with open(a.asm, "w") as f:
            f.write(f"; generated by tools/midi2song.py from {os.path.basename(a.midi)}\n")
            args = sys.argv[1:] if argv is None else argv
            args = [os.path.basename(x) if os.sep in x else x for x in args]
            f.write(f"; {' '.join(args)}\n")
            f.write(f"{lab}\n")
            data = header + stream
            for i in range(0, len(data), 16):
                f.write("        .byte " + ",".join(f"${b:02X}" for b in data[i:i + 16]) + "\n")
    if a.sng:
        with open(a.sng, "wb") as f:
            f.write(b"SNG1" + bytes(header + stream))
    if not a.asm and not a.sng:
        print(" ".join(f"{b:02X}" for b in stream[:80]))


if __name__ == "__main__":
    main()
