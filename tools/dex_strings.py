"""Dump the string table of a .dex inside an APK (no dependencies).

Usage: python tools/dex_strings.py apk/base.apk classes3.dex > out.txt
"""
import struct
import sys
import zipfile


def uleb(d, o):
    r = s = 0
    while True:
        b = d[o]; o += 1
        r |= (b & 0x7F) << s
        if b < 0x80:
            return r, o
        s += 7


def strings(d):
    n, off = struct.unpack_from("<II", d, 0x38)
    for i in range(n):
        so = struct.unpack_from("<I", d, off + 4 * i)[0]
        _, p = uleb(d, so)
        e = d.index(b"\x00", p)
        yield i, d[p:e].decode("utf-8", "replace")


if __name__ == "__main__":
    d = zipfile.ZipFile(sys.argv[1]).read(sys.argv[2])
    out = sys.stdout.buffer
    for i, s in strings(d):
        out.write(f"{i}\t{s}\n".encode("utf-8", "replace"))
