import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'platforms/android/sharer.dart';
import 'platforms/windows/app_window.dart';
import 'platforms/windows/update_service.dart';
import 'shared/services/measure_service.dart';
import 'shared/services/sharer.dart';
import 'shared/ui/app_window.dart';
import 'shared/ui/home/home_page.dart';
import 'shared/ui/platform.dart';
import 'shared/ui/theme.dart';
import 'shared/ui/updates.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final svc = MeasureService(sharer: canShare ? const SystemSharer() : const NoSharer());
  await svc.init();
  // Releases ship a Windows installer only.
  final updates = Platform.isWindows ? UpdateService() : null;

  final window = Platform.isWindows ? WindowsAppWindow.open(svc) : null;

  runApp(NeoRulerApp(svc: svc, window: window, updates: updates));
  if (updates != null) unawaited(updates.start()); // after the window shows; checks GitHub in the background
}

class NeoRulerApp extends StatelessWidget {
  final MeasureService svc;
  final AppWindow? window;
  final Updates? updates;
  const NeoRulerApp({super.key, required this.svc, this.window, this.updates});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'NeoRuler',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: HomePage(svc: svc, window: window, updates: updates),
      );
}
