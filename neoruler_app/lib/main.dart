import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'services/measure_service.dart';
import 'services/update_service.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final svc = MeasureService();
  await svc.init();
  final updates = UpdateService();

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    final window = WindowManager.instance.getCurrent();
    if (window != null) {
      window.title = 'NeoRuler';
      window.titleBarStyle = TitleBarStyle.hidden;
      window.setSize(const Size(440, 720).toNative(), false);
      window.minimumSize = const Size(400, 600).toNative();
      window.isAlwaysOnTop = svc.settings.alwaysOnTop;
      window.center();
      window.show();
      window.focus();

      // However the window is closed (X button, Alt+F4, taskbar): end the
      // ruler's session (B6 00) and disconnect first, then close.
      var closing = false;
      window.addListener((event) async {
        if (event is WindowCloseRequestedEvent && !closing) {
          event.request.cancel();
          closing = true;
          await svc.shutdown();
          window.close();
        }
      });
    }
  }

  runApp(NeoRulerApp(svc: svc, updates: updates));
  unawaited(updates.start()); // after the window shows; checks GitHub in the background
}

class NeoRulerApp extends StatelessWidget {
  final MeasureService svc;
  final UpdateService? updates;
  const NeoRulerApp({super.key, required this.svc, this.updates});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'NeoRuler',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: HomePage(svc: svc, updates: updates),
      );
}
