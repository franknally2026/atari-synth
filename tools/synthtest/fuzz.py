"""Randomised chaos fuzzer for the synth: drives real input (keys, Shift
shortcuts, Tab, joystick, console switches) plus random parameter pokes, and
checks engine/UI invariants EVERY frame. Deterministic per seed.

    python3 -m tools.synthtest.fuzz [--seed N] [--steps N] [--quiet]

Invariants (any violation is printed with the recent action log):
  code       loaded code/tables unchanged (checksum, every 32 frames)
  params     every param <= its max; cur_param < NPARAM; page <= 2
  voices     level <= 15; note index <= 64; gates in range (16-BIT: gates /
             levels only on voices 0-1); 8-bit: no note on a channel the HP
             filter or the drum owns
  seq        seq_len <= 16, seq_pos < loop length, wpos < 16, step values valid
  pokey      SKCTL == 3 (keyboard scan alive), IRQEN == test-build value,
             AUDCTL == the mode's table value + the exact HPF bits
  stack      S never below $E0 (deep recursion / stack leak)
  pmg        focus bar follows cur_param once its page is shown
  quiesce    every 150 steps: release everything, stop the transport, and
             after the longest release all voices must be silent (stuck notes)
  overrun    main loop not back in wait_vbl at a frame boundary outside a
             page redraw (reported as a count + where, not a hard failure)
"""
from .harness import A  # addresses/constants from the listing
import random
import sys
import collections

from .harness import Synth, VARS, PARAM_VARS

NOTE_KEYS = list("QWERTYUIOP2356790") + ["1", "4", "8"]
SHIFT_KEYS = list("WOLRAPTDHEI") + ["S", "G", "J"]
PLAIN_SHORT = list("VCLKDSANHGF")
PMAX = [3, 15, 4, 2, 15, 15, 15, 15, 15, 15, 15, 3, 15, 15, 15, 3, 2, 3, 15, 15, 15, 15]


def _xex_segments():
    """(start, end) of every loaded segment of the test binary."""
    from .harness import XEX
    d = open(XEX, "rb").read()
    i, out = 0, []
    while i + 4 <= len(d):
        w = d[i] | (d[i + 1] << 8)
        if w == 0xFFFF:
            i += 2
            continue
        e = d[i + 2] | (d[i + 3] << 8)
        out.append((w, e))
        i += 4 + e - w + 1
    return out


