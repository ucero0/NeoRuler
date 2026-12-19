import 'package:material_ui/material_ui.dart';
import 'package:neoruler_app/shared/ui/app_window.dart';

/// Records what the header asks of the window.
class FakeAppWindow implements AppWindow {
  final calls = <String>[];

  @override
  set alwaysOnTop(bool on) => calls.add('alwaysOnTop $on');

  @override
  void minimize() => calls.add('minimize');

  @override
  void close() => calls.add('close');

  @override
  Widget dragArea(Widget child) => child;
}
