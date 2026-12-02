# NeoRuler

Use a Hozo **NeoRuler** smart ruler from your own software over Bluetooth LE, without the Meazor app.

| Part | What |
|---|---|
| [PROTOCOL.md](PROTOCOL.md) | The ruler's BLE message protocol: UUIDs, frame format, commands |
| [neoruler.py](neoruler.py) | Python reference client (`bleak`): `info`, `listen`, `live`, `watch` |
| [explore.py](explore.py) | BLE explorer: scan, list services, log notifications |
| [neoruler_app/](neoruler_app/) | Flutter desktop app (Windows now, Android later): one-click measure, copy to clipboard, local API for CAD |
| [tools/](tools/) | Helpers used during reverse engineering |
| [captures/](captures/) | Text logs of tests against a real ruler |

## Quick start (Python)
```
pip install bleak
python neoruler.py info
python neoruler.py live 30
```
Close the Meazor app first: the ruler accepts one connection at a time.

## How it reads
`B6 01` starts a measuring session; each `B7` returns the distance since the session started (or since the last zero press) in 0.01 mm; `B6 00` ends the session and returns the ruler to its selection screen. Details are in [PROTOCOL.md](PROTOCOL.md).

## Note
The protocol was worked out for interoperability with a ruler the author owns. No Hozo or Meazor code or binaries are included in this repository.
