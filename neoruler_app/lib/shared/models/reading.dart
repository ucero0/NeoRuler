import 'length_unit.dart';

class Reading {
  final double mm; // real distance from the ruler
  final double value; // converted with unit + scale
  final LengthUnit unit;
  final double scale; // 1:N
  final DateTime time;
  String name; // optional label the user gives the measurement
  Reading(this.mm, this.value, this.unit, this.scale, this.time, {this.name = ''});

  /// Stored form (shared_preferences).
  Map<String, dynamic> toStore() => {
        'mm': mm,
        'value': value,
        'unit': unit.index,
        'scale': scale,
        'time': time.toIso8601String(),
        'name': name,
      };

  static Reading? fromStore(Map<String, dynamic> m) {
    try {
      return Reading(
        (m['mm'] as num).toDouble(),
        (m['value'] as num).toDouble(),
        LengthUnit.values[m['unit'] as int],
        (m['scale'] as num).toDouble(),
        DateTime.parse(m['time'] as String),
        name: (m['name'] as String?) ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}
