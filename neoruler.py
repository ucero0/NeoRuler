"""NeoRuler BLE client (protocol reverse-engineered from the Meazor app, com.yufei.robbiva 3.2.15).

Frames are ASCII hex text:  "AB" + NO(2 hex) + CONTENT(hex) + CHK(2 hex)
CHK = XOR of the NO byte and every CONTENT byte.
Write to 0000fff1, notifications come on 0000fff2 (service 0000fff0).

Usage:
  python neoruler.py info            # firmware, battery, device params
  python neoruler.py listen [secs]   # print measurements (press the ruler's send button / roll)
  python neoruler.py live [secs]     # turn on live data switch (B6 01) and print readings
  python neoruler.py watch [secs]    # poll distance + settings, print only when something changes
"""
import asyncio
import sys
import time

from bleak import BleakClient, BleakScanner

SERVICE = "0000fff0-0000-1000-8000-00805f9b34fb"
WRITE_UUID = "0000fff1-0000-1000-8000-00805f9b34fb"
NOTIFY_UUID = "0000fff2-0000-1000-8000-00805f9b34fb"

# Command numbers (from com.yufei.robbiva.constant.No) relevant to the NeoRuler
ROLLER = "01"
GET_FIRMWARE_VERSION = "04"
GET_DEVICE_POWER = "10"
GET_DEVICE_PARAM = "B0"
SET_SCALE_MODEL = "B1"
SET_SCALE_SETTING = "B2"
SET_ROTATION_SETTING = "B3"
SET_POWER_SETTING = "B4"
SET_THEME = "B5"
SET_DATA_SWITCH = "B6"
SET_CUSTOM_SCALE_DATA = "B7"
# Dangerous - never sent by this script: 09 factory reset, 05/06/07 firmware upgrade


def build(no: str, content: str = "") -> bytes:
    chk = int(no, 16)
    for i in range(0, len(content), 2):
        chk ^= int(content[i:i + 2], 16)
    return f"AB{no}{content}{chk:02X}".upper().encode("ascii")


def parse(data: bytes):
    """Return (no, content, checksum_ok) or None if not a frame."""
    s = data.decode("ascii", "replace").strip().upper()
    if not s.startswith("AB") or len(s) < 6:
        return None
    no, content, chk = s[2:4], s[4:-2], s[-2:]
    try:
        calc = int(no, 16)
        for i in range(0, len(content) - 1, 2):
            calc ^= int(content[i:i + 2], 16)
        ok = calc == int(chk, 16)
    except ValueError:
        ok = False
    return no, content, ok


def decode(no: str, content: str) -> str:
    try:
        if no == ROLLER and len(content) >= 12:
            mm = int(content[4:], 16) / 10.0
            return f"ROLLER  {mm:.1f} mm   (flags {content[:4]})"
        if no == GET_FIRMWARE_VERSION:
            return f"FIRMWARE version {int(content, 16)} (0x{content})"
        if no == GET_DEVICE_POWER:
            lvl = int(content, 16)
            return f"BATTERY level {lvl}/4 (~{lvl * 25}%)"
        if no == GET_DEVICE_PARAM and len(content) >= 24:
            p = {
                "scaleValue1": int(content[0:8], 16),
                "scaleValue2": int(content[8:16], 16),
                "rotation": int(content[16:18], 16),
                "scaleSetting": int(content[18:20], 16),
                "powerSetting": int(content[20:22], 16),
            }
            if len(content) >= 40:
                p["theme"] = [content[22:28], content[28:34], content[34:40]]
            return f"PARAMS {p}"
        if no == SET_DATA_SWITCH:
            return f"DATA SWITCH -> {'ON' if int(content, 16) else 'OFF'}"
        if no == SET_CUSTOM_SCALE_DATA:
            # Confirmed on device: raw 1001 while the ruler screen showed 10 mm -> units of 0.01 mm
            # (same as the app's /100). Not affected by the unit/scale chosen on the ruler.
            return f"LIVE  {int(content, 16) / 100.0:.2f} mm  (raw {int(content, 16)})"
    except ValueError:
        pass
    return f"no={no} content={content}"


async def find_address(timeout=10.0):
    dev = await BleakScanner.find_device_by_filter(
        lambda d, adv: (adv.local_name or d.name or "").lower() == "neoruler", timeout=timeout)
    if not dev:
        raise SystemExit("NeoRuler not found - is it on, and disconnected from the phone app?")
    return dev.address


