import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ble/neoruler_device.dart';

enum LinkState { disconnected, connecting, connected }

enum LengthUnit {
  mm('mm', 1),
  cm('cm', 10),
  m('m', 1000),
  inch('in', 25.4),
  ft('ft', 304.8);

  final String label;
  final double mmPerUnit;
  const LengthUnit(this.label, this.mmPerUnit);
}

class Reading {
  final double mm; // real distance from the ruler
  final double value; // converted with unit + scale
  final LengthUnit unit;
  final double scale; // 1:N
  final DateTime time;
  Reading(this.mm, this.value, this.unit, this.scale, this.time);

  Map<String, dynamic> toJson(String text) => {
        'mm': mm,
        'value': value,
        'unit': unit.label,
        'scale': '1:${_trim(scale)}',
        'text': text,
        'time': time.toIso8601String(),
      };
}

String _trim(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

class Settings {
  LengthUnit unit = LengthUnit.mm;
  double scale = 1; // drawing scale 1:N
  int decimals = 2;
  bool includeUnit = false; // in the clipboard text
  bool decimalComma = false;
  bool stayConnected = true; // false = disconnect after every measurement
  bool apiEnabled = true;
  bool apiLan = false; // listen on the network (for Android -> PC CAD)
  int apiPort = 8765;
  String apiToken = '';
  bool alwaysOnTop = false;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    unit = LengthUnit.values[p.getInt('unit') ?? 0];
    scale = p.getDouble('scale') ?? 1;
    decimals = p.getInt('decimals') ?? 2;
    includeUnit = p.getBool('includeUnit') ?? false;
    decimalComma = p.getBool('decimalComma') ?? false;
    stayConnected = p.getBool('stayConnected') ?? true;
    apiEnabled = p.getBool('apiEnabled') ?? true;
    apiLan = p.getBool('apiLan') ?? false;
    apiPort = p.getInt('apiPort') ?? 8765;
    apiToken = p.getString('apiToken') ?? '';
    alwaysOnTop = p.getBool('alwaysOnTop') ?? false;
    if (apiToken.isEmpty) {
      apiToken = (DateTime.now().microsecondsSinceEpoch % 1000000).toString().padLeft(6, '0');
      await p.setString('apiToken', apiToken);
    }
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('unit', unit.index);
    await p.setDouble('scale', scale);
    await p.setInt('decimals', decimals);
    await p.setBool('includeUnit', includeUnit);
    await p.setBool('decimalComma', decimalComma);
    await p.setBool('stayConnected', stayConnected);
    await p.setBool('apiEnabled', apiEnabled);
    await p.setBool('apiLan', apiLan);
    await p.setInt('apiPort', apiPort);
    await p.setString('apiToken', apiToken);
    await p.setBool('alwaysOnTop', alwaysOnTop);
  }
}

/// App state shared by the UI and the local API.
class MeasureService extends ChangeNotifier {
  final device = NeoRulerDevice();
  final settings = Settings();

  LinkState link = LinkState.disconnected;
  int? battery; // 0..4
  bool busy = false;
  String? error;
  final history = <Reading>[];
  Reading? get last => history.isEmpty ? null : history.first;

  Future<void>? _chain; // serialises measurements from UI and API

  Future<void> init() async {
    await settings.load();
    device.onConnectionChanged = (c) {
      link = c ? LinkState.connected : LinkState.disconnected;
      notifyListeners();
    };
    unawaited(connect().catchError((_) {}));
  }

  /// Ends the ruler's measuring session (B6 00) and disconnects.
  /// Called when the app closes.
  Future<void> shutdown() async {
    try {
      await device.disconnect().timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  Future<void> connect() async {
    if (link == LinkState.connected) return;
    link = LinkState.connecting;
    error = null;
    notifyListeners();
    try {
      await device.connect();
      link = LinkState.connected;
      try {
        battery = await device.battery();
      } catch (_) {}
    } catch (e) {
      link = LinkState.disconnected;
      error = e.toString();
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  double convert(double mm) => mm / settings.unit.mmPerUnit * settings.scale;

  String format(Reading r, {bool withUnit = false}) {
    var s = r.value.toStringAsFixed(settings.decimals);
    if (settings.decimalComma) s = s.replaceAll('.', ',');
    return withUnit ? '$s ${r.unit.label}' : s;
  }

  String clipboardText(Reading r) => format(r, withUnit: settings.includeUnit);

  /// Takes one measurement. Measurements are queued, never run in parallel.
  Future<Reading> measure({bool copy = true}) {
    final prev = _chain ?? Future.value();
    final next = prev.catchError((_) {}).then((_) => _measure(copy));
    _chain = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<Reading> _measure(bool copy) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      if (!device.isConnected) await connect();
      final mm = await device.measureOnce();
      final r = Reading(mm, convert(mm), settings.unit, settings.scale, DateTime.now());
      history.insert(0, r);
      if (history.length > 20) history.removeLast();
      if (copy) await Clipboard.setData(ClipboardData(text: clipboardText(r)));
      return r;
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> copyReading(Reading r) =>
      Clipboard.setData(ClipboardData(text: clipboardText(r)));

  Future<void> updateSettings(void Function(Settings s) change) async {
    change(settings);
    await settings.save();
    notifyListeners();
  }
}
