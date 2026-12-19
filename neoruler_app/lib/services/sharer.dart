import 'dart:ui';

import 'package:share_plus/share_plus.dart';

/// Thrown when the phone cannot open a share sheet.
class ShareUnavailableException implements Exception {
  const ShareUnavailableException();

  @override
  String toString() => 'Sharing is not available on this device';
}

/// Hands text to the phone's share sheet (mail, WhatsApp, ...).
///
/// An interface so tests can record what would be shared.
abstract interface class Sharer {
  /// [origin]: the on-screen area of the control that was tapped; iPad
  /// anchors its share popover there.
  ///
  /// Completes normally when the user shares or cancels.
  /// Throws [ShareUnavailableException] when no share sheet can be shown.
  Future<void> share({required String text, required String subject, Rect? origin});
}

/// The real share sheet, through the `share_plus` package.
class SystemSharer implements Sharer {
  const SystemSharer();

  @override
  Future<void> share({required String text, required String subject, Rect? origin}) async {
    // The result (shared, dismissed, app unknown) needs no action: a
    // dismissed sheet is the user's choice, not an error.
    try {
      await SharePlus.instance.share(
        ShareParams(text: text, subject: subject, sharePositionOrigin: origin),
      );
    } catch (_) {
      throw const ShareUnavailableException();
    }
  }
}
