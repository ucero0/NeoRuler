import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../services/measure_service.dart';

/// Small HTTP API for CAD plugins (SolidWorks, SolidCraft, scripts).
///
///   GET /status              -> {"connected": true, "battery": 4, ...}
///   GET /measure[?copy=1]    -> takes ONE reading from the ruler
///   GET /last                -> last reading, does not touch the ruler
///
/// Default: only this computer (127.0.0.1). With "network access" on
/// (meant for the Android app), it listens on all interfaces and every
/// request must carry ?token=<code shown in the app>.
class LocalApi {
  final MeasureService service;
  final _servers = <HttpServer>[];
  String? lastError;

  LocalApi(this.service);

  bool get running => _servers.isNotEmpty;
  int? get port => _servers.isEmpty ? null : _servers.first.port;

  /// Listens on IPv4 AND IPv6: Windows resolves "localhost" to ::1 first,
  /// and an IPv4-only server costs every request a ~2 s fallback.
  Future<void> start() async {
    await stop();
    final s = service.settings;
    if (!s.apiEnabled) return;
    final addresses = s.apiLan
        ? [InternetAddress.anyIPv4, InternetAddress.anyIPv6]
        : [InternetAddress.loopbackIPv4, InternetAddress.loopbackIPv6];
    final errors = <String>[];
    for (final a in addresses) {
      try {
        final server = await HttpServer.bind(a, s.apiPort, v6Only: true);
        server.listen(_handle);
        _servers.add(server);
      } catch (e) {
        errors.add('$a: $e');
      }
    }
    lastError = _servers.isEmpty ? 'API could not start on port ${s.apiPort}: ${errors.join('; ')}' : null;
  }

  Future<void> stop() async {
    for (final server in _servers) {
      await server.close(force: true);
    }
    _servers.clear();
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    res.headers
      ..contentType = ContentType.json
      ..set('Access-Control-Allow-Origin', '*');
    try {
      final s = service.settings;
      final remote = req.connectionInfo?.remoteAddress;
      final isLocal = remote == null || remote.isLoopback;
      if (!isLocal && req.uri.queryParameters['token'] != s.apiToken) {
        return await _send(res, 401, {'error': 'missing or wrong token'});
      }
      if (req.method != 'GET') {
        return await _send(res, 405, {'error': 'use GET'});
      }
      switch (req.uri.path) {
        case '/status':
          return await _send(res, 200, {
            'connected': service.link == LinkState.connected,
            'state': service.link.name,
            'ruler': service.rulerId,
            'battery': service.battery,
            'unit': s.unit.label,
            'scale': '1:${s.scale}',
            'decimals': s.decimals,
          });
        case '/measure':
          final copy = req.uri.queryParameters['copy'] == '1';
          final r = await service.measure(copy: copy);
          return await _send(res, 200, r.toJson(service.format(r)));
        case '/debug':
          return await _send(res, 200, {'log': service.device.log});
        case '/last':
          final r = service.last;
          if (r == null) return await _send(res, 404, {'error': 'no reading yet'});
          return await _send(res, 200, r.toJson(service.format(r)));
        default:
          return await _send(res, 404, {
            'error': 'unknown path',
            'endpoints': ['/status', '/measure', '/last'],
          });
      }
    } catch (e) {
      return await _send(res, 503, {'error': e.toString()});
    }
  }

  Future<void> _send(HttpResponse res, int code, Map<String, dynamic> body) async {
    res.statusCode = code;
    res.write(jsonEncode(body));
    await res.close();
  }
}
