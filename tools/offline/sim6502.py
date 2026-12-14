"""Minimal NMOS 6502 interpreter (documented opcodes, no decimal mode) and a
harness that runs the synth's real main loop OFFLINE -- no emulator.

It models only the CPU and RAM. Hardware reads the synth polls (KBCODE, SKSTAT,
CONSOL, STRIG0, the STICK0 shadow, the RTCLOK tick) are fed from Python, and
every write to POKEY is logged with a cycle stamp. That makes it the one tool
here that can see the ORDER of register writes inside a frame (the emulator
bridge only shows the registers at a frame boundary).

What it is NOT: a POKEY/ANTIC model. It checks the program's own logic -- which
registers it writes, with what, in which order, and what it does to its RAM.
It says nothing about how the chips react; that needs the emulator suite
(tools/synthtest) and, for anything chip-dependent, the real machine.

Cycle counts are the base instruction timings (no page-cross penalty, no ANTIC
DMA), so they are a lower bound, good for ordering and rough budgets only.
"""
import re

IMP, ACC, IMM, ZP, ZPX, ZPY, ABS, ABX, ABY, IND, IZX, IZY, REL = range(13)
LEN = {IMP: 1, ACC: 1, IMM: 2, ZP: 2, ZPX: 2, ZPY: 2, ABS: 3, ABX: 3, ABY: 3, IND: 3,
       IZX: 2, IZY: 2, REL: 2}

OPS = {}


def _op(name, table):
    for code, mode, cyc in table:
        OPS[code] = (name, mode, cyc)


_op("ADC", [(0x69, IMM, 2), (0x65, ZP, 3), (0x75, ZPX, 4), (0x6D, ABS, 4), (0x7D, ABX, 4),
            (0x79, ABY, 4), (0x61, IZX, 6), (0x71, IZY, 5)])
_op("AND", [(0x29, IMM, 2), (0x25, ZP, 3), (0x35, ZPX, 4), (0x2D, ABS, 4), (0x3D, ABX, 4),
            (0x39, ABY, 4), (0x21, IZX, 6), (0x31, IZY, 5)])
_op("ASL", [(0x0A, ACC, 2), (0x06, ZP, 5), (0x16, ZPX, 6), (0x0E, ABS, 6), (0x1E, ABX, 7)])
for _c, _n in ((0x90, "BCC"), (0xB0, "BCS"), (0xF0, "BEQ"), (0x30, "BMI"), (0xD0, "BNE"),
               (0x10, "BPL"), (0x50, "BVC"), (0x70, "BVS")):
    _op(_n, [(_c, REL, 2)])
_op("BIT", [(0x24, ZP, 3), (0x2C, ABS, 4)])
_op("BRK", [(0x00, IMP, 7)])
for _c, _n in ((0x18, "CLC"), (0xD8, "CLD"), (0x58, "CLI"), (0xB8, "CLV"), (0xCA, "DEX"),
               (0x88, "DEY"), (0xE8, "INX"), (0xC8, "INY"), (0xEA, "NOP"), (0x38, "SEC"),
               (0xF8, "SED"), (0x78, "SEI"), (0xAA, "TAX"), (0xA8, "TAY"), (0xBA, "TSX"),
               (0x8A, "TXA"), (0x9A, "TXS"), (0x98, "TYA")):
    _op(_n, [(_c, IMP, 2)])
_op("CMP", [(0xC9, IMM, 2), (0xC5, ZP, 3), (0xD5, ZPX, 4), (0xCD, ABS, 4), (0xDD, ABX, 4),
            (0xD9, ABY, 4), (0xC1, IZX, 6), (0xD1, IZY, 5)])
_op("CPX", [(0xE0, IMM, 2), (0xE4, ZP, 3), (0xEC, ABS, 4)])
_op("CPY", [(0xC0, IMM, 2), (0xC4, ZP, 3), (0xCC, ABS, 4)])
_op("DEC", [(0xC6, ZP, 5), (0xD6, ZPX, 6), (0xCE, ABS, 6), (0xDE, ABX, 7)])
_op("EOR", [(0x49, IMM, 2), (0x45, ZP, 3), (0x55, ZPX, 4), (0x4D, ABS, 4), (0x5D, ABX, 4),
            (0x59, ABY, 4), (0x41, IZX, 6), (0x51, IZY, 5)])
