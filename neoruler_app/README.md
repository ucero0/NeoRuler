# NeoRuler app (Flutter: Windows now, Android later)

One-click measurement from a Hozo NeoRuler over Bluetooth LE. The reading is converted to the chosen unit and drawing scale and copied to the clipboard.

- **Session mode, no polling.** `B6 01` once after connecting; each click sends a single `B7` (about 0.2–0.5 s); `B6 00` only when the app closes or you disconnect. Between clicks, the app doesn't ask the ruler for anything.
- **Auto-connect.** At startup the app connects directly to the remembered ruler's address, and scans only if that fails. If the ruler drops, it reconnects by itself.
- **Status dot:** 🟢 connected · 🔵 blinking connecting (4 quick attempts) · 🔴 unreachable (retry every 5 s) · ⚪ disconnected by you (no retries).
- **Ruler menu** (click the ruler name): Disconnect / Connect / Retry now, and **Search** to pick another NeoRuler. The choice is remembered.
- **History:** every reading with an optional **name** (click the name cell to edit), copy, and delete (with Undo). Saved between sessions, up to 200 readings.
- Keys: **Space / Enter** measure (not while typing a name).

## Layout
| Path | What |
|---|---|
| `lib/protocol/neoruler_protocol.dart` | Frames, checksum, decoding. Pure Dart; port this to another language if needed |
| `lib/ble/neoruler_device.dart` | Bluetooth (universal_ble): scan, connect, request/reply, `measureOnce()` |
| `lib/services/measure_service.dart` | State, settings, unit/scale conversion, clipboard, history |
| `lib/api/local_api.dart` | Local HTTP API for CAD plugins |
| `lib/ui/` | Dark/orange UI |
| `test/widget_test.dart` | Protocol tests using frames captured from the real ruler |

## CAD integration API
Default address `http://localhost:8765`, reachable only from this computer.

| Request | Does | Example reply |
|---|---|---|
| `GET /status` | Connection state, ruler address, battery, current unit/scale | `{"connected":true,"state":"connected","ruler":"a1:46:…","battery":4,"unit":"cm",...}` |
| `GET /measure` | Takes **one** reading from the ruler | `{"mm":10.01,"value":2.002,"unit":"cm","scale":"1:2","text":"2.00","name":"",...}` |
| `GET /measure?copy=1` | The same, and copies it to the clipboard | |
| `GET /last` | Last reading, without touching the ruler | |
| `GET /debug` | Recent protocol messages with timestamps (for diagnosing) | |

With **Allow network access** on (meant for the Android app), the API listens on the network, and requests from other devices must add `?token=<code shown in Settings>`.

## Run / build
```
flutter run -d windows
flutter build windows      # -> build\windows\x64\runner\Release\
flutter test
```
Windows needs Developer Mode on (Settings → System → For developers) to build plugins.
