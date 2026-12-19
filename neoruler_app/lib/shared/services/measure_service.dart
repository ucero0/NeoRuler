import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ble/neoruler_device.dart';
import 'csv_export.dart';
import 'share_text.dart';
import 'sharer.dart';

/// connected   - green: session active, ready to measure
/// connecting  - blue, blinking: quick attempts (up to [MeasureService.quickAttempts])
/// unreachable - red: quick attempts failed; retries every 5 s
/// disconnected- grey: disconnected by the user; no retries
enum LinkState { connected, connecting, unreachable, disconnected }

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

class Settings {
  LengthUnit unit = LengthUnit.mm;
  double scale = 1; // drawing scale 1:N
  int decimals = 2;
  bool includeUnit = false; // in the clipboard text
  bool decimalComma = false;
  String? rulerId; // remembered ruler (BLE address); null = first NeoRuler found
  bool alwaysOnTop = false;
  ShareOptions share = const ShareOptions(); // what a shared text line contains

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    unit = LengthUnit.values[p.getInt('unit') ?? 0];
    scale = p.getDouble('scale') ?? 1;
    decimals = p.getInt('decimals') ?? 2;
    includeUnit = p.getBool('includeUnit') ?? false;
    decimalComma = p.getBool('decimalComma') ?? false;
    rulerId = p.getString('rulerId');
    alwaysOnTop = p.getBool('alwaysOnTop') ?? false;
    share = ShareOptions(
      includeName: p.getBool('shareName') ?? true,
      includeScale: p.getBool('shareScale') ?? true,
      includeDateTime: p.getBool('shareDateTime') ?? true,
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('unit', unit.index);
    await p.setDouble('scale', scale);
    await p.setInt('decimals', decimals);
    await p.setBool('includeUnit', includeUnit);
    await p.setBool('decimalComma', decimalComma);
    if (rulerId == null) { await p.remove('rulerId'); } else { await p.setString('rulerId', rulerId!); }
    await p.setBool('alwaysOnTop', alwaysOnTop);
    await p.setBool('shareName', share.includeName);
    await p.setBool('shareScale', share.includeScale);
    await p.setBool('shareDateTime', share.includeDateTime);
  }
}

/// App state shared by the UI.
class MeasureService extends ChangeNotifier {
  final device = NeoRulerDevice();
  final settings = Settings();
  final Sharer sharer;

  /// [sharer]: the platform's share sheet; none by default.
  MeasureService({this.sharer = const NoSharer()});

  LinkState link = LinkState.connecting;
  int? battery; // 0..4
  bool busy = false;
  String? error;
  final history = <Reading>[];
  Reading? get last => history.isEmpty ? null : history.first;

  Future<void>? _chain; // serialises measurements

  static const _historyKey = 'history';
  static const maxHistory = 200;

