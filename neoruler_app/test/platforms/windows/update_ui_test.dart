import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neoruler_app/platforms/windows/update_service.dart';
import 'package:neoruler_app/shared/services/measure_service.dart';
import 'package:neoruler_app/shared/ui/home/home_page.dart';
import 'package:neoruler_app/shared/ui/theme.dart';

import '../../shared/ui/fake_app_window.dart';
import 'package:neoruler_app/shared/models/link_state.dart';

const tip = 'NeoRuler 1.3.0 is available — click to update';

UpdateService updates({bool withUpdate = true}) {
  final u = UpdateService(current: const Version(1, 2, 0));
  if (withUpdate) {
    u.available = ReleaseInfo(
      version: const Version(1, 3, 0),
      installerUrl: Uri.parse('https://example.test/NeoRuler-Setup-1.3.0.exe'),
      installerSize: 100,
      notes: '- Faster reconnect',
      pageUrl: Uri.parse('https://github.com/ucero0/NeoRuler/releases/tag/v1.3.0'),
    );
  }
  return u;
}

Future<void> pumpHome(WidgetTester tester, UpdateService u,
    {MeasureService? svc, Size size = const Size(440, 720)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
      theme: buildTheme(), home: HomePage(svc: svc ?? MeasureService(), window: FakeAppWindow(), updates: u)));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('no header control without an update', (tester) async {
    await pumpHome(tester, updates(withUpdate: false));
    expect(find.byTooltip(tip), findsNothing);
  });

  testWidgets('header shows the update with its version when there is room', (tester) async {
    await pumpHome(tester, updates(), size: const Size(520, 720));
    expect(find.byTooltip(tip), findsOneWidget);
    expect(find.text('v1.3.0'), findsOneWidget);
  });

  testWidgets('narrow window shows only the update icon', (tester) async {
    await pumpHome(tester, updates(), size: const Size(400, 600));
    expect(find.byTooltip(tip), findsOneWidget);
    expect(find.text('v1.3.0'), findsNothing);
  });

  // 400 x 600 is the desktop window's minimum size; phones never check for updates.
  for (final size in const [Size(400, 600), Size(440, 720)]) {
    testWidgets('header with the update fits $size', (tester) async {
      await pumpHome(tester, updates(), size: size);
      expect(tester.takeException(), isNull);
      expect(find.byTooltip(tip), findsOneWidget);
    });
  }

  testWidgets('Later hides the header control', (tester) async {
    await pumpHome(tester, updates());
    await tester.tap(find.byTooltip(tip));
    await settle(tester);
    await tester.tap(find.text('Later'));
    await settle(tester);
    expect(find.byTooltip(tip), findsNothing);
  });

  testWidgets('dialog shows both versions, notes and actions', (tester) async {
    await pumpHome(tester, updates());
    await tester.tap(find.byTooltip(tip));
    await settle(tester);
    expect(find.textContaining('1.2.0'), findsWidgets);
    expect(find.textContaining('1.3.0'), findsWidgets);
    expect(find.text('- Faster reconnect'), findsOneWidget);
    expect(find.text('View on GitHub'), findsOneWidget);
    expect(find.text('Update now'), findsOneWidget);
    expect(find.textContaining('ends the ruler session'), findsNothing);
  });

  testWidgets('dialog warns when the ruler is connected', (tester) async {
    final svc = MeasureService()..link = LinkState.connected;
    await pumpHome(tester, updates(), svc: svc);
    await tester.tap(find.byTooltip(tip));
    await settle(tester);
    expect(find.textContaining('ends the ruler session'), findsOneWidget);
  });

  testWidgets('portable copy offers Download instead of Update now', (tester) async {
    final u = updates()..installed = false;
    await pumpHome(tester, u);
    await tester.tap(find.byTooltip(tip));
    await settle(tester);
    expect(find.text('Update now'), findsNothing);
    expect(find.text('Download'), findsOneWidget);
  });

  testWidgets('settings shows the running version', (tester) async {
    await pumpHome(tester, updates(withUpdate: false));
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    expect(find.text('NeoRuler 1.2.0'), findsOneWidget);
  });
}

/// The status dot pulses forever, so pumpAndSettle never returns.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}
