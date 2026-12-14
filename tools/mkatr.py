"""Build a bootable DOS 2.0S-format ATR (single density, 720 x 128-byte sectors).

    python3 tools/mkatr.py OUT.atr DOS.SYS [HOSTFILE[=ATARINAME] ...]
    python3 tools/mkatr.py --list IN.atr          # directory + file sizes
    python3 tools/mkatr.py --extract IN.atr NAME  # a file's bytes to stdout

The first file is the DOS: its first 384 bytes become the three boot sectors
and the rest the DOS.SYS file (the layout of Altirra's mkfsdos2, which Altirra
DOS's boot code expects: it loads DOS.SYS from sector 4 to $0880). Files follow
from sector 4, skipping the VTOC (360) and the directory (361-368); every data
sector holds 125 bytes + a link (file number << 2 | next-sector high bits,
next-sector low byte, byte count). Pure Python, no dependencies.
"""
import os
import sys

SECS, SSZ, DATA = 720, 128, 125
VTOC, DIR0 = 360, 361


def _name83(name):
    base, _, ext = name.upper().partition(".")
    if not (base and base[0].isalpha() and base.isalnum() and len(base) <= 8
            and (ext == "" or (ext.isalnum() and len(ext) <= 3))):
        raise SystemExit(f"mkatr: not an 8.3 Atari name: {name}")
    return base.ljust(8).encode() + ext.ljust(3).encode()


def build(dos, files):
    """dos: bytes; files: [(atari_name, bytes)]. Returns the ATR image."""
    disk = bytearray(SECS * SSZ)
    sec_ofs = lambda s: (s - 1) * SSZ
    vtoc = bytearray(SSZ)
    vtoc[0], vtoc[1], vtoc[2] = 2, 0xC3, 0x02          # DOS 2, 707 sectors
    for i in range(10, 100):
        vtoc[i] = 0xFF                                  # all free ...
    vtoc[10] = 0x0F                                     # ... but 0-3 (boot)
    vtoc[55], vtoc[56] = 0, 0x7F                        # ... and 360-368
    free = 707
    disk[0:384] = dos[:384].ljust(384, b"\0")           # boot sectors 1-3
    sec = 4
    entries = []
    # the DOS's first 384 bytes ARE the boot sectors ($0700-$087F); the DOS.SYS
    # file holds the rest, which the boot code loads from sector 4 to $0880
    for fid, (name, data) in enumerate([("DOS.SYS", dos[384:])] + files):
        if fid >= 64:
            raise SystemExit("mkatr: more than 64 files")
        first, prev, count = 0, 0, 0
        chunks = [data[i:i + DATA] for i in range(0, len(data), DATA)] or [b""]
        for ch in chunks:
            if sec >= SECS:
                raise SystemExit(f"mkatr: disk full writing {name}")
            first = first or sec
            o = sec_ofs(sec)
            disk[o:o + len(ch)] = ch
            disk[o + 125] = fid << 2
            disk[o + 127] = len(ch)
            if prev:
                po = sec_ofs(prev)
                disk[po + 125] |= sec >> 8
                disk[po + 126] = sec & 0xFF
            vtoc[10 + (sec >> 3)] &= ~(0x80 >> (sec & 7)) & 0xFF
            free -= 1
            prev, count = sec, count + 1
            sec += 1
            if sec == VTOC:
                sec = DIR0 + 8
        entries.append(bytes([0x42, count & 0xFF, count >> 8, first & 0xFF, first >> 8]) + _name83(name))
    vtoc[3], vtoc[4] = free & 0xFF, free >> 8
    disk[sec_ofs(VTOC):sec_ofs(VTOC) + SSZ] = vtoc
    for i, e in enumerate(entries):
        o = sec_ofs(DIR0) + 16 * i
        disk[o:o + 16] = e
    paras = SECS * SSZ // 16
    header = bytes([0x96, 0x02, paras & 0xFF, (paras >> 8) & 0xFF, SSZ & 0xFF, SSZ >> 8,
                    paras >> 16]) + bytes(9)
    return header + bytes(disk)


def read_dir(atr):
    disk = atr[16:]
    out = []
    for i in range(64):
        o = (DIR0 - 1) * SSZ + 16 * i
        e = disk[o:o + 16]
        if e[0] & 0x40 and not e[0] & 0x80:
            name = e[5:13].decode().strip() + ("." + e[13:16].decode().strip() if e[13:16].strip() else "")
            out.append((name, i, e[3] | (e[4] << 8), e[1] | (e[2] << 8)))
    return out


def read_file(atr, name):
    disk = atr[16:]
    for nm, fid, s, n in read_dir(atr):
        if nm == name.upper():
            data = bytearray()
            while s:
                o = (s - 1) * SSZ
                if disk[o + 125] >> 2 != fid:
                    raise SystemExit(f"mkatr: broken link in {name} at sector {s}")
                data += disk[o:o + disk[o + 127]]
                s = ((disk[o + 125] & 3) << 8) | disk[o + 126]
            return bytes(data)
    raise SystemExit(f"mkatr: {name} not on the disk")


def main(argv):
    if argv[:1] == ["--list"]:
        atr = open(argv[1], "rb").read()
        for nm, fid, s, n in read_dir(atr):
            print(f"{nm:12s} {n:3d} sectors  {len(read_file(atr, nm)):6d} bytes")
        disk = atr[16:]
        v = (VTOC - 1) * SSZ
        print(f"{disk[v + 3] | (disk[v + 4] << 8)} FREE SECTORS")
        return
    if argv[:1] == ["--extract"]:
        sys.stdout.buffer.write(read_file(open(argv[1], "rb").read(), argv[2]))
        return
    out, dos, rest = argv[0], argv[1], argv[2:]
    files = []
    for spec in rest:
        host, _, name = spec.partition("=")
        files.append((name or os.path.basename(host), open(host, "rb").read()))
    open(out, "wb").write(build(open(dos, "rb").read(), files))


if __name__ == "__main__":
    main(sys.argv[1:])
