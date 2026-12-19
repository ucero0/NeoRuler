import 'dart:ui';

/// Thrown when no share sheet can be shown (e.g. on Windows).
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

  /// Shares [bytes] as a file named [fileName]. Same rules as [share].
  Future<void> shareFile({
    required List<int> bytes,
    required String fileName,
    required String mimeType,
    required String subject,
    Rect? origin,
  });
}

/// For platforms without a share sheet: every share fails with
/// [ShareUnavailableException].
class NoSharer implements Sharer {
  const NoSharer();

  @override
  Future<void> share({required String text, required String subject, Rect? origin}) =>
      Future.error(const ShareUnavailableException());

  @override
  Future<void> shareFile({
    required List<int> bytes,
    required String fileName,
    required String mimeType,
    required String subject,
    Rect? origin,
  }) =>
      Future.error(const ShareUnavailableException());
}
