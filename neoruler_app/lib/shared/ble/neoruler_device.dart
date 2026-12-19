import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:universal_ble/universal_ble.dart';

import '../protocol/neoruler_protocol.dart';

class NearbyRuler {
  final String id; // BLE address
  final String name;
  final int? rssi;
  const NearbyRuler(this.id, this.name, this.rssi);
}

class NeoRulerException implements Exception {
  final String message;
  NeoRulerException(this.message);
  @override
  String toString() => message;
}

/// Talks to one NeoRuler. Only asks the ruler for data when [measureOnce] is
/// called - no background polling, to spare the ruler's battery.
class NeoRulerDevice {
  String? _deviceId;
  bool _connected = false;
  StreamSubscription<Uint8List>? _notifySub;
  StreamSubscription<bool>? _connSub;
  final _assembler = FrameAssembler();
  final _waiters = <String, List<Completer<Frame>>>{};

  /// Recent protocol events with timestamps (served at GET /debug).
  final log = <String>[];
  final _clock = Stopwatch()..start();
  void _log(String s) {
    log.add('${(_clock.elapsedMilliseconds / 1000).toStringAsFixed(3)}s $s');
    if (log.length > 60) log.removeAt(0);
  }

  /// Called with false when the ruler drops the connection.
  void Function(bool connected)? onConnectionChanged;

  bool get isConnected => _connected;

  /// Address of the connected (or last used) ruler.
  String? get deviceId => _deviceId;

