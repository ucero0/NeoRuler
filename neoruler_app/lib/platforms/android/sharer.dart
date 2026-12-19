import 'dart:typed_data';
import 'dart:ui';

import 'package:share_plus/share_plus.dart';

import '../../shared/services/sharer.dart';

/// The real share sheet, through the `share_plus` package.
class SystemSharer implements Sharer {
  const SystemSharer();

  @override
  Future<void> share({required String text, required String subject, Rect? origin}) =>
      _open(ShareParams(text: text, subject: subject, sharePositionOrigin: origin));

  /// share_plus writes the bytes to the app's cache folder, which the
  /// phone clears on its own: no clean-up needed here.
  @override
  Future<void> shareFile({
    required List<int> bytes,
    required String fileName,
    required String mimeType,
    required String subject,
    Rect? origin,
  }) =>
      _open(ShareParams(
        files: [XFile.fromData(Uint8List.fromList(bytes), mimeType: mimeType, name: fileName)],
        fileNameOverrides: [fileName],
        subject: subject,
        sharePositionOrigin: origin,
      ));

  Future<void> _open(ShareParams params) async {
    // The result (shared, dismissed, app unknown) needs no action: a
    // dismissed sheet is the user's choice, not an error.
    try {
      await SharePlus.instance.share(params);
    } catch (_) {
      throw const ShareUnavailableException();
    }
  }
}
