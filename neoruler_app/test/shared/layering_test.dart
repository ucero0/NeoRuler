import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Shared code must run on any platform, so it never reaches into a
/// platform folder or a one-platform package: main.dart hands it the
/// platform parts instead.
void main() {
  List<String> importsIn(String dir, bool Function(String line) bad) => [
        for (final f in Directory(dir).listSync(recursive: true).whereType<File>())
          if (f.path.endsWith('.dart'))
            for (final line in f.readAsLinesSync())
              if (line.startsWith('import ') && bad(line)) '${f.path}: $line',
      ];

  test('lib/shared imports nothing from lib/platforms', () {
    expect(importsIn('lib/shared', (l) => l.contains('platforms/')), isEmpty);
  });

  test('lib/shared does not use the desktop window package', () {
    expect(importsIn('lib/shared', (l) => l.contains('package:window_manager/')), isEmpty);
  });
}
