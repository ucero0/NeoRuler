# NeoRuler app (Flutter: Windows now, Android later)

One-click measurement from a Hozo NeoRuler over Bluetooth LE. The reading is converted to the chosen unit and drawing scale and copied to the clipboard.

- **No live polling.** Each click sends `B6 01` → one `B7` → `B6 00`. Between clicks, the app doesn't ask the ruler for anything.
- **Stay connected** (default) keeps an idle connection for instant readings. Turn it off in Settings to connect for each reading, which is slower.
- Keys: **Space / Enter** measure. Click a recent reading to copy it again.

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
| `GET /status` | Connection, battery, current unit/scale | `{"connected":true,"battery":4,"unit":"cm","scale":"1:2.0",...}` |
| `GET /measure` | Takes **one** reading from the ruler | `{"mm":10.01,"value":2.002,"unit":"cm","scale":"1:2","text":"2.00",...}` |
| `GET /measure?copy=1` | The same, and copies it to the clipboard | |
| `GET /last` | Last reading, without touching the ruler | |

With **Allow network access** on (meant for the Android app), the API listens on the network, and requests from other devices must add `?token=<code shown in Settings>`.

## Run / build
```
flutter run -d windows
flutter build windows      # -> build\windows\x64\runner\Release\
flutter test
```
Windows needs Developer Mode on (Settings → System → For developers) to build plugins.
