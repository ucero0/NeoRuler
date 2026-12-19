import 'package:flutter/widgets.dart';

import '../services/measure_service.dart';

/// App updates, as the shared UI sees them. A platform that can update the
/// app implements this (Windows: `lib/platforms/windows/`); elsewhere the UI
/// gets null and shows no update controls.
abstract interface class Updates implements Listenable {
  /// The running version, e.g. `1.2.0`, shown in settings; null if unknown.
  String? get currentVersion;

  /// A newer version to offer in the header; null hides the control.
  String? get offeredVersion;

  /// Opens the platform's update dialog.
  Future<void> show(BuildContext context, MeasureService svc);
}
