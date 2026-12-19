import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neoruler_app/services/measure_service.dart';
import 'package:neoruler_app/services/sharer.dart';
import 'package:neoruler_app/ui/home_page.dart';
import 'package:neoruler_app/ui/theme.dart';

/// Records what the app asked to share instead of opening a share sheet.
class FakeSharer implements Sharer {
  final shared = <({String text, String subject})>[];
  final files = <({List<int> bytes, String fileName, String mimeType, String subject})>[];
  bool fail = false;

  @override
  Future<void> share({required String text, required String subject, Rect? origin}) async {
    if (fail) throw const ShareUnavailableException();
    shared.add((text: text, subject: subject));
  }

  @override
  Future<void> shareFile({
    required List<int> bytes,
    required String fileName,
    required String mimeType,
    required String subject,
    Rect? origin,
  }) async {
    if (fail) throw const ShareUnavailableException();
    files.add((bytes: bytes, fileName: fileName, mimeType: mimeType, subject: subject));
  }
}

Future<MeasureService> pumpHome(WidgetTester tester, FakeSharer sharer, {int readings = 2}) async {
  tester.view.physicalSize = const Size(440, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final svc = MeasureService(sharer: sharer);
  for (var i = 0; i < readings; i++) {
    svc.history.add(Reading(10.0 + i, 10.0 + i, LengthUnit.mm, 1, DateTime(2026, 12, 19, 10, 42)));
  }
  await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: HomePage(svc: svc)));
  await tester.pump(const Duration(milliseconds: 500));
  return svc;
}

/// Lets a bottom sheet open or close: one frame starts the animation, the
/// next ends it. The home page pulses forever, so `pumpAndSettle` would
/// never return.
Future<void> pumpSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Runs [body] as if the app were on [platform], restoring it afterwards.
Future<void> onPlatform(TargetPlatform platform, Future<void> Function() body) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

void main() {
  testWidgets('US-8 no share controls on desktop', (tester) async {
    await onPlatform(TargetPlatform.windows, () async {
      await pumpHome(tester, FakeSharer());
      expect(find.byTooltip('Share'), findsNothing);
      expect(find.byTooltip('Share all'), findsNothing);
    });
  });

  testWidgets('US-1 shares one measurement with an email subject', (tester) async {
    await onPlatform(TargetPlatform.android, () async {
      final sharer = FakeSharer();
      await pumpHome(tester, sharer);

      expect(find.byTooltip('Share'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Share').first);
      await tester.pump();

      expect(sharer.shared.single.text, '10.00 mm — 19/12/2026 10:42');
      expect(sharer.shared.single.subject, startsWith('NeoRuler measurements – '));
    });
  });

  testWidgets('US-2 shares all measurements in one message', (tester) async {
    await onPlatform(TargetPlatform.iOS, () async {
      final sharer = FakeSharer();
      await pumpHome(tester, sharer);

      await tester.tap(find.byTooltip('Share all'));
      await pumpSheet(tester);
      await tester.tap(find.text('As text'));
      await pumpSheet(tester);

      final lines = sharer.shared.single.text.split('\n');
      expect(lines.first, startsWith('NeoRuler measurements – '));
      expect(lines.skip(2), ['10.00 mm — 19/12/2026 10:42', '11.00 mm — 19/12/2026 10:42']);
    });
  });

  testWidgets('US-5 shares all measurements as a CSV file', (tester) async {
    await onPlatform(TargetPlatform.android, () async {
      final sharer = FakeSharer();
      await pumpHome(tester, sharer);

      await tester.tap(find.byTooltip('Share all'));
      await pumpSheet(tester);
      await tester.tap(find.text('As CSV file'));
      await pumpSheet(tester);

      final file = sharer.files.single;
      expect(file.fileName, matches(RegExp(r'^neoruler_\d{8}_\d{4}\.csv$')));
      expect(file.mimeType, 'text/csv');
      expect(file.subject, startsWith('NeoRuler measurements – '));
      final rows = utf8.decode(file.bytes.skip(3).toList()).split('\r\n');
      expect(rows.take(3), [
        'name,value,unit,scale,mm,date',
        ',10.00,mm,1,10.00,2026-12-19 10:42:00',
        ',11.00,mm,1,11.00,2026-12-19 10:42:00',
      ]);
      expect(sharer.shared, isEmpty);
    });
  });

  testWidgets('US-2 share all is disabled when the history is empty', (tester) async {
    await onPlatform(TargetPlatform.android, () async {
      final sharer = FakeSharer();
      await pumpHome(tester, sharer, readings: 0);

      await tester.tap(find.byTooltip('Share all'), warnIfMissed: false);
      await tester.pump();

      expect(sharer.shared, isEmpty);
    });
  });

  testWidgets('US-7 tells the user when sharing is unavailable', (tester) async {
    await onPlatform(TargetPlatform.android, () async {
      final sharer = FakeSharer()..fail = true;
      await pumpHome(tester, sharer);

      await tester.tap(find.byTooltip('Share').first);
      await tester.pump();

      expect(find.text('Sharing is not available on this device'), findsOneWidget);
    });
  });

  // US-8: the extra icon must still fit the Z Flip cover screen.
  testWidgets('US-8 share icons fit the Z Flip cover screen', (tester) async {
    await onPlatform(TargetPlatform.android, () async {
      tester.view.physicalSize = const Size(352, 339);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final svc = MeasureService(sharer: FakeSharer());
      svc.history.add(Reading(10, 10, LengthUnit.mm, 1, DateTime(2026), name: 'A long name'));
      await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: HomePage(svc: svc)));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    });
  });
}
