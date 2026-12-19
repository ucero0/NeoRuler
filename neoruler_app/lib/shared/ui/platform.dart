import 'dart:io';

import 'package:flutter/foundation.dart';

/// Only phones have a share sheet (mail, WhatsApp, ...). Read on each build,
/// so tests can override the platform.
bool get canShare => defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

/// Windows, Linux or macOS: a resizable window instead of a full screen.
bool get isDesktop => Platform.isWindows || Platform.isLinux || Platform.isMacOS;
