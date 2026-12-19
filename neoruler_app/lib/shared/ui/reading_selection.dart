import 'package:flutter/foundation.dart';

import '../services/measure_service.dart';

/// Which readings the user picked to share (US-3).
///
/// Selection mode is explicit: it stays on with nothing selected, so the
/// user can start from "Choose measurements" and tick rows one by one.
class ReadingSelection extends ChangeNotifier {
  final _selected = <Reading>{};
  bool _active = false;

  bool get isActive => _active;
  int get count => _selected.length;
  bool contains(Reading r) => _selected.contains(r);

  /// Enters selection mode, with [first] already selected if given.
  void start({Reading? first}) {
    _active = true;
    if (first != null) _selected.add(first);
    notifyListeners();
  }

  void toggle(Reading r) {
    if (!_selected.remove(r)) _selected.add(r);
    notifyListeners();
  }

  void selectAll(Iterable<Reading> readings) {
    _selected.addAll(readings);
    notifyListeners();
  }

  /// Leaves selection mode and forgets the selection.
  void stop() {
    _active = false;
    _selected.clear();
    notifyListeners();
  }

  /// The selected readings in the order of [readings]; readings deleted
  /// since they were selected are left out.
  List<Reading> selectedIn(List<Reading> readings) => readings.where(_selected.contains).toList();
}