_op("INC", [(0xE6, ZP, 5), (0xF6, ZPX, 6), (0xEE, ABS, 6), (0xFE, ABX, 7)])
_op("JMP", [(0x4C, ABS, 3), (0x6C, IND, 5)])
_op("JSR", [(0x20, ABS, 6)])
_op("LDA", [(0xA9, IMM, 2), (0xA5, ZP, 3), (0xB5, ZPX, 4), (0xAD, ABS, 4), (0xBD, ABX, 4),
            (0xB9, ABY, 4), (0xA1, IZX, 6), (0xB1, IZY, 5)])
_op("LDX", [(0xA2, IMM, 2), (0xA6, ZP, 3), (0xB6, ZPY, 4), (0xAE, ABS, 4), (0xBE, ABY, 4)])
_op("LDY", [(0xA0, IMM, 2), (0xA4, ZP, 3), (0xB4, ZPX, 4), (0xAC, ABS, 4), (0xBC, ABX, 4)])
_op("LSR", [(0x4A, ACC, 2), (0x46, ZP, 5), (0x56, ZPX, 6), (0x4E, ABS, 6), (0x5E, ABX, 7)])
_op("ORA", [(0x09, IMM, 2), (0x05, ZP, 3), (0x15, ZPX, 4), (0x0D, ABS, 4), (0x1D, ABX, 4),
            (0x19, ABY, 4), (0x01, IZX, 6), (0x11, IZY, 5)])
_op("PHA", [(0x48, IMP, 3)])
_op("PHP", [(0x08, IMP, 3)])
_op("PLA", [(0x68, IMP, 4)])
_op("PLP", [(0x28, IMP, 4)])
_op("ROL", [(0x2A, ACC, 2), (0x26, ZP, 5), (0x36, ZPX, 6), (0x2E, ABS, 6), (0x3E, ABX, 7)])
_op("ROR", [(0x6A, ACC, 2), (0x66, ZP, 5), (0x76, ZPX, 6), (0x6E, ABS, 6), (0x7E, ABX, 7)])
_op("RTI", [(0x40, IMP, 6)])
_op("RTS", [(0x60, IMP, 6)])
_op("SBC", [(0xE9, IMM, 2), (0xE5, ZP, 3), (0xF5, ZPX, 4), (0xED, ABS, 4), (0xFD, ABX, 4),
            (0xF9, ABY, 4), (0xE1, IZX, 6), (0xF1, IZY, 5)])
_op("STA", [(0x85, ZP, 3), (0x95, ZPX, 4), (0x8D, ABS, 4), (0x9D, ABX, 5), (0x99, ABY, 5),
            (0x81, IZX, 6), (0x91, IZY, 6)])
_op("STX", [(0x86, ZP, 3), (0x96, ZPY, 4), (0x8E, ABS, 4)])
_op("STY", [(0x84, ZP, 3), (0x94, ZPX, 4), (0x8C, ABS, 4)])


