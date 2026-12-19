import 'package:flutter_test/flutter_test.dart';
import 'package:neoruler_app/shared/models/length_unit.dart';
import 'package:neoruler_app/shared/models/reading.dart';
import 'package:neoruler_app/shared/models/reading_selection.dart';

Reading reading(double mm) => Reading(mm, mm, LengthUnit.mm, 1, DateTime(2026));

void main() {
  final a = reading(1), b = reading(2), c = reading(3);
  final history = [a, b, c];

  test('starts inactive and empty', () {
    final s = ReadingSelection();
    expect(s.isActive, isFalse);
    expect(s.count, 0);
  });

  test('start enters selection mode, optionally with a first reading', () {
    expect((ReadingSelection()..start()).isActive, isTrue);
    final s = ReadingSelection()..start(first: b);
    expect(s.isActive, isTrue);
    expect(s.contains(b), isTrue);
    expect(s.count, 1);
  });

  test('toggle adds and removes; mode stays on when empty', () {
    final s = ReadingSelection()..start();
    s.toggle(a);
    s.toggle(c);
    expect(s.count, 2);
    s.toggle(a);
    s.toggle(c);
    expect(s.count, 0);
    expect(s.isActive, isTrue);
  });

  test('selectAll selects every reading given', () {
    final s = ReadingSelection()..start(first: a);
    s.selectAll(history);
    expect(s.count, 3);
    expect(history.every(s.contains), isTrue);
  });

  test('stop leaves selection mode and clears it', () {
    final s = ReadingSelection()..start(first: a);
    s.stop();
    expect(s.isActive, isFalse);
    expect(s.count, 0);
  });

  test('selectedIn keeps the order of the list, not the order of taps', () {
    final s = ReadingSelection()
      ..start(first: c)
      ..toggle(a);
    expect(s.selectedIn(history), [a, c]);
  });

  test('selectedIn ignores readings no longer in the list', () {
    final s = ReadingSelection()
      ..start(first: a)
      ..toggle(b);
    expect(s.selectedIn([b, c]), [b]);
  });

  test('notifies listeners on every change', () {
    final s = ReadingSelection();
    var calls = 0;
    s.addListener(() => calls++);
    s
      ..start()
      ..toggle(a)
      ..selectAll(history)
      ..stop();
    expect(calls, 4);
  });
}
