# Epic: In-app updates for the NeoRuler desktop app (Windows)

**Goal.** When a newer release is published on GitHub, the desktop app shows it in the
header. One click downloads the new installer and updates the app in place, then reopens it.

**How it works today.**
- `release.yml` publishes a GitHub release for each `v*` tag, with
  `NeoRuler-Setup-<version>.exe` (Inno Setup), a portable ZIP and an Android APK.
- The installer has a fixed `AppId`, so running a newer one upgrades in place.
  `CloseApplications=yes` closes a running NeoRuler first.
- The header (`lib/shared/ui/home_page.dart`) is: device chip · spacer · pin · settings · minimize · close.
- The app cannot read its own version at runtime yet. CI passes `--build-name <tag>`,
  but nothing in Dart reads it.

**Out of scope.** Android (APK sideload updates are a separate epic), macOS, Linux,
code signing, delta updates.

**Order.** US-1 → US-2 → US-3 → US-4 → US-5 are the minimum to ship. US-6 to US-9 make it robust.

---

## US-1 · The app knows its own version

**As a** user, **I want** to see which NeoRuler version I'm running, **so that** I know
whether I'm up to date and can report it in bug reports.

**Acceptance criteria**
- The running version (e.g. `1.2.0`) is read at runtime from the build. It is not a
  hard-coded constant. `package_info_plus` is one option.
- The version shows at the bottom of the Settings sheet, e.g. `NeoRuler 1.2.0`.
- A local `flutter run` build shows the `pubspec.yaml` version. Update checks treat it as
  a dev build (see US-2).

**Tests:** widget test that Settings shows the version from an injected value.

---

## US-2 · Check GitHub for a newer release

**As a** desktop user, **I want** the app to check quietly for a newer release, **so that**
I don't have to visit GitHub to find out.

**Acceptance criteria**
- On startup (after the window shows, without delaying it), and then every 6 hours while
  the app runs, the app calls
  `GET https://api.github.com/repos/ucero0/NeoRuler/releases/latest`.
- The tag (`v1.3.0`) is compared to the running version with semantic versioning:
  `1.10.0 > 1.9.0`, and a leading `v` is ignored.
- A release counts as an update only if it is newer, is not a draft or prerelease, and has
  an asset named `NeoRuler-Setup-<version>.exe`. A release whose Windows job is still
  uploading is ignored until the asset exists.
- Network errors, rate limits (HTTP 403/429), malformed JSON and timeouts (10 s) fail
  silently. They are logged, the user sees nothing, and the next scheduled check tries again.
- No check runs on Android or on dev builds (US-1), unless a debug flag forces it.
- The result (version, installer URL, size, release-notes URL) is exposed as state, e.g.
  `UpdateService.available`, that the UI listens to.

**Tests (written first):** unit tests for version comparison, and release JSON → result with
a fake HTTP client covering: newer, same, older, prerelease, missing asset, 403, timeout,
bad JSON.

---

## US-3 · "Update available" in the header

**As a** desktop user, **I want** to see in the header that a new version is out, **so that**
I notice it without it getting in the way of measuring.

**Acceptance criteria**
- When an update is available, a compact control appears in the header before the pin
  button: an orange download/upgrade icon, plus a short label `v1.3.0` if there is room.
- Tooltip: `NeoRuler 1.3.0 is available — click to update`.
- It is hidden when there is no update. The header layout is unchanged in that case, and
  still fits at the minimum window width and on short screens (see `layout_test.dart`).
- It does not take part in the header's drag-to-move area. Clicking it never starts a drag.
- Clicking it opens the update dialog (US-4).

**Tests:** widget tests: control absent with no update; present with the right tooltip when
there is one; header doesn't overflow at the minimum width with it showing.

---

## US-4 · Confirm before updating

**As a** user, **I want** to see what's new and confirm before the app restarts, **so that**
an update never interrupts a measurement by surprise.

**Acceptance criteria**
- The dialog shows the current version and the new one, plus the release notes: the body
  as plain text, trimmed, with a "View on GitHub" link.
- Buttons: **Update now**, **Later**, and **Skip this version** (see US-7).
- If the ruler is connected, the dialog warns that updating ends the ruler session and the
  app will reconnect after it restarts.
- For portable installs (US-6), **Update now** is replaced by **Download** (see US-6).

