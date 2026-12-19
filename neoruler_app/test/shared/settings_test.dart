import 'package:flutter_test/flutter_test.dart';
import 'package:neoruler_app/shared/services/measure_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('US-6 share options include everything by default', () async {
    final s = Settings();
    await s.load();
    expect([s.share.includeName, s.share.includeScale, s.share.includeDateTime], [true, true, true]);
  });

  test('US-6 share options are saved like the other settings', () async {
    final saved = Settings()..share = Settings().share.copyWith(includeScale: false, includeDateTime: false);
    await saved.save();

    final loaded = Settings();
    await loaded.load();
    expect([loaded.share.includeName, loaded.share.includeScale, loaded.share.includeDateTime], [true, false, false]);
  });
}
