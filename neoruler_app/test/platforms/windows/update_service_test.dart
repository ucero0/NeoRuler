import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neoruler_app/platforms/windows/update_service.dart';

Map<String, dynamic> release(String tag,
        {bool draft = false, bool prerelease = false, List<Map<String, dynamic>>? assets}) =>
    {
      'tag_name': tag,
      'draft': draft,
      'prerelease': prerelease,
      'html_url': 'https://github.com/ucero0/NeoRuler/releases/tag/$tag',
      'body': '  ## What changed\n- faster  \n',
      'assets': assets ??
          [
            {
              'name': 'NeoRuler-Setup-${tag.substring(1)}.exe',
              'size': 1234,
              'browser_download_url': 'https://example.test/NeoRuler-Setup-${tag.substring(1)}.exe',
            },
            {'name': 'NeoRuler-${tag.substring(1)}-android.apk', 'size': 9, 'browser_download_url': 'x'},
          ],
    };

UpdateService service(http.Client client, {String current = '1.2.0'}) => UpdateService(
    client: client, current: Version.parse(current), timeout: const Duration(milliseconds: 200));

MockClient jsonClient(Object body, {int status = 200}) =>
    MockClient((_) async => http.Response(jsonEncode(body), status));

void main() {
  group('Version', () {
    test('parses tags and app versions', () {
      expect(Version.parse('v1.3.0'), const Version(1, 3, 0));
      expect(Version.parse('1.3.0+42'), const Version(1, 3, 0));
      expect(Version.parse('1.3'), isNull);
      expect(Version.parse('latest'), isNull);
      expect(Version.parse('v1.3.0').toString(), '1.3.0');
    });

    test('compares numerically', () {
      expect(Version.parse('1.10.0')! > Version.parse('1.9.0')!, isTrue);
      expect(Version.parse('2.0.0')! > Version.parse('1.99.99')!, isTrue);
      expect(Version.parse('1.2.1')! > Version.parse('1.2.0')!, isTrue);
      expect(Version.parse('1.2.0')! > Version.parse('1.2.0')!, isFalse);
    });
  });

  group('parseLatestRelease', () {
    test('reads a normal release', () {
      final r = parseLatestRelease(release('v1.3.0'))!;
      expect(r.version, const Version(1, 3, 0));
      expect(r.installerUrl, Uri.parse('https://example.test/NeoRuler-Setup-1.3.0.exe'));
      expect(r.installerSize, 1234);
      expect(r.notes, '## What changed\n- faster');
      expect(r.pageUrl.toString(), endsWith('/tag/v1.3.0'));
    });

    test('ignores drafts, prereleases and releases without the installer', () {
      expect(parseLatestRelease(release('v1.3.0', draft: true)), isNull);
      expect(parseLatestRelease(release('v1.3.0', prerelease: true)), isNull);
      expect(parseLatestRelease(release('v1.3.0', assets: [])), isNull);
      expect(parseLatestRelease({'tag_name': 'nightly', 'assets': []}), isNull);
      expect(parseLatestRelease('nope'), isNull);
    });
  });

  group('check', () {
    test('finds a newer release', () async {
      final s = service(jsonClient(release('v1.3.0')));
      var notified = 0;
      s.addListener(() => notified++);
      await s.check();
      expect(s.available?.version, const Version(1, 3, 0));
      expect(notified, greaterThan(0));
    });

    test('calls the GitHub latest-release endpoint', () async {
      Uri? asked;
      final s = service(MockClient((req) async {
        asked = req.url;
        return http.Response(jsonEncode(release('v1.3.0')), 200);
      }));
      await s.check();
      expect(asked.toString(), 'https://api.github.com/repos/ucero0/NeoRuler/releases/latest');
    });

    test('same or older release is not an update', () async {
      for (final tag in ['v1.2.0', 'v1.1.9']) {
        final s = service(jsonClient(release(tag)));
        await s.check();
        expect(s.available, isNull, reason: tag);
      }
    });

    test('fails silently on errors, rate limits, bad JSON and timeouts', () async {
      final clients = [
        jsonClient({'message': 'rate limited'}, status: 403),
        jsonClient({'message': 'too many'}, status: 429),
        MockClient((_) async => http.Response('{not json', 200)),
        MockClient((_) async => throw const SocketException('offline')),
        MockClient((_) async {
          await Future.delayed(const Duration(seconds: 1));
          return http.Response(jsonEncode(release('v1.3.0')), 200);
        }),
      ];
      for (final c in clients) {
        final s = service(c);
        await s.check();
        expect(s.available, isNull);
      }
    });

    test('a failed check keeps an update found earlier', () async {
      var fail = false;
      final s = service(MockClient((_) async => fail
          ? http.Response('', 500)
          : http.Response(jsonEncode(release('v1.3.0')), 200)));
      await s.check();
      fail = true;
      await s.check();
      expect(s.available?.version, const Version(1, 3, 0));
    });

    test('does nothing without a known current version (dev build)', () async {
      final s = UpdateService(client: jsonClient(release('v9.0.0')));
      await s.check();
      expect(s.available, isNull);
    });
  });

  test('dismiss hides the update until the next start', () {
    final s = service(jsonClient({}));
    s.available = parseLatestRelease(release('v1.3.0'));
    expect(s.visible, isNotNull);
    s.dismiss();
    expect(s.visible, isNull);
    expect(s.available, isNotNull);
  });

  group('download', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('neoruler_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    MockClient bytes(List<List<int>> chunks) => MockClient.streaming(
        (_, _) async => http.StreamedResponse(Stream.fromIterable(chunks), 200));

    ReleaseInfo info(int size) => parseLatestRelease(release('v1.3.0', assets: [
          {
            'name': 'NeoRuler-Setup-1.3.0.exe',
            'size': size,
            'browser_download_url': 'https://example.test/NeoRuler-Setup-1.3.0.exe',
          }
        ]))!;

    test('writes the installer and reports progress', () async {
      final s = service(bytes([List.filled(50, 1), List.filled(50, 2)]));
      final progress = <double>[];
      final f = await s.download(info(100), dir, onProgress: progress.add);
      expect(f.path, endsWith('NeoRuler-Setup-1.3.0.exe'));
      expect(f.lengthSync(), 100);
      expect(progress, [0.5, 1.0]);
    });

    test('a size mismatch deletes the file and fails', () async {
      final s = service(bytes([List.filled(60, 1)]));
      await expectLater(s.download(info(100), dir), throwsA(isA<UpdateException>()));
      expect(dir.listSync(), isEmpty);
    });

    test('an HTTP error fails without leaving a file', () async {
      final s = service(MockClient.streaming(
          (_, _) async => http.StreamedResponse(const Stream.empty(), 404)));
      await expectLater(s.download(info(100), dir), throwsA(isA<UpdateException>()));
      expect(dir.listSync(), isEmpty);
    });

    test('cancelling deletes the partial file', () async {
      final ctrl = StreamController<List<int>>();
      final s = service(MockClient.streaming(
          (_, _) async => http.StreamedResponse(ctrl.stream, 200)));
      var cancel = false;
      final f = s.download(info(100), dir, cancelled: () => cancel);
      ctrl.add(List.filled(10, 1));
      await Future.delayed(Duration.zero);
      cancel = true;
      ctrl.add(List.filled(10, 1));
      await expectLater(f, throwsA(isA<UpdateCancelled>()));
      await ctrl.close();
      expect(dir.listSync(), isEmpty);
    });
  });

  test('installer runs silently and relaunches the app', () {
    expect(installerArgs,
        ['/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CLOSEAPPLICATIONS', '/RELAUNCH=1']);
  });

  test('an installed copy has the Inno Setup uninstaller next to it', () {
    final dir = Directory.systemTemp.createTempSync('neoruler_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    expect(isInstalledCopy(dir), isFalse);
    File('${dir.path}${Platform.pathSeparator}unins000.exe').writeAsStringSync('');
    expect(isInstalledCopy(dir), isTrue);
  });
}
