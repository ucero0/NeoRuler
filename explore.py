"""NeoRuler BLE explorer.

Usage:
  python explore.py scan              # list nearby BLE devices (10 s)
  python explore.py info <ADDRESS>    # connect and dump all services/characteristics
  python explore.py listen <ADDRESS> [seconds]   # subscribe to every notify/indicate char and log data
"""
import asyncio
import sys
import time

from bleak import BleakClient, BleakScanner

HINTS = ("neo", "ruler", "hozo", "meazor")


async def scan(seconds: float = 10.0):
    print(f"Scanning {seconds:.0f}s ...")
    found = await BleakScanner.discover(timeout=seconds, return_adv=True)
    rows = sorted(found.values(), key=lambda da: -da[1].rssi)
    for dev, adv in rows:
        name = adv.local_name or dev.name or ""
        mark = "  <== likely NeoRuler" if any(h in name.lower() for h in HINTS) else ""
        print(f"{dev.address}  rssi={adv.rssi:4d}  name={name!r}{mark}")
        if adv.service_uuids:
            print(f"    services: {adv.service_uuids}")
        if adv.manufacturer_data:
            for cid, data in adv.manufacturer_data.items():
                print(f"    mfr 0x{cid:04x}: {data.hex(' ')}")
    print(f"{len(rows)} device(s)")


async def info(address: str):
    async with BleakClient(address, timeout=20) as client:
        print(f"Connected: {client.is_connected}")
        for svc in client.services:
            print(f"\n[Service] {svc.uuid}  {svc.description}")
            for ch in svc.characteristics:
                props = ",".join(ch.properties)
                line = f"  [Char] {ch.uuid}  handle={ch.handle}  ({props})  {ch.description}"
                if "read" in ch.properties:
                    try:
                        val = await client.read_gatt_char(ch)
                        line += f"\n         value: {val.hex(' ')}  | {val!r}"
                    except Exception as e:  # noqa: BLE001
                        line += f"\n         read failed: {e}"
                print(line)
                for d in ch.descriptors:
                    print(f"    [Desc] {d.uuid}  handle={d.handle}")


async def listen(address: str, seconds: float = 60.0):
    t0 = time.perf_counter()

    def make_cb(uuid):
        def cb(_sender, data: bytearray):
            print(f"{time.perf_counter() - t0:8.3f}s  {uuid[:8]}  {data.hex(' ')}", flush=True)
        return cb

    async with BleakClient(address, timeout=20) as client:
        subs = []
        for svc in client.services:
            for ch in svc.characteristics:
                if {"notify", "indicate"} & set(ch.properties):
                    try:
                        await client.start_notify(ch, make_cb(ch.uuid))
                        subs.append(ch.uuid)
                    except Exception as e:  # noqa: BLE001
                        print(f"could not subscribe {ch.uuid}: {e}")
        print(f"Subscribed to {len(subs)} characteristic(s): {subs}")
        print(f"Listening {seconds:.0f}s - roll the ruler / press buttons now ...", flush=True)
        await asyncio.sleep(seconds)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "scan"
    if cmd == "scan":
        asyncio.run(scan())
    elif cmd == "info":
        asyncio.run(info(sys.argv[2]))
    elif cmd == "listen":
        asyncio.run(listen(sys.argv[2], float(sys.argv[3]) if len(sys.argv) > 3 else 60.0))
    else:
        print(__doc__)
