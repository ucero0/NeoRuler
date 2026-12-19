import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'platforms/android/sharer.dart';
import 'platforms/windows/update_service.dart';
import 'shared/services/measure_service.dart';
import 'shared/services/sharer.dart';
import 'shared/ui/home_page.dart';
import 'shared/ui/platform.dart';
import 'shared/ui/theme.dart';
import 'shared/ui/updates.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final svc = MeasureService(sharer: canShare ? const SystemSharer() : const NoSharer());
  await svc.init();
  // Releases ship a Windows installer only.
  final updates = Platform.isWindows ? UpdateService() : null;

  if (isDesktop) {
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
  if (updates != null) unawaited(updates.start()); // after the window shows; checks GitHub in the background
}

class NeoRulerApp extends StatelessWidget {
  final MeasureService svc;
  final Updates? updates;
  const NeoRulerApp({super.key, required this.svc, this.updates});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'NeoRuler',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: HomePage(svc: svc, updates: updates),
      );
}
