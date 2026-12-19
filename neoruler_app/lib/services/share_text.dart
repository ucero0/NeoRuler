import 'measure_service.dart';

/// Builds the plain text sent when measurements are shared (mail, chat, ...).
///
/// Values are formatted by [formatValue], so the shared text follows the
/// user's decimals and decimal-comma settings.
class ShareText {
  final String Function(Reading reading) formatValue;

  const ShareText(this.formatValue);

  static const _title = 'NeoRuler measurements';

  /// Subject for mail apps, e.g. `NeoRuler measurements – 19/12/2026`.
  static String subject(DateTime date) => '$_title – ${_date(date)}';

  /// One measurement, e.g. `Wall A: 245.30 mm (scale 1:50) — 19/12/2026 10:42`.
  String line(Reading reading) {
    final name = reading.name.isEmpty ? '' : '${reading.name}: ';
    final scale = reading.scale == 1 ? '' : ' (scale 1:${_number(reading.scale)})';
    return '$name${formatValue(reading)}$scale — ${_date(reading.time)} ${_time(reading.time)}';
  }

  /// A header line, a blank line, then one [line] per reading, in order.
  String list(List<Reading> readings, {required DateTime date}) =>
      [subject(date), '', ...readings.map(line)].join('\n');

  static String _date(DateTime t) => '${_two(t.day)}/${_two(t.month)}/${t.year}';

  static String _time(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// `50` rather than `50.0`; keeps real fractions such as `2.5`.
  static String _number(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}
