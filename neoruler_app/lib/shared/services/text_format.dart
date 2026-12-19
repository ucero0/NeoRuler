/// Small text helpers for the history, the share text and the CSV export.
library;

/// `50` rather than `50.0`; keeps real fractions such as `2.5`.
String plainNumber(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// `7` -> `07`, for dates and times.
String twoDigits(int n) => n.toString().padLeft(2, '0');