class Fuzz:
    def __init__(self, s, seed, quiet=False):
        self.s = s
        self.r = random.Random(seed)
        self.seed = seed
        self.quiet = quiet
        self.log = collections.deque(maxlen=14)
        self.fails = []
        self.overruns = collections.Counter()
        self.frames = 0
        L = Synth.label_addr
        self.wv = L("wait_vbl")
        # every LOADED byte (from the XEX segment table), minus disk_buf, which
        # the disk routines rewrite; plus linetab, built once at boot
        self.segs = []
        for a, b in _xex_segments():
            if a == 0x02E0:
                continue
            b = min(b, L("disk_buf") - 1) if a <= L("disk_buf") <= b else b
            self.segs.append((a, b - a + 1))
        self.segs.append((0x6000, 0x180))
        self.sum0 = self._codesum()
        self.min_s = 0xFF
        self.irqen = None

    # ---------------------------------------------------------------- utils
    def _codesum(self):
        return [bytes(self.s.peek(a, n)) for a, n in self.segs]

    def fail(self, what, detail=""):
        key = (what, detail[:40])
        if any(f[0] == what for f in self.fails[-20:]) and len(self.fails) > 40:
            return
        self.fails.append((what, detail, list(self.log), self.frames))
        if not self.quiet:
            print(f"  !! [{self.frames}] {what}: {detail}")
            print("     last actions:", "; ".join(self.log))

    def frame(self, n=1):
        for _ in range(n):
            self.s.frame(1)
            self.frames += 1
            self.check()

    # ---------------------------------------------------------- invariants
    def check(self):
        s = self.s
        p6 = s.peek(0x0600, 0xF0)                      # page 6 snapshot
        g = lambda name, i=0: p6[VARS[name] - 0x0600 + i]
        # params
        for i, nm in enumerate(PARAM_VARS):
            v = g(nm)
            if v > PMAX[i]:
                self.fail("param out of range", f"{nm}={v} max {PMAX[i]}")
        if g("curparam") >= A.NPARAM:
            self.fail("cur_param out of range", str(g("curparam")))
        if g("page") > 2:
            self.fail("page out of range", str(g("page")))
        clk = g("clock15")
        if clk < 2 and g("octave") > 2 and self.r is not None:
            pass  # clamp happens in mode_sync later in the frame; checked in quiesce
        # voices
        vol = g("volume")
        for v in range(4):
            lv, nt = g("vlevel", v), g("vnote", v)
            if lv > 15:
                self.fail("voice level > 15", f"v{v}={lv}")
            if nt > 64:
                self.fail("voice note > 64", f"v{v}={nt}")
            if clk == 2 and v >= 2 and lv and g("clock_mode") == 2:
                self.fail("16-BIT: voice 2/3 active", f"v{v} level {lv}")
        held, seqv = g("held"), p6[0xDD]
        r = s.a.regs()
        self.in_wait = self.wv <= int(r["PC"].lstrip("$"), 16) <= self.wv + 7
        for nm, gv in (("held_voice", held), ("seq_voice", seqv)):
            if gv != 0xFF and gv > (1 if g("clock_mode") == 2 and clk == 2 else 3):
                self.fail(f"{nm} out of range", hex(gv))
        # 8-bit: no note may sit on a channel the HP filter / drum owns (review 3)
        if clk < 2 and g("clock_mode") < 2 and self.in_wait:
            if g("hpf_cut") and g("vlevel", 2):
                self.fail("voice 2 active on the HPF clock channel", str(g("vlevel", 2)))
            if (g("hpf_cut") or g("drum_dec")) and g("vlevel", 3):
                self.fail("voice 3 active on the HPF/drum channel", str(g("vlevel", 3)))
        # sequencer
        ln, pos, wp = g("seq_len"), g("seq_pos"), g("seq_wpos")
        if ln > 16:
            self.fail("seq_len > 16", str(ln))
        if pos >= (ln or 16) and g("seq_play"):
            self.fail("seq_pos past loop", f"pos {pos} len {ln}")
        if wp > 15:
            self.fail("seq_wpos > 15", str(wp))
        for i in range(16):
            v = g("seq_notes", i)
            if not (v <= 16 or v in (0xFD, 0xFE, 0xFF)):
                self.fail("bad step value", f"step {i} = {v:#x}")
        # cpu
        r = s.a.regs()
        sp = int(r["S"].lstrip("$"), 16)
        pc = int(r["PC"].lstrip("$"), 16)
        self.min_s = min(self.min_s, sp)
        if sp < 0xE0:
            self.fail("stack low", hex(sp))
        if not (self.wv <= pc <= self.wv + 7):
            self.overruns[f"{pc & 0xFFC0:04X}"] += 1
            if not hasattr(self, "orun_ctx"):
                self.orun_ctx = []
            st = s.peek(0x100 + sp + 1, min(10, 0xFF - sp))
            rets = [f"{((st[k] | (st[k + 1] << 8)) + 1):04X}" for k in range(0, len(st) - 1, 2)]
            self.orun_ctx.append((self.frames, f"{pc:04X}", rets, list(self.log)[-4:]))
        # pokey control registers
        pk = s.pokey()
        if pk.get("SKCTL", 3) != 3:
            self.fail("SKCTL corrupted", hex(pk.get("SKCTL")))
        if self.irqen is None:
            self.irqen = pk.get("IRQEN")
        elif pk.get("IRQEN") != self.irqen:
            self.fail("IRQEN changed", f"{pk.get('IRQEN')} vs {self.irqen}")
        if pc == self.wv or self.wv <= pc <= self.wv + 7:
            want = {0: 0x00, 1: 0x01, 2: 0x78}[g("clock_mode")]
            au = pk.get("AUDCTL", 0)
            if g("clock_mode") < 2 and g("hpf_cut"):      # HPF bits are exact too
                want |= 0x04 | (0 if g("drum_dec") else 0x02)
            if au != want:
                self.fail("AUDCTL mismatch", f"{au:#x} clock {g('clock_mode')}")
        # code integrity
        if self.frames % 32 == 0 and self._codesum() != self.sum0:
            self.fail("CODE/TABLE CORRUPTED", "loaded segment changed")
            self.sum0 = self._codesum()

    # ------------------------------------------------------------- actions
    def act(self):
        s, r = self.s, self.r
        k = r.random()
        if k < 0.30:
            key = r.choice(NOTE_KEYS)
            self.log.append(f"key {key}")
            s.a.key(key)
        elif k < 0.40:
            key = r.choice(SHIFT_KEYS)
            if key in ("S", "G") and r.random() < 0.7:
                key = "W"                      # disk I/O is slow; keep it rare
            self.log.append(f"shift+{key}")
            s.a.key(key, shift=True)
        elif k < 0.46:
            key = r.choice(PLAIN_SHORT + ["TAB", "RETURN", "SPACE", "BACKSPACE"])
            sh = key == "TAB" and r.random() < 0.5
            self.log.append(f"{'shift+' if sh else ''}{key}")
            s.a.key(key, shift=sh)
        elif k < 0.58:
            d = r.choice(["up", "down", "left", "right", "centre"])
            fire = r.random() < 0.1
            self.log.append(f"joy {d}{' fire' if fire else ''}")
            s.joy(0, d, fire=fire)
        elif k < 0.66:
            c = r.choice(["start", "select", "option", "none"])
            self.log.append(f"consol {c}")
            if c == "none":
                s.consol()
            else:
                s.consol(**{c: True})
        else:
            i = r.randrange(A.NPARAM)
            if i == 15:
                i = 3
            v = r.randint(0, PMAX[i])
            self.log.append(f"set {PARAM_VARS[i]}={v}")
            s.set(PARAM_VARS[i], v)
        self.frame(r.choice([1, 1, 2, 3, 5, 8]))

    def quiesce(self):
        """Release all input, stop transport/auto-triggers, wait, expect silence."""
        s = self.s
        s.joy(0, "centre"); s.consol()
        self.log.append("QUIESCE")
        for nm in ("arp", "drum_beat"):
            s.set(nm, 0)
        # the bridge queues injected keys and can deliver a backlog late; let
        # it run dry first so a stale key can't look like a stuck note
        for _ in range(120):
            self.frame(1)
            if s.get("note_idx") == 0xFF and s.peek(A.nav_prev) == 0xFF:
                q = 0
                for _ in range(12):
                    self.frame(1)
                    q += s.get("note_idx") != 0xFF or s.peek(A.nav_prev) != 0xFF
                if not q:
                    break
        self.frame(3)
        # stop the transport through the REAL console path (a poke would skip
        # seq_toggle_play's release of the sequencer gate)
        for nm, kw in (("seq_rec", "select"), ("seq_play", "start")):
            for _ in range(4):
                if not s.get(nm):
                    break
                s.consol(); self.frame(3)
                s.consol(**{kw: True})
                for _ in range(20):
                    self.frame(1)
                    if not s.get(nm):
                        break
                s.consol(); self.frame(3)
            if s.get(nm):
                self.fail("transport would not stop", nm)
        self.frame(4)
        # wait for the slowest possible envelope (attack/decay remainder + a
        # full release), but flag any level RISING once input has stopped
        slow = max(s.get("atk"), s.get("dec"), s.get("rel")) + 1
        limit = 16 * slow + 16 * (s.get("rel") + 1) + 60
        for attempt in range(6):
            self._wait_silent(limit)
            # the bridge can deliver a queued key late (keys sent right after
            # joystick events are delayed): judge silence only at the end of a
            # 60-frame window with NO key activity; a late key restarts it
            late = False
            for _ in range(60):
                self.frame(1)
                if s.get("note_idx") != 0xFF or s.peek(A.nav_prev) != 0xFF:
                    late = True
            if not late:
                break
            self.log.append("late bridge key")
        lv = [s.get("vlevel", v) for v in range(4)]
        vols = [s.chan(n)[1] & 0x0F for n in (1, 2, 3, 4)]
        if any(lv):
            self.fail("STUCK NOTE (envelope)", f"levels {lv} after {limit} frames")
        if any(vols) and not s.get("drum_dec"):
            self.fail("STUCK CHANNEL (POKEY volume)", f"AUDC vols {vols}")
        if s.get("clock15") < 2 and s.get("octave") > 2:
            self.fail("octave above +0 in 8-bit mode", str(s.get("octave")))
        pm = s.peek(A.pm_prevp)
        cp, pg = s.get("curparam"), s.get("page")
        ppg = 0 if cp < 12 else (1 if cp < A.PG2BASE else 2)
        if ppg == pg and pm != cp:
            self.fail("PMG focus bar not on cur_param", f"bar {pm} cur {cp}")

    def _wait_silent(self, limit):
        s = self.s
        prev = [s.get("vlevel", v) for v in range(4)]
        for t in range(limit):
            self.frame(1)
            lv = [s.get("vlevel", v) for v in range(4)]
            if t > 30 and s.get("note_idx") == 0xFF and any(a > b for a, b in zip(lv, prev)):
                self.fail("RETRIGGER after input stopped", f"{prev} -> {lv}")
                return
            prev = lv
            if not any(lv):
                return

    def run(self, steps):
        for i in range(steps):
            self.act()
            if i % 150 == 149:
                self.quiesce()
        self.quiesce()


def main(argv):
    seed = 1
    steps = 600
    quiet = "--quiet" in argv
    if "--seed" in argv:
        seed = int(argv[argv.index("--seed") + 1])
    if "--steps" in argv:
        steps = int(argv[argv.index("--steps") + 1])
    s = Synth(audio=False)
    s.launch(); s.boot()
    try:
        f = Fuzz(s, seed, quiet)
        f.run(steps)
    finally:
        s.close()
    print(f"seed {seed}: {f.frames} frames, {len(f.fails)} violations, "
          f"min S=${f.min_s:02X}, overrun frames {sum(f.overruns.values())}")
    kinds = collections.Counter(x[0] for x in f.fails)
    for k, n in kinds.most_common():
        print(f"   {n:4d} x {k}")
    if f.overruns:
        print("   overrun PCs:", f.overruns.most_common(8))
        for c in getattr(f, "orun_ctx", [])[:6]:
            print("     ", c)
    return 1 if f.fails else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
