import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Shared code must run on any platform, so it never reaches into a
/// platform folder: main.dart hands it the platform parts instead.
void main() {
  test('lib/shared imports nothing from lib/platforms', () {
    final offenders = [
      for (final f in Directory('lib/shared').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart'))
          for (final line in f.readAsLinesSync())
            if (line.startsWith('import ') && line.contains('platforms/')) '${f.path}: $line',
    ];
    expect(offenders, isEmpty);
  });
}
