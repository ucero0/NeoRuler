import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neoruler_app/shared/models/length_unit.dart';
import 'package:neoruler_app/shared/models/reading.dart';
import 'package:neoruler_app/shared/services/measure_service.dart';
import 'package:neoruler_app/shared/ui/home/home_page.dart';
import 'package:neoruler_app/shared/ui/theme.dart';

void main() {
  // Z Flip 5 cover screen (748x720 px) and a short landscape window.
  for (final size in const [Size(352, 339), Size(720, 360), Size(440, 720)]) {
    testWidgets('home page fits $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final svc = MeasureService();
      for (var i = 0; i < 8; i++) {
        svc.history.add(Reading(10, 10, LengthUnit.mm, 1, DateTime(2026)));
      }
      await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: HomePage(svc: svc)));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull); // no overflow

      if (size.height < 600) {
        // The last reading can be reached by scrolling.
        await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -2000));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byTooltip('Delete').last.hitTestable(), findsOneWidget);
      }
    });
  }
}
