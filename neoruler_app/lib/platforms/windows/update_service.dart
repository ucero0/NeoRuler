import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../../shared/services/measure_service.dart';
import '../../shared/ui/updates.dart';
import 'update_dialog.dart';

/// A release version: major.minor.patch. A leading `v` and a `+build` suffix are ignored.
@immutable
class Version implements Comparable<Version> {
  final int major, minor, patch;
  const Version(this.major, this.minor, this.patch);

  static final _re = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:[+-].*)?$');

  static Version? parse(String s) {
    final m = _re.firstMatch(s.trim());
    if (m == null) return null;
    return Version(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  @override
  int compareTo(Version other) => major != other.major
      ? major.compareTo(other.major)
      : minor != other.minor
          ? minor.compareTo(other.minor)
          : patch.compareTo(other.patch);

  bool operator >(Version o) => compareTo(o) > 0;

  @override
  bool operator ==(Object other) => other is Version && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}

/// A published release that has a Windows installer.
@immutable
class ReleaseInfo {
  final Version version;
  final Uri installerUrl;
  final int installerSize;
  final String notes;
  final Uri pageUrl;
  const ReleaseInfo({
    required this.version,
    required this.installerUrl,
    required this.installerSize,
    required this.notes,
    required this.pageUrl,
  });
}

class UpdateException implements Exception {
  final String message;
  const UpdateException(this.message);
  @override
  String toString() => message;
}

class UpdateCancelled implements Exception {
  const UpdateCancelled();
}

const releasesPage = 'https://github.com/ucero0/NeoRuler/releases';
final latestReleaseApi =
    Uri.parse('https://api.github.com/repos/ucero0/NeoRuler/releases/latest');

/// Inno Setup switches: no wizard, close the running app, reopen it when done
/// (`/RELAUNCH=1` is read by `windows/installer/neoruler.iss`).
const installerArgs = ['/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CLOSEAPPLICATIONS', '/RELAUNCH=1'];

/// Installed with the setup (not the portable ZIP): the uninstaller sits next to the exe.
bool isInstalledCopy(Directory appDir) =>
    File('${appDir.path}${Platform.pathSeparator}unins000.exe').existsSync();

/// Reads GitHub's `releases/latest` JSON. Null unless it is a published, non-prerelease
/// release with a version tag and its `NeoRuler-Setup-<version>.exe` attached.
ReleaseInfo? parseLatestRelease(Object? json) {
  if (json is! Map) return null;
  if (json['draft'] == true || json['prerelease'] == true) return null;
  final tag = json['tag_name'];
  final version = tag is String ? Version.parse(tag) : null;
  if (version == null) return null;
  final assets = json['assets'];
  if (assets is! List) return null;
  final name = 'NeoRuler-Setup-$version.exe';
  for (final a in assets) {
    if (a is! Map || a['name'] != name) continue;
    final url = Uri.tryParse('${a['browser_download_url']}');
    final size = a['size'];
    if (url == null || size is! int || size <= 0) return null;
    final body = json['body'];
    return ReleaseInfo(
      version: version,
      installerUrl: url,
      installerSize: size,
      notes: body is String ? body.trim() : '',
      pageUrl: Uri.tryParse('${json['html_url']}') ?? Uri.parse(releasesPage),
    );
  }
  return null;
}

/// Opens a web page in the default browser.
Future<void> openUrl(Uri url) async {
  try {
    if (Platform.isWindows) {
      await Process.start('explorer.exe', [url.toString()]);
    } else if (Platform.isMacOS) {
      await Process.start('open', [url.toString()]);
    } else if (Platform.isLinux) {
      await Process.start('xdg-open', [url.toString()]);
    }
  } catch (_) {}
}

enum UpdatePhase { idle, downloading, installing, failed }

/// Checks GitHub for a newer desktop release and installs it.
class UpdateService extends ChangeNotifier implements Updates {
  final http.Client _client;
  final Duration timeout;

  /// The running version; null for builds that can't tell (no checks then).
  Version? current;

  /// False for the portable ZIP: there is no installer to run over it.
  bool installed = true;

  UpdateService({http.Client? client, this.current, this.timeout = const Duration(seconds: 10)})
      : _client = client ?? http.Client();

  static const checkEvery = Duration(hours: 6);
  static const _forceCheck = bool.fromEnvironment('NEORULER_FORCE_UPDATE_CHECK');
  Timer? _timer;

  ReleaseInfo? _available;
  ReleaseInfo? get available => _available;
  set available(ReleaseInfo? r) {
    _available = r;
    notifyListeners();
  }

  bool _dismissed = false;

  /// The update to show in the header: hidden after "Later" until the next start.
  ReleaseInfo? get visible => _dismissed ? null : _available;

  @override
  String? get currentVersion => current?.toString();

  @override
  String? get offeredVersion => visible?.version.toString();

  @override
  Future<void> show(BuildContext context, MeasureService svc) => showUpdateDialog(context, this, svc);

  void dismiss() {
    _dismissed = true;
    notifyListeners();
  }

  UpdatePhase phase = UpdatePhase.idle;
  double? progress; // 0..1 while downloading
  String? error;
  bool _cancel = false;

  /// Reads the running version, then (Windows release builds) checks now and every 6 hours.
  Future<void> start() async {
    try {
      current = Version.parse((await PackageInfo.fromPlatform()).version);
    } catch (_) {}
    if (Platform.isWindows) installed = isInstalledCopy(File(Platform.resolvedExecutable).parent);
    notifyListeners();
    if (!Platform.isWindows || !(kReleaseMode || _forceCheck)) return;
    unawaited(check());
    _timer = Timer.periodic(checkEvery, (_) => check());
  }

  /// Looks for a newer release. Any failure is ignored: the next check tries again.
  Future<void> check() async {
    final cur = current;
    if (cur == null) return;
    try {
      final res = await _client.get(latestReleaseApi, headers: {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'NeoRuler-desktop',
      }).timeout(timeout);
      if (res.statusCode != 200) {
        debugPrint('update check: HTTP ${res.statusCode}');
        return;
      }
      final r = parseLatestRelease(jsonDecode(res.body));
      if (r != null && r.version > cur) {
        available = r;
      } else if (r != null) {
        available = null;
      }
    } catch (e) {
      debugPrint('update check failed: $e');
    }
  }

  /// Downloads the installer into [dir]. Checks the size; deletes the file on any failure.
  Future<File> download(ReleaseInfo r, Directory dir,
      {void Function(double)? onProgress, bool Function()? cancelled}) async {
    await dir.create(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}NeoRuler-Setup-${r.version}.exe');
    IOSink? sink;
    try {
      final res = await _client.send(http.Request('GET', r.installerUrl)).timeout(timeout * 3);
      if (res.statusCode != 200) throw UpdateException('Download failed (HTTP ${res.statusCode}).');
      sink = file.openWrite();
      var got = 0;
      await for (final chunk in res.stream.timeout(const Duration(seconds: 30))) {
        if (cancelled?.call() ?? false) throw const UpdateCancelled();
        sink.add(chunk);
        got += chunk.length;
        onProgress?.call((got / r.installerSize).clamp(0, 1).toDouble());
      }
      await sink.close();
      sink = null;
      if (got != r.installerSize) {
        throw UpdateException('Download incomplete ($got of ${r.installerSize} bytes).');
      }
      return file;
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      if (file.existsSync()) await file.delete();
      if (e is UpdateException || e is UpdateCancelled) rethrow;
      throw UpdateException('Download failed: $e');
    }
  }

  /// Downloads, verifies, ends the ruler session ([shutdown]), starts the installer and exits.
  Future<void> updateNow(Future<void> Function() shutdown) async {
    final r = _available;
    if (r == null || phase == UpdatePhase.downloading || phase == UpdatePhase.installing) return;
    _cancel = false;
    phase = UpdatePhase.downloading;
    progress = 0;
    error = null;
    notifyListeners();
    try {
      final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}NeoRuler-update');
      final f = await download(r, dir, onProgress: (p) {
        progress = p;
        notifyListeners();
      }, cancelled: () => _cancel);
      phase = UpdatePhase.installing;
      notifyListeners();
      await shutdown();
      try {
        await Process.start(f.path, installerArgs, mode: ProcessStartMode.detached);
      } catch (e) {
        throw UpdateException('Could not start the installer ($e). Reopen NeoRuler to reconnect.');
      }
      exit(0);
    } on UpdateCancelled {
      phase = UpdatePhase.idle;
    } catch (e) {
      phase = UpdatePhase.failed;
      error = '$e';
    }
    progress = null;
    notifyListeners();
  }

  void cancel() => _cancel = true;

  @override
  void dispose() {
    _timer?.cancel();
    _client.close();
    super.dispose();
  }
}
