import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../shared/services/measure_service.dart';
import '../../shared/ui/app_window.dart';

/// The NeoRuler window on Windows: no system title bar (the header replaces
/// it), a fixed starting size, and the ruler session ended before it closes.
class WindowsAppWindow implements AppWindow {
  final Window _window;
  WindowsAppWindow._(this._window);

  /// Sets up and shows the main window; null if there is none.
  static WindowsAppWindow? open(MeasureService svc) {
    final window = WindowManager.instance.getCurrent();
    if (window == null) return null;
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
    return WindowsAppWindow._(window);
  }

  @override
  set alwaysOnTop(bool on) => _window.isAlwaysOnTop = on;

  @override
  void minimize() => _window.minimize();

  @override
  void close() => _window.close();

  @override
  Widget dragArea(Widget child) => DragToMoveArea(child: child);
}