  Future<void> _loadHistory() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_historyKey);
    if (raw == null) return;
    try {
      for (final m in (jsonDecode(raw) as List).cast<Map<String, dynamic>>()) {
        final r = Reading.fromStore(m);
        if (r != null) history.add(r);
      }
    } catch (_) {/* corrupt store - start empty */}
  }

  Future<void> _saveHistory() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_historyKey, jsonEncode(history.map((r) => r.toStore()).toList()));
  }

  /// Sets (or clears, with '') the name of a measurement.
  Future<void> renameReading(Reading r, String name) async {
    r.name = name.trim();
    await _saveHistory();
    notifyListeners();
  }

  Future<void> deleteReading(Reading r) async {
    history.remove(r);
    await _saveHistory();
    notifyListeners();
  }

  /// Puts a deleted reading back (Undo).
  Future<void> restoreReading(Reading r, int index) async {
    history.insert(index.clamp(0, history.length), r);
    await _saveHistory();
    notifyListeners();
  }

  Future<void> init() async {
    await settings.load();
    await _loadHistory();
    device.onConnectionChanged = (c) {
      if (c) {
        link = LinkState.connected;
      } else {
        battery = null;
        if (_manualOff) {
          link = LinkState.disconnected;
        } else {
          // Lost the ruler (switched off, out of range): quick attempts again.
          _failures = 0;
          link = LinkState.connecting;
        }
      }
      notifyListeners();
    };
    unawaited(_autoConnectLoop());
  }

  // ---- Connection policy ----------------------------------------------------
  static const quickAttempts = 4;
  static const _quickGap = Duration(seconds: 1);
  static const _slowGap = Duration(seconds: 5);

  bool _stopped = false;
  bool _manualOff = false; // the user pressed Disconnect: no auto-reconnect
  int _failures = 0; // consecutive failed attempts
  Future<void>? _connecting;

  /// Address of the connected ruler, or the remembered one.
  String? get rulerId => device.deviceId ?? settings.rulerId;

  /// Blue: up to [quickAttempts] attempts 1 s apart. Then red: one attempt
  /// every 5 s until the ruler shows up. Grey (user disconnected): idle.
  /// Only the PC scans, so this costs the ruler no battery.
  Future<void> _autoConnectLoop() async {
    while (!_stopped) {
      if (_manualOff || link == LinkState.connected || _connecting != null) {
        await Future.delayed(const Duration(milliseconds: 500));
        continue;
      }
      try {
        await connect(silent: true);
      } catch (_) {/* counted in _connect */}
      if (link != LinkState.connected) {
        await Future.delayed(_failures < quickAttempts ? _quickGap : _slowGap);
      }
    }
  }

  /// Ends the ruler's measuring session (B6 00) and disconnects.
  /// Called when the app closes.
  Future<void> shutdown() async {
    _stopped = true;
    _manualOff = true;
    try {
      await device.disconnect().timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  /// Connects to the remembered ruler (or the first NeoRuler found).
  /// Concurrent callers share the same attempt.
  /// [silent]: background attempt - a failure is not shown as an error.
  Future<void> connect({bool silent = false}) {
    if (link == LinkState.connected && device.isConnected) return Future.value();
    return _connecting ??= _connect(silent).whenComplete(() => _connecting = null);
  }

  Future<void> _connect(bool silent) async {
    // Red stays red while it keeps retrying; otherwise show blue.
    link = _failures >= quickAttempts ? LinkState.unreachable : LinkState.connecting;
    if (!silent) error = null;
    notifyListeners();
    try {
      await device.connect(preferredId: settings.rulerId);
      _failures = 0;
      link = LinkState.connected;
      error = null;
      // Remember the ruler we are on, so the next start reconnects to it.
      if (settings.rulerId != device.deviceId) {
        await updateSettings((s) => s.rulerId = device.deviceId);
      }
      battery = device.lastBattery;
    } catch (e) {
      _failures++;
      link = _manualOff
          ? LinkState.disconnected
          : (_failures >= quickAttempts ? LinkState.unreachable : LinkState.connecting);
      if (!silent) error = e.toString();
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  /// "Retry now" / "Connect": back to the quick (blue) attempts.
  Future<void> retryNow() {
    _manualOff = false;
    _failures = 0;
    if (_connecting == null) {
      link = LinkState.connecting;
      notifyListeners();
    }
    return connect();
  }

  /// "Disconnect": ends the session (B6 00), disconnects, stops auto-reconnect.
  Future<void> disconnectByUser() async {
    _manualOff = true;
    await device.disconnect();
    link = LinkState.disconnected;
    battery = null;
    notifyListeners();
  }

  /// Switches to another ruler (picked in the device menu) and remembers it.
  Future<void> useRuler(String id) async {
    await updateSettings((s) => s.rulerId = id);
    if (device.isConnected && device.deviceId != id) {
      _manualOff = true; // keep the loop from reconnecting to the old one
      await device.disconnect();
    }
    await retryNow();
  }

  /// Nearby NeoRulers for the device menu.
  Future<List<NearbyRuler>> scanNearby() => device.scanNearby();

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
      // A click on Measure is an explicit wish to connect, even if the user
      // disconnected earlier or the ruler was unreachable.
      if (!device.isConnected) await retryNow();
      final mm = await device.measureOnce();
      final r = Reading(mm, convert(mm), settings.unit, settings.scale, DateTime.now());
      history.insert(0, r);
      if (history.length > maxHistory) history.removeLast();
      if (copy) await Clipboard.setData(ClipboardData(text: clipboardText(r)));
      unawaited(_saveHistory()); // after the copy, never in its way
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

  // ---- Sharing (mobile) -------------------------------------------------------

  /// Shared text always carries the unit: a bare number is ambiguous.
  ShareText get shareText => ShareText((r) => format(r, withUnit: true), options: settings.share);

  /// Opens the share sheet with one measurement. See [Sharer.share].
  Future<void> shareReading(Reading r, {Rect? origin}) => sharer.share(
        text: shareText.line(r),
        subject: ShareText.subject(DateTime.now()),
        origin: origin,
      );

  /// Opens the share sheet with [readings] (the history or a selection of
  /// it) as one message, in the order given.
  Future<void> shareReadings(List<Reading> readings, {Rect? origin}) {
    final now = DateTime.now();
    return sharer.share(
      text: shareText.list(readings, date: now),
      subject: ShareText.subject(now),
      origin: origin,
    );
  }

  /// Opens the share sheet with [readings] as a CSV file (US-5).
  Future<void> shareReadingsCsv(List<Reading> readings, {Rect? origin}) {
    final now = DateTime.now();
    final csv = CsvExport(decimals: settings.decimals, decimalComma: settings.decimalComma);
    return sharer.shareFile(
      bytes: CsvExport.encode(csv.build(readings)),
      fileName: CsvExport.fileName(now),
      mimeType: CsvExport.mimeType,
      subject: ShareText.subject(now),
      origin: origin,
    );
  }

  Future<void> updateSettings(void Function(Settings s) change) async {
    change(settings);
    await settings.save();
    notifyListeners();
  }
}
