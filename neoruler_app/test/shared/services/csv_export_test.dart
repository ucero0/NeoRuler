import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:neoruler_app/shared/models/length_unit.dart';
import 'package:neoruler_app/shared/models/reading.dart';
import 'package:neoruler_app/shared/services/csv_export.dart';

Reading reading(double mm, {double scale = 1, String name = '', LengthUnit unit = LengthUnit.mm}) =>
    Reading(mm, mm / unit.mmPerUnit * scale, unit, scale, DateTime(2026, 12, 19, 10, 42, 5), name: name);

void main() {
  group('US-5 CSV content', () {
    test('header, then one row per reading in the given order, CRLF line ends', () {
      const csv = CsvExport(decimals: 2, decimalComma: false);
      expect(
        csv.build([reading(245.3, name: 'Wall A'), reading(1)]),
        'name,value,unit,scale,mm,date\r\n'
        'Wall A,245.30,mm,1,245.30,2026-12-19 10:42:05\r\n'
        ',1.00,mm,1,1.00,2026-12-19 10:42:05\r\n',
      );
    });

    test('value follows unit, scale and the decimals setting; mm stays raw', () {
      const csv = CsvExport(decimals: 1, decimalComma: false);
      final row = csv.build([reading(25, scale: 50, unit: LengthUnit.cm)]).split('\r\n')[1];
      expect(row, ',125.0,cm,50,25.00,2026-12-19 10:42:05');
    });

    test('decimal comma uses ";" as separator', () {
      const csv = CsvExport(decimals: 2, decimalComma: true);
      expect(
        csv.build([reading(2.5, scale: 2.5)]),
        'name;value;unit;scale;mm;date\r\n'
        ';6,25;mm;2,5;2,50;2026-12-19 10:42:05\r\n',
      );
    });

    test('quotes names that contain the separator, quotes or line breaks', () {
      const csv = CsvExport(decimals: 0, decimalComma: false);
      String nameCell(String name) => csv.build([reading(1, name: name)]).split('\r\n')[1].split(',1,mm')[0];

      expect(nameCell('Door, left'), '"Door, left"');
      expect(nameCell('6" pipe'), '"6"" pipe"');
      expect(nameCell('two\nlines'), '"two\nlines"');
      expect(nameCell('plain'), 'plain');
    });

    test('a name with ";" is quoted only when ";" is the separator', () {
      const comma = CsvExport(decimals: 0, decimalComma: true);
      expect(comma.build([reading(1, name: 'a;b')]).split('\r\n')[1], startsWith('"a;b";'));
      const point = CsvExport(decimals: 0, decimalComma: false);
      expect(point.build([reading(1, name: 'a;b')]).split('\r\n')[1], startsWith('a;b,'));
    });
  });

  group('US-5 CSV file', () {
    test('bytes are UTF-8 with a BOM, so Excel shows accents in names', () {
      final bytes = CsvExport.encode('name\r\nPared ñ\r\n');
      expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
      expect(utf8.decode(bytes.skip(3).toList()), 'name\r\nPared ñ\r\n');
    });

    test('file name carries date and time', () {
      expect(CsvExport.fileName(DateTime(2026, 1, 2, 3, 4, 59)), 'neoruler_20260102_0304.csv');
    });
  });
}