class NeoRuler:
    def __init__(self, address: str):
        self.client = BleakClient(address, timeout=20)
        self.t0 = time.perf_counter()
        self.on_frame = None
        self.only_changes = False   # watch mode: print a frame only when its value changes
        self.quiet_tx = False       # don't print outgoing polls
        self._last = {}

    async def __aenter__(self):
        # Windows sometimes fails the first connect right after a scan; retry a few times.
        for attempt in range(3):
            try:
                await self.client.connect()
                break
            except Exception as e:  # noqa: BLE001
                if attempt == 2:
                    raise
                print(f"connect failed ({type(e).__name__}), retrying ...", flush=True)
                await asyncio.sleep(2)
        await self.client.start_notify(NOTIFY_UUID, self._cb)
        await asyncio.sleep(0.5)  # the app waits 500 ms before using notifications
        return self

    async def __aexit__(self, *exc):
        try:
            await self.client.disconnect()
        except Exception:  # noqa: BLE001
            pass

    def _cb(self, _sender, data: bytearray):
        t = time.perf_counter() - self.t0
        f = parse(bytes(data))
        if f is None:
            print(f"{t:8.3f}s  RAW {bytes(data)!r}", flush=True)
            return
        no, content, ok = f
        # Only the polled replies are de-duplicated; anything the ruler sends by itself
        # (e.g. B6 00, 01) is always printed.
        if self.only_changes and no in (SET_CUSTOM_SCALE_DATA, GET_DEVICE_PARAM):
            if self._last.get(no) == content:
                return
            self._last[no] = content
        print(f"{t:8.3f}s  {bytes(data).decode('ascii', 'replace'):<24} {'' if ok else '[bad chk] '}{decode(no, content)}",
              flush=True)
        if self.on_frame:
            self.on_frame(no, content)

    async def send(self, no: str, content: str = "", wait: float = 0.6):
        pkt = build(no, content)
        if not self.quiet_tx:
            print(f"{time.perf_counter() - self.t0:8.3f}s  -> {pkt.decode()}", flush=True)
        await self.client.write_gatt_char(WRITE_UUID, pkt, response=True)
        await asyncio.sleep(wait)


async def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "info"
    secs = float(sys.argv[2]) if len(sys.argv) > 2 else 60.0
    addr = await find_address()
    print(f"NeoRuler at {addr}")
    async with NeoRuler(addr) as r:
        if cmd == "info":
            await r.send(GET_FIRMWARE_VERSION)
            await r.send(GET_DEVICE_POWER)
            await r.send(GET_DEVICE_PARAM)
            await asyncio.sleep(1.0)
        elif cmd == "listen":
            print(f"Listening {secs:.0f}s - roll / press the send button on the ruler ...", flush=True)
            await asyncio.sleep(secs)
        elif cmd == "live":
            # Same as the app: switch on, then poll B7 every 800 ms (looperGetData).
            await r.send(SET_DATA_SWITCH, "01")
            print(f"Live mode {secs:.0f}s - roll the ruler ...", flush=True)
            end = time.perf_counter() + secs
            try:
                while time.perf_counter() < end:
                    await r.send(SET_CUSTOM_SCALE_DATA, wait=0.8)
            finally:
                await r.send(SET_DATA_SWITCH, "00")
        elif cmd == "watch":
            # Poll distance (B7) every 0.8 s and settings (B0) every ~2.4 s; print only changes.
            r.only_changes = True
            await r.send(SET_DATA_SWITCH, "01")
            r.quiet_tx = True
            print(f"Watching {secs:.0f}s - change unit / scale on the ruler; only changes are printed",
                  flush=True)
            end = time.perf_counter() + secs
            n = 0
            try:
                while time.perf_counter() < end:
                    await r.send(SET_CUSTOM_SCALE_DATA, wait=0.8)
                    n += 1
                    if n % 3 == 0:
                        await r.send(GET_DEVICE_PARAM, wait=0.3)
                    if n % 12 == 0:
                        print(f"{time.perf_counter() - r.t0:8.3f}s  ... still watching", flush=True)
            finally:
                r.quiet_tx = False
                await r.send(SET_DATA_SWITCH, "00")
        else:
            print(__doc__)


if __name__ == "__main__":
    asyncio.run(main())