class CPU:
    def __init__(self):
        self.mem = bytearray(65536)
        self.a = self.x = self.y = 0
        self.sp = 0xFF
        self.pc = 0
        self.n = self.v = self.z = self.c = 0
        self.cycles = 0
        self.rd = {}          # addr -> fn() -> value
        self.wr = {}          # addr -> fn(value)   (the RAM is still written)

    # -- memory --
    def r(self, a):
        f = self.rd.get(a)
        return f() if f else self.mem[a]

    def w(self, a, v):
        f = self.wr.get(a)
        if f:
            f(v)
        self.mem[a] = v

    def push(self, v):
        self.mem[0x100 + self.sp] = v
        self.sp = (self.sp - 1) & 0xFF

    def pop(self):
        self.sp = (self.sp + 1) & 0xFF
        return self.mem[0x100 + self.sp]

    def nz(self, v):
        self.n = v >> 7
        self.z = int(v == 0)
        return v

    def p(self):
        return (self.n << 7) | (self.v << 6) | 0x30 | (self.z << 1) | self.c

    def setp(self, v):
        self.n, self.v, self.z, self.c = v >> 7, (v >> 6) & 1, (v >> 1) & 1, v & 1

    def step(self):
        m = self.mem
        pc = self.pc
        opc = m[pc]
        try:
            name, mode, cyc = OPS[opc]
        except KeyError:
            raise RuntimeError(f"illegal opcode ${opc:02X} at ${pc:04X}")
        self.pc = (pc + LEN[mode]) & 0xFFFF
        self.cycles += cyc
        ea = None
        if mode == IMM:
            ea = pc + 1
        elif mode == ZP:
            ea = m[pc + 1]
        elif mode == ZPX:
            ea = (m[pc + 1] + self.x) & 0xFF
        elif mode == ZPY:
            ea = (m[pc + 1] + self.y) & 0xFF
        elif mode == ABS:
            ea = m[pc + 1] | (m[pc + 2] << 8)
        elif mode == ABX:
            ea = ((m[pc + 1] | (m[pc + 2] << 8)) + self.x) & 0xFFFF
        elif mode == ABY:
            ea = ((m[pc + 1] | (m[pc + 2] << 8)) + self.y) & 0xFFFF
        elif mode == IND:
            p = m[pc + 1] | (m[pc + 2] << 8)
            ea = m[p] | (m[(p & 0xFF00) | ((p + 1) & 0xFF)] << 8)
        elif mode == IZX:
            z = (m[pc + 1] + self.x) & 0xFF
            ea = m[z] | (m[(z + 1) & 0xFF] << 8)
        elif mode == IZY:
            z = m[pc + 1]
            ea = ((m[z] | (m[(z + 1) & 0xFF] << 8)) + self.y) & 0xFFFF
        elif mode == REL:
            o = m[pc + 1]
            ea = (self.pc + (o - 256 if o > 127 else o)) & 0xFFFF

        if name == "LDA":
            self.a = self.nz(self.r(ea))
        elif name == "LDX":
            self.x = self.nz(self.r(ea))
        elif name == "LDY":
            self.y = self.nz(self.r(ea))
        elif name == "STA":
            self.w(ea, self.a)
        elif name == "STX":
            self.w(ea, self.x)
        elif name == "STY":
            self.w(ea, self.y)
        elif name in ("ADC", "SBC"):
            v = self.r(ea)
            if name == "SBC":
                v ^= 0xFF
            t = self.a + v + self.c
            self.v = int((~(self.a ^ v) & (self.a ^ t) & 0x80) != 0)
            self.c = int(t > 0xFF)
            self.a = self.nz(t & 0xFF)
        elif name == "AND":
            self.a = self.nz(self.a & self.r(ea))
        elif name == "ORA":
            self.a = self.nz(self.a | self.r(ea))
        elif name == "EOR":
            self.a = self.nz(self.a ^ self.r(ea))
        elif name in ("CMP", "CPX", "CPY"):
            reg = {"CMP": self.a, "CPX": self.x, "CPY": self.y}[name]
            t = reg - self.r(ea)
            self.c = int(t >= 0)
            self.nz(t & 0xFF)
        elif name in ("ASL", "LSR", "ROL", "ROR", "INC", "DEC"):
            v = self.a if mode == ACC else self.r(ea)
            if name == "ASL":
                c, v = v >> 7, (v << 1) & 0xFF
            elif name == "LSR":
                c, v = v & 1, v >> 1
            elif name == "ROL":
                c, v = v >> 7, ((v << 1) | self.c) & 0xFF
            elif name == "ROR":
                c, v = v & 1, (v >> 1) | (self.c << 7)
            elif name == "INC":
                c, v = self.c, (v + 1) & 0xFF
            else:
                c, v = self.c, (v - 1) & 0xFF
            self.c = c
            self.nz(v)
            if mode == ACC:
                self.a = v
            else:
                self.w(ea, v)
        elif name in ("BCC", "BCS", "BEQ", "BNE", "BMI", "BPL", "BVC", "BVS"):
            take = {"BCC": not self.c, "BCS": self.c, "BEQ": self.z, "BNE": not self.z,
                    "BMI": self.n, "BPL": not self.n, "BVC": not self.v, "BVS": self.v}[name]
            if take:
                self.pc = ea
                self.cycles += 1
        elif name == "BIT":
            v = self.r(ea)
            self.n, self.v, self.z = v >> 7, (v >> 6) & 1, int((v & self.a) == 0)
        elif name == "JMP":
            self.pc = ea
        elif name == "JSR":
            ret = (pc + 2) & 0xFFFF
            self.push(ret >> 8)
            self.push(ret & 0xFF)
            self.pc = ea
        elif name == "RTS":
            lo = self.pop()
            self.pc = ((lo | (self.pop() << 8)) + 1) & 0xFFFF
        elif name == "RTI":
            self.setp(self.pop())
            lo = self.pop()
            self.pc = lo | (self.pop() << 8)
        elif name == "PHA":
            self.push(self.a)
        elif name == "PLA":
            self.a = self.nz(self.pop())
        elif name == "PHP":
            self.push(self.p())
        elif name == "PLP":
            self.setp(self.pop())
        elif name == "CLC":
            self.c = 0
        elif name == "SEC":
            self.c = 1
        elif name == "CLV":
            self.v = 0
        elif name in ("CLD", "CLI", "SEI", "NOP"):
            pass
        elif name == "SED":
            raise RuntimeError("decimal mode not supported")
        elif name == "DEX":
            self.x = self.nz((self.x - 1) & 0xFF)
        elif name == "DEY":
            self.y = self.nz((self.y - 1) & 0xFF)
        elif name == "INX":
            self.x = self.nz((self.x + 1) & 0xFF)
        elif name == "INY":
            self.y = self.nz((self.y + 1) & 0xFF)
        elif name == "TAX":
            self.x = self.nz(self.a)
        elif name == "TAY":
            self.y = self.nz(self.a)
        elif name == "TXA":
            self.a = self.nz(self.x)
        elif name == "TYA":
            self.a = self.nz(self.y)
        elif name == "TSX":
            self.x = self.nz(self.sp)
        elif name == "TXS":
            self.sp = self.x
        elif name == "BRK":
            raise RuntimeError(f"BRK at ${pc:04X}")
        else:
            raise RuntimeError(name)