  Future<void> _ensurePermissions() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      if (!await UniversalBle.hasPermissions()) {
        await UniversalBle.requestPermissions();
      }
    }
  }

  // Only one scan at a time (auto-connect and the "Search" menu share it).
  Future<void> _scanLock = Future.value();
  Future<T> _withScanLock<T>(Future<T> Function() body) {
    final run = _scanLock.catchError((_) {}).then((_) => body());
    _scanLock = run.then((_) {}, onError: (_) {});
    return run;
  }

  static bool _isRuler(BleDevice d) =>
      (d.name ?? d.rawName ?? '').toLowerCase() == NeoRulerUuids.deviceName.toLowerCase();

  /// Scans for [duration] and returns every NeoRuler seen, strongest first.
  Future<List<NearbyRuler>> scanNearby({Duration duration = const Duration(seconds: 5)}) =>
      _withScanLock(() async {
        await _ensurePermissions();
        await _ensureBluetooth();
        final seen = <String, NearbyRuler>{};
        final sub = UniversalBle.scanStream.listen((d) {
          if (_isRuler(d)) {
            seen[d.deviceId] = NearbyRuler(d.deviceId, d.name ?? d.rawName ?? 'NeoRuler', d.rssi);
          }
        });
        try {
          await UniversalBle.startScan();
          await Future.delayed(duration);
        } finally {
          await sub.cancel();
          await UniversalBle.stopScan();
        }
        final list = seen.values.toList()
          ..sort((a, b) => (b.rssi ?? -999).compareTo(a.rssi ?? -999));
        return list;
      });

  /// Scans until the wanted ruler ([preferredId], or any NeoRuler if null)
  /// is seen, or [timeout] passes.
  Future<String> _scan(String? preferredId,
          {Duration timeout = const Duration(seconds: 6)}) =>
      _withScanLock(() async {
        await _ensureBluetooth();
        final found = Completer<String>();
        final want = preferredId == null ? null : UniversalBle.canonicalDeviceId(preferredId);
        final sub = UniversalBle.scanStream.listen((d) {
          if (!_isRuler(d) || found.isCompleted) return;
          if (want == null || UniversalBle.canonicalDeviceId(d.deviceId) == want) {
            found.complete(d.deviceId);
          }
        });
        try {
          await UniversalBle.startScan();
          return await found.future.timeout(timeout,
              onTimeout: () => throw NeoRulerException('Ruler not found'));
        } finally {
          await sub.cancel();
          await UniversalBle.stopScan();
        }
      });

  Future<void> _ensureBluetooth() async {
    var state = await UniversalBle.getBluetoothAvailabilityState();
    if (state != AvailabilityState.poweredOn && state != AvailabilityState.poweredOff) {
      // Right after start-up Windows may still report "unknown": wait for it.
      try {
        state = await UniversalBle.availabilityStream
            .firstWhere((s) => s == AvailabilityState.poweredOn || s == AvailabilityState.poweredOff)
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        state = await UniversalBle.getBluetoothAvailabilityState();
      }
    }
    if (state != AvailabilityState.poweredOn) {
      throw NeoRulerException('Bluetooth is off');
    }
  }

  /// ONE connection attempt (retries are MeasureService's job):
  ///  1. remembered ruler -> connect to its address directly (5 s). Fastest
  ///     path, and it also takes over a link Windows still holds.
  ///  2. otherwise / if that fails -> scan up to 6 s, then connect (10 s).
  Future<void> connect({String? preferredId}) async {
    if (_connected) return;
    await _ensurePermissions();
    await _ensureBluetooth();

    if (preferredId != null) {
      try {
        await _open(preferredId, const Duration(seconds: 5));
        return;
      } catch (e) {
        _log('   direct connect failed, scanning');
      }
    }
    final id = await _scan(preferredId);
    await _open(id, const Duration(seconds: 10));
  }

  /// Connects to [id] and prepares it (services, notifications, session).
  /// On any failure the link is closed again: a half-open link would keep the
  /// ruler "connected" (and silent) while the app thinks it is not.
  Future<void> _open(String id, Duration timeout) async {
    _deviceId = id;
    try {
      await UniversalBle.connect(id, timeout: timeout);
      await _setup(id);
    } catch (e) {
      _log('!! connect/setup $id failed: ${e.toString().split('\n').first}');
      await _notifySub?.cancel();
      _notifySub = null;
      try {
        await UniversalBle.disconnect(id);
      } catch (_) {}
      throw NeoRulerException('Could not connect: $e');
    }
  }

  /// A few tries, 1 s apart (Windows may need a moment after a link opens).
  Future<void> _retry(String what, Future<void> Function() step) async {
    for (var i = 0;; i++) {
      try {
        await step();
        return;
      } catch (e) {
        if (i >= 2) rethrow;
        _log('   $what not ready, retry ${i + 1}');
        await Future.delayed(const Duration(seconds: 1));
      }
    }
  }

  Future<void> _setup(String id) async {
    // Right after taking over a link left by another process, Windows can
    // answer "service not found" for a few seconds: retry before giving up.
    await _retry('discover services', () async {
      final services = await UniversalBle.discoverServices(id);
      if (!services.any((s) => s.uuid.toLowerCase().contains('fff0'))) {
        throw NeoRulerException('NeoRuler service not found');
      }
    });
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await UniversalBle.requestMtu(id, 100);
      } catch (_) {/* frames are re-assembled anyway */}
    }

    await _notifySub?.cancel();
    _notifySub = UniversalBle.characteristicValueStream(id, NeoRulerUuids.notify)
        .listen(_onData);
    await _retry('subscribe', () =>
        UniversalBle.subscribeNotifications(id, NeoRulerUuids.service, NeoRulerUuids.notify));
    // The Meazor app waits 500 ms after enabling notifications.
    await Future.delayed(const Duration(milliseconds: 500));

    await _connSub?.cancel();
    _connSub = UniversalBle.connectionStream(id).listen((c) {
      if (!c) _handleDisconnect();
    });
    _connected = true;
    // Battery first: the ruler does not answer `10` once a session is on.
    try {
      lastBattery = batteryLevel(
          (await request(Cmd.getBattery, '', const Duration(milliseconds: 1000))).content);
    } catch (_) {
      lastBattery = null;
    }
    onConnectionChanged?.call(true);
    await startSession();
  }

  /// Battery level 0..4, read when the connection opened.
  int? lastBattery;

  void _handleDisconnect() {
    if (!_connected) return;
    _connected = false;
    _sessionOn = false; // a new connection needs B6 01 again
    _notifySub?.cancel();
    _connSub?.cancel();
    for (final list in _waiters.values) {
      for (final c in list) {
        if (!c.isCompleted) c.completeError(NeoRulerException('Ruler disconnected'));
      }
    }
    _waiters.clear();
    onConnectionChanged?.call(false);
  }

  Future<void> disconnect() async {
    final id = _deviceId;
    if (id == null || !_connected) return;
    await endSession();
    try {
      await UniversalBle.disconnect(id);
    } finally {
      _handleDisconnect();
    }
  }

  String _lastRaw = '';
  int _lastRawAt = -1000;

  void _onData(Uint8List data) {
    // Windows can deliver the same notification twice (e.g. a stale
    // subscription left by a killed process): drop exact repeats within 50 ms.
    final raw = String.fromCharCodes(data);
    final now = _clock.elapsedMilliseconds;
    if (raw == _lastRaw && now - _lastRawAt < 50) return;
    _lastRaw = raw;
    _lastRawAt = now;
    _log('<- $raw');
    final f = _assembler.add(data);
    if (f == null) return;
    final list = _waiters[f.no];
    if (list != null && list.isNotEmpty) {
      final c = list.removeAt(0);
      if (!c.isCompleted) c.complete(f);
    }
    // Unsolicited frames (e.g. B6 00 after the zero button) are ignored.
  }

  // The ruler handles one command at a time: overlapping commands (e.g. the
  // battery query and a B7) can both go unanswered. So requests are queued.
  Future<void> _requestChain = Future.value();

  /// Sends a command and waits for the reply with the same command number.
  /// Requests are serialised (see [_requestChain]).
  Future<Frame> request(String no, [String content = '',
      Duration timeout = const Duration(seconds: 3)]) {
    final run = _requestChain.catchError((_) {}).then((_) => _request(no, content, timeout));
    _requestChain = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<Frame> _request(String no, String content, Duration timeout) async {
    if (!_connected) throw NeoRulerException('Not connected');
    final c = Completer<Frame>();
    (_waiters[no] ??= []).add(c);
    try {
      _log('-> $no$content write start');
      await UniversalBle.write(
          _deviceId!, NeoRulerUuids.service, NeoRulerUuids.write, buildFrame(no, content));
      _log('   $no$content write done');
      return await c.future.timeout(timeout,
          onTimeout: () => throw NeoRulerException('No reply from ruler ($no)'));
    } finally {
      _waiters[no]?.remove(c);
    }
  }

  // ---- Session mode -------------------------------------------------------
  // B6 01 starts a measuring session on the ruler; B6 00 ends it and sends the
  // ruler back to its selection screen. So: switch on once after connecting,
  // read B7 on every click, switch off only when the app closes.

  bool _sessionOn = false;

  Future<void>? _starting;

  /// Starts the session (B6 01). Concurrent callers share one start, so a
  /// click during start-up does not send B6 01 twice.
  Future<void> startSession() =>
      _starting ??= _startSession().whenComplete(() => _starting = null);

  Future<void> _startSession() async {
    try {
      await request(Cmd.dataSwitch, '01', const Duration(milliseconds: 800));
    } on NeoRulerException {/* echo not always delivered on Windows */}
    // Give the ruler a moment before the first B7 (an immediate B7 is sometimes missed).
    await Future.delayed(const Duration(milliseconds: 150));
    _sessionOn = true;
  }

  /// Ends the session (B6 00). Call only when the app closes.
  Future<void> endSession() async {
    if (!_connected || !_sessionOn) return;
    _sessionOn = false;
    try {
      await request(Cmd.dataSwitch, '00', const Duration(milliseconds: 800));
    } catch (_) {
      _log('!! switch-off not confirmed');
    }
  }

  /// One reading: a single B7 while the session is on (fastest path).
  /// If the ruler does not answer (e.g. it left data mode by itself), the
  /// session is switched on again and B7 is asked once more.
  /// Returns the real-world distance in mm.
  Future<double> measureOnce() async {
    if (!_sessionOn) await startSession();
    try {
      // Replies normally come in ~0.1 s, but on a busy/weak link they can take
      // >0.7 s; restarting the session too early costs much more than waiting.
      final f = await request(Cmd.readDistance, '', const Duration(milliseconds: 1500));
      return distanceMm(f.content);
    } on NeoRulerException {
      _log('   no B7 reply - restarting session');
      await startSession();
      final f = await request(Cmd.readDistance, '', const Duration(milliseconds: 1500));
      return distanceMm(f.content);
    }
  }
}
