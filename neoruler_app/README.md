# NeoRuler app (Flutter: Windows and Android)

One-click measurement from a Hozo NeoRuler over Bluetooth LE. The reading is converted to the chosen unit and drawing scale and copied to the clipboard.

- **Session mode, no polling.** `B6 01` once after connecting; each click sends a single `B7` (about 0.2–0.5 s); `B6 00` only when the app closes or you disconnect. Between clicks, the app doesn't ask the ruler for anything.
- **Auto-connect.** At startup the app connects directly to the remembered ruler's address, and scans only if that fails. If the ruler drops, it reconnects by itself.
- **Status dot:** 🟢 connected · 🔵 blinking connecting (4 quick attempts) · 🔴 unreachable (retry every 5 s) · ⚪ disconnected by you (no retries).
- **Ruler menu** (click the ruler name): Disconnect / Connect / Retry now, and **Search** to pick another NeoRuler. The choice is remembered.
- **History:** every reading with an optional **name** (click the name cell to edit), copy, and delete (with Undo). Saved between sessions, up to 200 readings.
- Keys: **Space / Enter** measure (not while typing a name).

## Layout
Code every platform can use lives in `lib/shared/`. `lib/platforms/android/` and `lib/platforms/windows/` hold only code tied to that one platform: a new platform (iOS, macOS, ...) gets its own folder and reuses nothing from them, so anything platform-neutral belongs in `shared/`. `test/` mirrors this. (The native `android/` and `windows/` projects stay at the app root: Flutter expects them there.)

| Path | What |
|---|---|
| `lib/shared/ble/neoruler_protocol.dart` | Frames, checksum, decoding. Pure Dart; port this to another language if needed |
| `lib/shared/ble/neoruler_device.dart` | Bluetooth (universal_ble): scan, connect, request/reply, `measureOnce()` |
| `lib/shared/services/measure_service.dart` | State, unit/scale conversion, clipboard, history |
| `lib/shared/models/` | Data types: `Reading`, `Settings`, `LengthUnit`, `LinkState`, `ShareOptions` |
| `lib/shared/ui/` | Dark/orange UI; `app_window.dart` and `updates.dart` are the interfaces a platform implements for its window and app updates |
| `lib/shared/services/` | Also: share text, CSV export, the `Sharer` interface |
| `lib/platforms/android/` | The real share sheet (share_plus) |
| `lib/platforms/windows/` | The app window (no title bar, pin, minimize, close) and the in-app update from GitHub releases |
| `test/shared/neoruler_protocol_test.dart` | Protocol tests using frames captured from the real ruler |

## Run / build
```
flutter run -d windows
flutter build windows      # -> build\windows\x64\runner\Release\
flutter test
```
Windows needs Developer Mode on (Settings → System → For developers) to build plugins.

## Icons
After changing the logo, regenerate `assets/logo.png`, the Windows `.ico` and the Android launcher icons (needs Python with Pillow):
```
python tool/make_icons.py <logo image> .
```
