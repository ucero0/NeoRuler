# User stories: share measurements on mobile

Goal: on a phone, send measurements from the history to other people
through the apps they already use (mail, WhatsApp, ...).

The app opens the phone's standard share sheet (`share_plus`), so mail,
WhatsApp and every other installed app appear without code for each one.

Status: ✅ done · ⏳ planned

## Release 1: share as text

### US-1 Share one measurement ✅

*As a user on my phone, I want to share a single measurement from the
history, so I can quickly send one value to a colleague.*

- Each history row has a **Share** icon next to Copy (mobile only).
- It opens the phone's share sheet.
- The text is `<name>: <value> <unit> (scale 1:N) — <date> <time>`, for
  example `Wall A: 245.30 mm (scale 1:50) — 19/12/2026 10:42`.
- No name: the line starts with the value. Scale 1:1: no scale part.
- Uses the decimals and decimal-comma settings, and always includes the
  unit (a shared number without a unit is ambiguous).

### US-2 Share all measurements ✅

*As a user, I want to send many measurements in one message, so I don't
have to share them one by one.*

- A **Share all** button in the history header.
- Plain text: a header line (`NeoRuler measurements – 19/12/2026`), then one
  measurement per line, newest first, in the US-1 format.
- Disabled when the history is empty.

### US-4 Subject for email ✅

*As a user sending by email, I want a useful subject, so the recipient
knows what the message is.*

- The share carries the subject `NeoRuler measurements – <date>`.
  Mail apps use it, chat apps ignore it.

### US-7 Errors and empty states ✅

- Cancelling the share sheet does nothing and shows no error.
- If the share sheet cannot open, a short message says so.

### US-8 Mobile only ✅

- The share controls appear on Android and iOS only. Windows keeps its
  copy-based workflow.
- The extra icon fits on the Z Flip cover screen without overflow. Phones
  give each icon a 48 dp touch target, so below 420 dp of width the history
  hides its TIME column (the shared text still has the time).

### US-9 Tests ✅

- Unit tests for the share text: unit, decimal comma, scale, name, list.
- Widget tests: share controls shown on mobile, hidden on desktop, layout
  still fits small screens.

## Release 2

### US-3 Pick which measurements to share ✅

*As a user, I want to choose which measurements go into the message.*

- A long press on a row's value or time enters selection mode with that row
  ticked. **Share all → Choose measurements…** enters it with nothing ticked.
- While selecting, each row shows a checkbox and a tap anywhere on it
  toggles it. The header shows **Cancel**, a counter (`3 selected`),
  **Select all** and **Share selected** (disabled when nothing is ticked).
- Share selected asks text or CSV file and sends only the ticked rows, in
  history order, then leaves selection mode.
- Cancel or the phone's back button leaves selection mode and clears it.
- On phones the value's "mm real" tooltip opens with a tap, since a long
  press now selects.

### US-5 Share as a CSV file ✅

*As a user who emails measurements, I want them as a CSV file, so the
recipient can open them in Excel.*

- **Share all** asks **As text** or **As CSV file**. Sharing one row stays
  text: a one-line spreadsheet helps no one.
- Columns: name, value, unit, scale, mm (raw reading), date
  (`2026-12-19 10:42:05`).
- Separator `;` when the decimal comma is on, `,` otherwise. Cells with the
  separator, quotes or line breaks are quoted (RFC 4180, CRLF line ends).
- UTF-8 with a byte order mark, so Excel shows accented names.
- File name `neoruler_YYYYMMDD_HHMM.csv`. share_plus writes it to the app's
  cache folder, which the phone clears on its own.

## Release 3

### US-6 Choose the share format ✅

*As a user, I want to choose what the message contains (date, scale,
name).*

- A **Sharing** section in Settings (phones only) with three switches:
  **Include name**, **Include scale**, **Include date and time**. All on by
  default; saved like the other settings.
- The value and its unit are always included.
- An **Example** line under the switches shows the result as they change.
- The options apply to shared text (one row, all, or a selection). The CSV
  file keeps every column: a spreadsheet is better with all the data.
