import 'dart:convert';
import 'dart:typed_data';

import '../models/reading.dart';
import 'text_format.dart';

/// Builds a CSV file of readings that Excel and other spreadsheets open.
///
/// With [decimalComma] numbers use `,` and cells are separated by `;`
/// (what spreadsheets expect in those locales); otherwise `.` and `,`.
class CsvExport {
  final int decimals;
  final bool decimalComma;

  const CsvExport({required this.decimals, required this.decimalComma});

  static const mimeType = 'text/csv';

  static const _header = ['name', 'value', 'unit', 'scale', 'mm', 'date'];
  static const _lineEnd = '\r\n'; // RFC 4180
  static const _byteOrderMark = [0xEF, 0xBB, 0xBF];

  String get _separator => decimalComma ? ';' : ',';

  /// A header row, then one row per reading, in the given order.
  String build(List<Reading> readings) =>
      [_header, ...readings.map(_cells)].map(_row).map((row) => '$row$_lineEnd').join();

  /// UTF-8 bytes with a byte order mark, so Excel shows accented names.
  static Uint8List encode(String csv) => Uint8List.fromList([..._byteOrderMark, ...utf8.encode(csv)]);

  /// For example `neoruler_20261219_1042.csv`.
  static String fileName(DateTime t) =>
      'neoruler_${t.year}${twoDigits(t.month)}${twoDigits(t.day)}_${twoDigits(t.hour)}${twoDigits(t.minute)}.csv';

  List<String> _cells(Reading r) => [
        r.name,
        _decimal(r.value.toStringAsFixed(decimals)),
        r.unit.label,
        _decimal(plainNumber(r.scale)),
        _decimal(r.mm.toStringAsFixed(2)),
        _dateTime(r.time),
      ];

  String _row(List<String> cells) => cells.map(_escape).join(_separator);

  /// Quotes a cell that holds the separator, a quote or a line break.
  String _escape(String cell) {
    final needsQuotes = cell.contains(_separator) || cell.contains('"') || cell.contains('\n') || cell.contains('\r');
    return needsQuotes ? '"${cell.replaceAll('"', '""')}"' : cell;
  }

  String _decimal(String number) => decimalComma ? number.replaceAll('.', ',') : number;

  static String _dateTime(DateTime t) =>
      '${t.year}-${twoDigits(t.month)}-${twoDigits(t.day)} ${twoDigits(t.hour)}:${twoDigits(t.minute)}:${twoDigits(t.second)}';
}
