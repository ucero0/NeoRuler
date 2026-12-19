import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neoruler_app/shared/services/measure_service.dart';
import 'package:neoruler_app/shared/ui/home/home_page.dart';
import 'package:neoruler_app/shared/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_app_window.dart';

Future<void> pumpHome(WidgetTester tester, {FakeAppWindow? window, MeasureService? svc}) async {
  await tester.pumpWidget(
      MaterialApp(theme: buildTheme(), home: HomePage(svc: svc ?? MeasureService(), window: window)));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('no window: no pin, minimize or close in the header', (tester) async {
    await pumpHome(tester);
    for (final tip in ['Always on top', 'Minimize', 'Close']) {
      expect(find.byTooltip(tip), findsNothing, reason: tip);
    }
  });

  testWidgets('with a window the header buttons act on it', (tester) async {
    final window = FakeAppWindow();
    final svc = MeasureService();
    await pumpHome(tester, window: window, svc: svc);

    await tester.tap(find.byTooltip('Always on top'));
    await tester.pump();
    expect(svc.settings.alwaysOnTop, isTrue);

    await tester.tap(find.byTooltip('Minimize'));
    await tester.tap(find.byTooltip('Close'));
    expect(window.calls, ['alwaysOnTop true', 'minimize', 'close']);
  });
}
