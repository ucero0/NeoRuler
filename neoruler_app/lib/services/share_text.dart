import 'measure_service.dart';
import 'text_format.dart';

/// What a shared line contains besides the value and its unit (US-6).
class ShareOptions {
  final bool includeName;
  final bool includeScale;
  final bool includeDateTime;

  const ShareOptions({this.includeName = true, this.includeScale = true, this.includeDateTime = true});

  ShareOptions copyWith({bool? includeName, bool? includeScale, bool? includeDateTime}) => ShareOptions(
        includeName: includeName ?? this.includeName,
        includeScale: includeScale ?? this.includeScale,
        includeDateTime: includeDateTime ?? this.includeDateTime,
      );
}

/// Builds the plain text sent when measurements are shared (mail, chat, ...).
///
/// Values are formatted by [formatValue], so the shared text follows the
/// user's decimals and decimal-comma settings; [options] picks the rest.
class ShareText {
  final String Function(Reading reading) formatValue;
  final ShareOptions options;

  const ShareText(this.formatValue, {this.options = const ShareOptions()});

  static const _title = 'NeoRuler measurements';

  /// Subject for mail apps, e.g. `NeoRuler measurements – 19/12/2026`.
  static String subject(DateTime date) => '$_title – ${_date(date)}';

  /// One measurement, e.g. `Wall A: 245.30 mm (scale 1:50) — 19/12/2026 10:42`.
  /// Parts turned off in [options], or empty (no name, scale 1:1), are left out.
  String line(Reading reading) {
    final name = options.includeName && reading.name.isNotEmpty ? '${reading.name}: ' : '';
    final scale = options.includeScale && reading.scale != 1 ? ' (scale 1:${plainNumber(reading.scale)})' : '';
    final when = options.includeDateTime ? ' — ${_date(reading.time)} ${_time(reading.time)}' : '';
    return '$name${formatValue(reading)}$scale$when';
  }

  /// A header line, a blank line, then one [line] per reading, in order.
  String list(List<Reading> readings, {required DateTime date}) =>
      [subject(date), '', ...readings.map(line)].join('\n');

  static String _date(DateTime t) => '${twoDigits(t.day)}/${twoDigits(t.month)}/${t.year}';

  static String _time(DateTime t) => '${twoDigits(t.hour)}:${twoDigits(t.minute)}';
}
