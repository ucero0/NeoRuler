import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:universal_ble/universal_ble.dart';

import '../protocol/neoruler_protocol.dart';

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

  Future<void> _ensurePermissions() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      if (!await UniversalBle.hasPermissions()) {
        await UniversalBle.requestPermissions();
      }
    }
  }

  Future<String> _scan({Duration timeout = const Duration(seconds: 10)}) async {
    final state = await UniversalBle.getBluetoothAvailabilityState();
    if (state != AvailabilityState.poweredOn) {
      throw NeoRulerException('Bluetooth is off');
    }
    final found = Completer<String>();
    final sub = UniversalBle.scanStream.listen((d) {
      final name = d.name ?? d.rawName ?? '';
      if (name.toLowerCase() == NeoRulerUuids.deviceName.toLowerCase() && !found.isCompleted) {
        found.complete(d.deviceId);
      }
    });
    try {
      await UniversalBle.startScan();
      return await found.future.timeout(timeout,
          onTimeout: () => throw NeoRulerException(
              'NeoRuler not found - is it on and closed in the Meazor app?'));
    } finally {
      await sub.cancel();
      await UniversalBle.stopScan();
    }
  }

  Future<void> connect() async {
    if (_connected) return;
    await _ensurePermissions();
    _deviceId ??= await _scan();
    final id = _deviceId!;

    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await UniversalBle.connect(id, timeout: const Duration(seconds: 15));
        lastError = null;
        break;
      } catch (e) {
        lastError = e;
        await Future.delayed(const Duration(seconds: 2));
      }
    }
    if (lastError != null) {
      _deviceId = null; // rescan next time (address may have changed)
      throw NeoRulerException('Could not connect: $lastError');
    }

    await UniversalBle.discoverServices(id);
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await UniversalBle.requestMtu(id, 100);
      } catch (_) {/* frames are re-assembled anyway */}
    }

    _notifySub = UniversalBle.characteristicValueStream(id, NeoRulerUuids.notify)
        .listen(_onData);
    await UniversalBle.subscribeNotifications(id, NeoRulerUuids.service, NeoRulerUuids.notify);
    // The Meazor app waits 500 ms after enabling notifications.
    await Future.delayed(const Duration(milliseconds: 500));

    _connSub = UniversalBle.connectionStream(id).listen((c) {
      if (!c) _handleDisconnect();
    });
    _connected = true;
    onConnectionChanged?.call(true);
    await startSession();
  }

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

  void _onData(Uint8List data) {
    _log('<- ${String.fromCharCodes(data)}');
    final f = _assembler.add(data);
    if (f == null) return;
    final list = _waiters[f.no];
    if (list != null && list.isNotEmpty) {
      final c = list.removeAt(0);
      if (!c.isCompleted) c.complete(f);
    }
    // Unsolicited frames (e.g. B6 00 after the zero button) are ignored.
  }

  /// Sends a command and waits for the reply with the same command number.
  Future<Frame> request(String no, [String content = '',
      Duration timeout = const Duration(seconds: 3)]) async {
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

  Future<void> startSession() async {
    try {
      await request(Cmd.dataSwitch, '01', const Duration(milliseconds: 800));
    } on NeoRulerException {/* echo not always delivered on Windows */}
    _sessionOn = true;
    // Give the ruler a moment before the first B7 (an immediate B7 is sometimes missed).
    await Future.delayed(const Duration(milliseconds: 150));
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
      final f = await request(Cmd.readDistance, '', const Duration(milliseconds: 700));
      return distanceMm(f.content);
    } on NeoRulerException {
      _log('   no B7 reply - restarting session');
      await startSession();
      final f = await request(Cmd.readDistance, '', const Duration(milliseconds: 1500));
      return distanceMm(f.content);
    }
  }

  /// Battery level 0..4.
  Future<int> battery() async => batteryLevel((await request(Cmd.getBattery)).content);
}