def load_xex(cpu, path):
    d = open(path, "rb").read()
    i, run = 0, None
    while i + 4 <= len(d):
        w = d[i] | (d[i + 1] << 8)
        if w == 0xFFFF:
            i += 2
            continue
        e = d[i + 2] | (d[i + 3] << 8)
        i += 4
        seg = d[i:i + e - w + 1]
        i += len(seg)
        if w == 0x02E0:
            run = seg[0] | (seg[1] << 8)
        else:
            cpu.mem[w:w + len(seg)] = seg
    return run


def labels(lst):
    out = {}
    lab = re.compile(r"^\s*\d+\s+([0-9A-Fa-f]{4})\s+([A-Za-z_][A-Za-z0-9_]*)\s*$")
    equ = re.compile(r"^\s*\d+\s*=\s*([0-9A-Fa-f]{1,4})\s+([A-Za-z_][A-Za-z0-9_]*)\s*=")
    dat = re.compile(r"^\s*\d+\s+(?:=\s*)?([0-9A-Fa-f]{4})(?:\s[0-9A-Fa-f]{2})*\s+([A-Za-z_][A-Za-z0-9_]*)\s+\.(?:byte|ds|word)\b")
    for ln in open(lst, encoding="latin-1"):
        m = lab.match(ln) or equ.match(ln) or dat.match(ln)
        if m:
            out.setdefault(m.group(2), int(m.group(1), 16))
    return out


