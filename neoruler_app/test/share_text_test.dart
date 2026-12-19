import 'package:flutter_test/flutter_test.dart';
import 'package:neoruler_app/services/measure_service.dart';
import 'package:neoruler_app/services/share_text.dart';

/// Formats values the way the app does with 2 decimals and a decimal point.
String twoDecimals(Reading r) => '${r.value.toStringAsFixed(2)} ${r.unit.label}';

Reading reading(double value, {double scale = 1, String name = '', DateTime? time}) =>
    Reading(value, value, LengthUnit.mm, scale, time ?? DateTime(2026, 12, 19, 10, 42), name: name);

void main() {
  const text = ShareText(twoDecimals);

  group('US-1 one measurement', () {
    test('value, unit, date and time', () {
      expect(text.line(reading(245.3)), '245.30 mm — 19/12/2026 10:42');
    });

    test('starts with the name when there is one', () {
      expect(text.line(reading(245.3, name: 'Wall A')), 'Wall A: 245.30 mm — 19/12/2026 10:42');
    });

    test('adds the scale when it is not 1:1', () {
      expect(text.line(reading(245.3, scale: 50)), '245.30 mm (scale 1:50) — 19/12/2026 10:42');
      expect(text.line(reading(245.3, scale: 2.5)), '245.30 mm (scale 1:2.5) — 19/12/2026 10:42');
    });

    test('pads day, month, hour and minute', () {
      expect(text.line(reading(1, time: DateTime(2027, 1, 2, 3, 4))), '1.00 mm — 02/01/2027 03:04');
    });

    test('uses the value formatter it was given (decimal comma)', () {
      final comma = ShareText((r) => '${r.value.toStringAsFixed(1).replaceAll('.', ',')} ${r.unit.label}');
      expect(comma.line(reading(2.25)), startsWith('2,3 mm'));
    });
  });

  group('US-2 all measurements', () {
    test('header line, then one line per measurement in the given order', () {
      final message = text.list(
        [reading(2, name: 'B'), reading(1, name: 'A')],
        date: DateTime(2026, 12, 19),
      );
      expect(
        message,
        'NeoRuler measurements – 19/12/2026\n'
        '\n'
        'B: 2.00 mm — 19/12/2026 10:42\n'
        'A: 1.00 mm — 19/12/2026 10:42',
      );
    });
  });

  group('US-4 email subject', () {
    test('names the app and the date', () {
      expect(ShareText.subject(DateTime(2026, 12, 19, 23, 59)), 'NeoRuler measurements – 19/12/2026');
    });
  });
}