---

## US-5 · Download, install and restart in one click

**As a** user, **I want** "Update now" to do everything, **so that** I end up on the new
version without running an installer myself.

**Acceptance criteria**
- The installer downloads to `%TEMP%\NeoRuler-update\NeoRuler-Setup-<version>.exe`.
- Progress is shown, as a percentage of the asset size from the API, in the dialog or in
  the header control, and can be cancelled. Cancelling deletes the partial file.
- After the download, the file size must match the asset size. If a checksum is published
  (US-8), the SHA-256 must match too. On a mismatch the file is deleted and an error with
  **Retry** is shown.
- The app then:
  1. ends the ruler session cleanly, the same way the Close button does;
  2. starts the installer detached with
     `/SILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS /RELAUNCH=1`;
  3. exits.
- The installer keeps the user's install location and scope: per-user stays per-user, and
  all-users asks for UAC as it normally would. Settings (`shared_preferences`) are kept.
- When the install finishes, the new version starts by itself.
- **Installer change:** `neoruler.iss` relaunches the app after a silent install when
  `/RELAUNCH=1` is passed. The current `[Run]` entry has `skipifsilent`, so it doesn't run in
  silent mode. Add a second `[Run]` entry gated on a `Check:` function that reads the param.
- If the installer fails to start (blocked or missing), the app stays open and shows the
  error, with a link to the release page.

**Tests:** unit tests for the download and verify logic with a fake HTTP client (progress
events, size mismatch, cancel cleans up). Unit test for the installer command line. Manual
check on a real PC: install vX, publish vX+1, update from the header, and confirm the app
reopens on vX+1 with settings kept, both per-user and all-users.

---

## US-6 · Portable ZIP users aren't broken

**As a** user of the portable ZIP, **I want** the update button to do something sensible,
**so that** it doesn't install a second copy over my portable folder.

**Acceptance criteria**
- The app detects an installer-based install when `unins000.exe` exists next to
  `neoruler_app.exe`. Otherwise it treats the install as portable.
- Portable: the header still shows the update. In the dialog, **Download** opens the
  release page in the browser. No silent install.

**Tests:** unit test for install-type detection against a temp folder with and without
`unins000.exe`.

---

## US-7 · Dismiss or skip a version

**As a** user who doesn't want to update right now, **I want** to put it off or skip a
version, **so that** the header isn't nagging me.

**Acceptance criteria**
- **Later** hides the header control until the next app start.
- **Skip this version** saves the skipped version in settings. The control stays hidden for
  that version and comes back for any newer one.
- A Settings toggle, **Check for updates automatically** (default on), turns off the US-2
  checks.
- Settings has a **Check now** button that runs the check even if the version was skipped or
  automatic checks are off, and reports "You're up to date" or opens the dialog.

**Tests:** unit tests for the skip logic (skipped 1.3.0 → hidden for 1.3.0, shown for
1.3.1), and settings persistence round-trip.

---

## US-8 · Release publishes a checksum

**As a** maintainer, **I want** each release to include the installer's SHA-256, **so that**
the app can check that the download is intact.

**Acceptance criteria**
- `release.yml` writes `NeoRuler-Setup-<version>.exe.sha256` (hash + filename) and uploads it
  with the other assets.
- The app downloads it before the installer. If it is missing (older releases), the app
  falls back to the size check only.

---

## US-9 · Clean up after updating

**As a** user, **I want** leftover installers removed, **so that** updates don't fill my
temp folder.

**Acceptance criteria**
- On startup the app deletes `%TEMP%\NeoRuler-update\` if it holds installers for the
  version now running or older.
- After a successful update, the new version can show once in Settings, or as a brief
  snackbar: "Updated to 1.3.0".

---

## Open questions
1. **SmartScreen / unsigned builds.** Files downloaded by the app's own HTTP client don't get
   the "downloaded from the internet" mark, so SmartScreen shouldn't prompt. Antivirus may
   still flag an unsigned installer launched silently. Confirm on a clean PC before relying on it.
2. **Check interval.** 6 hours is a guess. Unauthenticated GitHub API calls are limited to 60
   an hour per IP, which is plenty here.
3. **Android.** Same header badge, but opening the APK download in the browser instead of
   installing? That would be its own story set.
