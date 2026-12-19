import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neoruler_app/shared/models/length_unit.dart';
import 'package:neoruler_app/shared/models/reading.dart';
import 'package:neoruler_app/shared/services/measure_service.dart';
import 'package:neoruler_app/shared/services/sharer.dart';
import 'package:neoruler_app/shared/ui/home/home_page.dart';
import 'package:neoruler_app/shared/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// Lets a bottom sheet open or close: a second of 100 ms frames, so the
/// route push and its animation both get frames. The home page pulses
/// forever, so `pumpAndSettle` would never return.
Future<void> pumpSheet(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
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

  group('US-3 pick which measurements to share', () {
    // pumpHome lists 10.00 mm, 11.00 mm, 12.00 mm, in this (newest first) order.
    Future<FakeSharer> startSelecting(WidgetTester tester, String value) async {
      final sharer = FakeSharer();
      await pumpHome(tester, sharer, readings: 3);
      await tester.longPress(find.text(value));
      await tester.pump();
      return sharer;
    }

    /// While selecting, a row's contents ignore taps so the row itself gets
    /// them; tapping its text is right even though the text is not hit.
    Future<void> tapRow(WidgetTester tester, String value) => tester.tap(find.text(value), warnIfMissed: false);

    List<bool?> checkboxes(WidgetTester tester) =>
        tester.widgetList<Checkbox>(find.byType(Checkbox)).map((c) => c.value).toList();

    testWidgets('a long press starts selection mode with that row selected', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        await startSelecting(tester, '11.00 mm');

        expect(find.text('1 selected'), findsOneWidget);
        expect(checkboxes(tester), [false, true, false]);
        expect(find.byTooltip('Share all'), findsNothing);
        expect(find.byTooltip('Share selected'), findsOneWidget);
      });
    });

    testWidgets('tapping rows toggles them', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        await startSelecting(tester, '11.00 mm');

        await tapRow(tester, '10.00 mm');
        await tester.pump();
        expect(find.text('2 selected'), findsOneWidget);

        await tapRow(tester, '11.00 mm');
        await tester.pump();
        expect(find.text('1 selected'), findsOneWidget);
        expect(checkboxes(tester), [true, false, false]);
      });
    });

    testWidgets('shares only the selected rows, in history order, then leaves', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        final sharer = await startSelecting(tester, '12.00 mm');
        await tapRow(tester, '10.00 mm');
        await tester.pump();

        await tester.tap(find.byTooltip('Share selected'));
        await pumpSheet(tester);
        await tester.tap(find.text('As text'));
        await pumpSheet(tester);

        expect(sharer.shared.single.text.split('\n').skip(2), [
          '10.00 mm — 19/12/2026 10:42',
          '12.00 mm — 19/12/2026 10:42',
        ]);
        expect(find.byTooltip('Share all'), findsOneWidget);
        expect(find.byType(Checkbox), findsNothing);
      });
    });

    testWidgets('shares only the selected rows as CSV', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        final sharer = await startSelecting(tester, '11.00 mm');

        await tester.tap(find.byTooltip('Share selected'));
        await pumpSheet(tester);
        await tester.tap(find.text('As CSV file'));
        await pumpSheet(tester);

        final rows = utf8.decode(sharer.files.single.bytes.skip(3).toList()).trim().split('\r\n');
        expect(rows.skip(1), [',11.00,mm,1,11.00,2026-12-19 10:42:00']);
      });
    });

    testWidgets('select all, then cancel clears the selection', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        await startSelecting(tester, '11.00 mm');

        await tester.tap(find.text('Select all'));
        await tester.pump();
        expect(find.text('3 selected'), findsOneWidget);

        await tester.tap(find.byTooltip('Cancel selection'));
        await tester.pump();
        expect(find.byType(Checkbox), findsNothing);
        expect(find.byTooltip('Share all'), findsOneWidget);
      });
    });

    testWidgets('the back button leaves selection mode', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        await startSelecting(tester, '11.00 mm');

        await tester.binding.handlePopRoute();
        await tester.pump();

        expect(find.byType(Checkbox), findsNothing);
      });
    });

    testWidgets('"Choose measurements" in the share sheet starts with nothing selected', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        final sharer = FakeSharer();
        await pumpHome(tester, sharer, readings: 3);

        await tester.tap(find.byTooltip('Share all'));
        await pumpSheet(tester);
        await tester.tap(find.text('Choose measurements…'));
        await pumpSheet(tester);

        expect(find.text('0 selected'), findsOneWidget);
        expect(checkboxes(tester), [false, false, false]);

        // Nothing selected: Share does nothing.
        await tester.tap(find.byTooltip('Share selected'), warnIfMissed: false);
        await pumpSheet(tester);
        expect(find.text('As text'), findsNothing);
      });
    });

    testWidgets('no selection mode on desktop', (tester) async {
      await onPlatform(TargetPlatform.windows, () async {
        await startSelecting(tester, '11.00 mm');
        expect(find.byType(Checkbox), findsNothing);
      });
    });

    testWidgets('selection mode fits the Z Flip cover screen', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        tester.view.physicalSize = const Size(352, 339);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final svc = MeasureService(sharer: FakeSharer());
        svc.history.add(Reading(10, 10, LengthUnit.mm, 1, DateTime(2026), name: 'A long name'));
        await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: HomePage(svc: svc)));
        await tester.pump(const Duration(milliseconds: 500));

        await tester.ensureVisible(find.text('10.00 mm'));
        await tester.longPress(find.text('10.00 mm'));
        await tester.pump();

        expect(find.text('1 selected'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  });

  group('US-6 choose what the message contains', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<void> openSettings(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Settings'));
      await pumpSheet(tester);
    }

    Future<void> flip(WidgetTester tester, String label) async {
      final row = find.ancestor(of: find.text(label), matching: find.byType(Row)).first;
      final toggle = find.descendant(of: row, matching: find.byType(Switch));
      await tester.ensureVisible(toggle);
      await tester.pump(); // lay out the scrolled sheet before tapping
      await tester.tap(toggle);
      await tester.pump();
    }

    Future<void> closeSettings(WidgetTester tester) async {
      Navigator.of(tester.element(find.text('SHARING'))).pop();
      await pumpSheet(tester);
    }

    testWidgets('settings has a Sharing section with a preview', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        await pumpHome(tester, FakeSharer());
        await openSettings(tester);

        expect(find.text('SHARING'), findsOneWidget);
        expect(find.textContaining('Wall A: '), findsOneWidget);

        await flip(tester, 'Include name');
        expect(find.textContaining('Wall A: '), findsNothing);
      });
    });

    testWidgets('a share follows the options', (tester) async {
      await onPlatform(TargetPlatform.android, () async {
        final sharer = FakeSharer();
        await pumpHome(tester, sharer);
        await openSettings(tester);
        await flip(tester, 'Include date and time');
        await closeSettings(tester);

        await tester.tap(find.byTooltip('Share').first);
        await tester.pump();

        expect(sharer.shared.single.text, '10.00 mm');
      });
    });

    testWidgets('no Sharing section on desktop', (tester) async {
      await onPlatform(TargetPlatform.windows, () async {
        await pumpHome(tester, FakeSharer());
        await openSettings(tester);
        expect(find.text('SHARING'), findsNothing);
      });
    });
  });
}

