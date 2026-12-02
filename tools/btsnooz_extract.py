"""Extract the BTSNOOP_LOG_SUMMARY (btsnooz) from an Android bugreport zip and
decode it into a list of HCI packets, then print ATT traffic.

Usage: python tools/btsnooz_extract.py captures/bugreport.zip [out.btsnoop]
"""
import base64
import re
import struct
import sys
import zipfile
import zlib

TYPES = {0x10: "IN_EVT", 0x11: "IN_ACL", 0x12: "IN_SCO", 0x17: "IN_ISO",
         0x20: "OUT_CMD", 0x21: "OUT_ACL", 0x22: "OUT_SCO", 0x2d: "OUT_ISO"}


def find_summary(zip_path):
    with zipfile.ZipFile(zip_path) as z:
        for name in z.namelist():
            if "/" in name or not name.endswith(".txt"):
                continue
            with z.open(name) as f:
                data = f.read().decode("utf-8", "replace")
            m = re.search(r"--- BEGIN:BTSNOOP_LOG_SUMMARY[^\n]*\n(.*?)--- END:BTSNOOP_LOG_SUMMARY", data, re.S)
            if m and m.group(1).strip():
                return m.group(1)
    return None


def decode(b64):
    raw = base64.standard_b64decode("".join(b64.split()))
    version = raw[0]
    last_ts = struct.unpack_from("<Q", raw, 1)[0]
    dec = zlib.decompress(raw[9:])
    pkts = []
    off = 0
    if version == 1:
        hdr, hsz = "<HIB", 7
    else:
        hdr, hsz = "<HHIB", 9
    while off + hsz <= len(dec):
        if version == 1:
            length, delta, typ = struct.unpack_from(hdr, dec, off)
            pkt_len = length - 1
        else:
            length, pkt_len, delta, typ = struct.unpack_from(hdr, dec, off)
        off += hsz
        payload = dec[off: off + length - 1]
        off += length - 1
        pkts.append((delta, typ, pkt_len, payload))
    # deltas are relative; compute absolute ms backwards from last_ts
    total = sum(p[0] for p in pkts)
    t = last_ts - total
    out = []
    for delta, typ, pkt_len, payload in pkts:
        t += delta
        out.append((t, typ, pkt_len, payload))
    return version, out


def write_btsnoop(pkts, path):
    # btsnoop v1, datalink 1002 (HCI UART H4)
    epoch_delta = 0x00dcddb30f2f8000
    with open(path, "wb") as f:
        f.write(b"btsnoop\x00" + struct.pack(">II", 1, 1002))
        for t, typ, pkt_len, payload in pkts:
            h4 = {0x20: 1, 0x21: 2, 0x11: 2, 0x22: 3, 0x12: 3, 0x10: 4, 0x17: 5, 0x2d: 5}.get(typ, 2)
            flags = (1 if typ & 0x10 and typ < 0x20 else 0) | (2 if typ in (0x10, 0x20) else 0)
            data = bytes([h4]) + payload
            ts = t * 1000 + epoch_delta
            f.write(struct.pack(">IIIIq", pkt_len + 1, len(data), flags, 0, ts) + data)


ATT_OPS = {0x01: "ErrorRsp", 0x02: "MTUReq", 0x03: "MTURsp", 0x08: "ReadByTypeReq", 0x09: "ReadByTypeRsp",
           0x0a: "ReadReq", 0x0b: "ReadRsp", 0x10: "ReadByGroupReq", 0x11: "ReadByGroupRsp",
           0x04: "FindInfoReq", 0x05: "FindInfoRsp", 0x12: "WriteReq", 0x13: "WriteRsp",
           0x52: "WriteCmd", 0x1b: "Notify", 0x1d: "Indicate", 0x1e: "Confirm"}


def main():
    zp = sys.argv[1]
    b64 = find_summary(zp)
    if not b64:
        print("No BTSNOOP_LOG_SUMMARY found")
        return
    version, pkts = decode(b64)
    print(f"btsnooz v{version}: {len(pkts)} packets")
    if len(sys.argv) > 2:
        write_btsnoop(pkts, sys.argv[2])
        print(f"wrote {sys.argv[2]}")
    import datetime
    for t, typ, pkt_len, p in pkts:
        if typ not in (0x11, 0x21) or len(p) < 9:
            continue
        handle = struct.unpack_from("<H", p, 0)[0] & 0x0FFF
        cid = struct.unpack_from("<H", p, 6)[0]
        if cid != 0x0004:
            continue
        att = p[8:]
        op = att[0]
        name = ATT_OPS.get(op, f"op{op:02x}")
        ts = datetime.datetime.fromtimestamp(t / 1000).strftime("%H:%M:%S.%f")[:-3]
        d = "->" if typ == 0x21 else "<-"
        trunc = "" if len(p) >= pkt_len else f" (truncated {len(p)}/{pkt_len})"
        print(f"{ts} {d} conn{handle:03x} {name:14s} {att[1:].hex(' ')}{trunc}")


if __name__ == "__main__":
    main()
