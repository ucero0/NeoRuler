import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'api/local_api.dart';
import 'services/measure_service.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final svc = MeasureService();
  await svc.init();
  final api = LocalApi(svc);
  await api.start();

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    final window = WindowManager.instance.getCurrent();
    if (window != null) {
      window.title = 'NeoRuler';
      window.titleBarStyle = TitleBarStyle.hidden;
      window.setSize(const Size(380, 600).toNative(), false);
      window.minimumSize = const Size(340, 520).toNative();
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
          await api.stop();
          await svc.shutdown();
          window.close();
        }
      });
    }
  }

  runApp(NeoRulerApp(svc: svc, api: api));
}

class NeoRulerApp extends StatelessWidget {
  final MeasureService svc;
  final LocalApi api;
  const NeoRulerApp({super.key, required this.svc, required this.api});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'NeoRuler',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: HomePage(svc: svc, api: api),
      );
}
