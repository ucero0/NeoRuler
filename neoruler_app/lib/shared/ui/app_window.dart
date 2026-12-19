import 'package:material_ui/material_ui.dart';

/// The app's own window, as the shared UI sees it. A platform that runs the
/// app in a window implements this (Windows: `lib/platforms/windows/`);
/// elsewhere the UI gets null: no pin, minimize or close in the header, and
/// the header keeps clear of the phone's status bar.
abstract interface class AppWindow {
  set alwaysOnTop(bool on);

  void minimize();

  /// Asks the window to close; the platform ends the ruler session first.
  void close();

  /// Wraps the header so dragging it moves the window.
  Widget dragArea(Widget child);
}
