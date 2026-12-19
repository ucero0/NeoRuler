# NeoRuler

Use a Hozo **NeoRuler** smart ruler from your own software over Bluetooth LE, without the Meazor app.

| Part | What |
|---|---|
| [docs/neoruler-ble-protocol.md](docs/neoruler-ble-protocol.md) | The ruler's BLE message protocol: UUIDs, frame format, commands |
| [neoruler.py](neoruler.py) | Python reference client (`bleak`): `info`, `listen`, `live`, `watch` |
| [explore.py](explore.py) | BLE explorer: scan, list services, log notifications |
| [neoruler_app/](neoruler_app/) | Flutter app (Windows and Android): one-click measure, copy to clipboard, history |
| [tools/](tools/) | Helpers used during reverse engineering |
| [captures/](captures/) | Text logs of tests against a real ruler |

## Quick start (Python)
```
pip install bleak
python neoruler.py info
python neoruler.py live 30
```
Close the Meazor app first: the ruler accepts one connection at a time.

## Download
Get the Windows installer (or a portable ZIP) from the [Releases](https://github.com/ucero0/NeoRuler/releases) page.

## Releasing
Push a version tag; GitHub Actions builds the app, the installer and the ZIP, and publishes the release:
```
git tag v1.2.0
git push origin v1.2.0
```
The release also gets a signed Android APK (`NeoRuler-<version>-android.apk`). One-time setup:
```
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
base64 -w0 upload-keystore.jks     # PowerShell: [Convert]::ToBase64String([IO.File]::ReadAllBytes("upload-keystore.jks"))
```
Add these repository secrets (Settings → Secrets and variables → Actions): `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. Keep the `.jks` file safe: losing it means users can't update the app.
For a local signed build, put `key.properties` in `neoruler_app/android/` (it is git-ignored).

Every push to `main` runs CI (analyze + tests + Android debug build). Workflows: [.github/workflows](.github/workflows); installer script: [neoruler_app/windows/installer/neoruler.iss](neoruler_app/windows/installer/neoruler.iss).

## How it reads
`B6 01` starts a measuring session; each `B7` returns the distance since the session started (or since the last zero press) in 0.01 mm; `B6 00` ends the session and returns the ruler to its selection screen. Details are in [docs/neoruler-ble-protocol.md](docs/neoruler-ble-protocol.md).

## Note
The protocol was worked out for interoperability with a ruler the author owns. No Hozo or Meazor code or binaries are included in this repository.