class Machine:
    """The synth running offline: frame() runs one pass of the main loop."""

    def __init__(self, xex, lst, display=False, ntsc=False):
        self.cpu = c = CPU()
        self.L = labels(lst)
        run = load_xex(c, xex)
        self.key = None            # KBCODE while a key is down (None = no key)
        self.consol = 0            # pressed bits: 1 START, 2 SELECT, 4 OPTION
        self.stick = 0x0F
        self.trig = 1
        self.writes = []           # (frame, cycle_in_frame, addr, value)
        self.nframe = 0
        self.t0 = 0
        c.rd[0xD20F] = lambda: 0xFB if self.key is not None else 0xFF
        c.rd[0xD209] = lambda: self.key if self.key is not None else 0xFF
        c.rd[0xD01F] = lambda: 7 ^ self.consol
        c.rd[0xD010] = lambda: self.trig
        c.rd[0xD014] = lambda: 0x0E if ntsc else 0x00      # GTIA PAL flag
        c.rd[0x0278] = lambda: self.stick
        self.pot = 228             # PADDL0 shadow (228 = no paddle / fully left)
        c.rd[0x0270] = lambda: self.pot
        self._rng = 0x5A
        def _random():             # POKEY RANDOM: any changing byte will do
            self._rng = (self._rng * 37 + 101) & 0xFF
            return self._rng
        c.rd[0xD20A] = _random
        self.speaker = []          # (frame, value) writes to CONSOL (console speaker)
        c.wr[0xD01F] = lambda v: self.speaker.append((self.nframe, v))
        self._rt = 0
        def _rtclok():
            self._rt = (self._rt + 1) & 0xFF      # a free-running tick (no VBI here)
            return self._rt
        c.rd[0x14] = _rtclok
        for a in range(0xD200, 0xD210):
            c.wr[a] = (lambda v, a=a: self.writes.append((self.nframe, c.cycles - self.t0, a, v)))
        if not display:            # stub the display for speed (engine state is independent)
            for nm in ("update_display", "draw_static_gfx", "clear_fb"):
                c.mem[self.L[nm]] = 0x60
        self.disk = None             # {"NAME.EXT": bytes} = a fake D: (None = no drive)
        self._iocb, self.cio_log = {}, []
        self.wv = self.L["wait_vbl"]
        c.pc = run
        c.sp = 0xFF
        self._run_to_wait()        # init, up to the first wait_vbl

    # ---- a fake D: device: CIO answered from self.disk = {"NAME.EXT": bytes} ----
    def _cio(self):
        c, m = self.cpu, self.cpu.mem
        x = c.x
        cmd = m[0x342 + x]
        buf = m[0x344 + x] | (m[0x345 + x] << 8)
        ln = m[0x348 + x] | (m[0x349 + x] << 8)
        st = self._iocb.setdefault(x, {})
        y = 1
        if cmd == 3:                                   # OPEN
            name = bytearray()
            while m[buf + len(name)] != 0x9B and len(name) < 40:
                name.append(m[buf + len(name)])
            name = name.decode("latin-1").split(":", 1)[-1].upper()
            if self.disk is None:
                y = 130                                # no such device
            elif m[0x34A + x] == 6:                    # directory
                import fnmatch
                lines = []
                for fn in sorted(self.disk):
                    if fnmatch.fnmatch(fn, name or "*.*"):
                        b, _, e = fn.partition(".")
                        lines.append(f"  {b:<8}{e:<3} {len(self.disk[fn]) // 125 + 1:03d}")
                lines.append("123 FREE SECTORS")
                st.update(kind="dir", lines=lines, pos=0)
            elif m[0x34A + x] == 8:                    # write: a new (or emptied) file
                st.update(kind="write", name=name, data=bytearray())
            elif name in self.disk:
                st.update(kind="file", data=self.disk[name], pos=0)
            else:
                y = 170                                # file not found
        elif cmd == 5 and st.get("kind") == "dir":     # GET RECORD
            if st["pos"] < len(st["lines"]):
                b = st["lines"][st["pos"]].encode("latin-1")[:max(0, ln - 1)] + b"\x9b"
                st["pos"] += 1
                for i, v in enumerate(b):
                    m[buf + i] = v
                m[0x348 + x], m[0x349 + x] = len(b) & 0xFF, len(b) >> 8
            else:
                y = 136                                # EOF
        elif cmd == 7 and st.get("kind") == "file":    # GET BYTES
            d = st["data"][st["pos"]:st["pos"] + ln]
            st["pos"] += len(d)
            for i, v in enumerate(d):
                m[buf + i] = v
            m[0x348 + x], m[0x349 + x] = len(d) & 0xFF, len(d) >> 8
            if len(d) < ln:
                y = 136
        elif cmd == 11 and st.get("kind") == "write":  # PUT BYTES
            st["data"] += bytes(m[buf + i] for i in range(ln))
        elif cmd == 12:                                # CLOSE
            w = self._iocb.pop(x, None)
            if w and w.get("kind") == "write":
                self.disk[w["name"]] = bytes(w["data"])
        else:
            y = 132 if self.disk is not None else 130  # invalid command / no device
        self.cio_log.append((cmd, y))
        c.y = y
        c.n, c.z = y >> 7, int(y == 0)
        lo = c.pop()                                   # RTS
        c.pc = ((lo | (c.pop() << 8)) + 1) & 0xFFFF

    def _run_to_wait(self, limit=3_000_000):
        c = self.cpu
        n = 0
        while c.pc != self.wv:
            if c.pc == 0xE456:
                self._cio()
                continue
            c.step()
            n += 1
            if n > limit:
                raise RuntimeError(f"runaway at ${c.pc:04X}")

    def frame(self, n=1):
        c = self.cpu
        for _ in range(n):
            assert c.pc == self.wv
            lo = c.pop()               # wait_vbl "returns" at once
            c.pc = ((lo | (c.pop() << 8)) + 1) & 0xFFFF
            self.nframe += 1
            self.t0 = c.cycles
            self._run_to_wait()

    def call(self, name, a=None, x=None, y=None, limit=2_000_000):
        """Run one subroutine to its RTS (for unit tests of single routines)."""
        c = self.cpu
        save = (c.pc, c.sp)
        if a is not None: c.a = a
        if x is not None: c.x = x
        if y is not None: c.y = y
        c.push(0xFF); c.push(0xEF)          # returns to $FFF0
        c.pc = self.L[name]
        n = 0
        while c.pc != 0xFFF0:
            c.step(); n += 1
            if n > limit:
                raise RuntimeError(f"runaway in {name} at ${c.pc:04X}")
        c.pc, c.sp = save
        return c.a

    def get(self, name, i=0):
        return self.cpu.mem[self.L[name] + i]

    def set(self, name, v, i=0):
        self.cpu.mem[self.L[name] + i] = v

    def frame_writes(self, f=None):
        f = self.nframe if f is None else f
        return [(t, a, v) for fr, t, a, v in self.writes if fr == f]
