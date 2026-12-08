import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/app_settings.dart';

void main() {
  group('unlockedScenes', () {
    test('default to none and survive a JSON round trip', () {
      expect(const AppSettings().unlockedScenes, isEmpty);

      const settings = AppSettings(unlockedScenes: ['ink-northern-lights']);
      final back = AppSettings.fromJson(settings.toJson());

      expect(back.unlockedScenes, ['ink-northern-lights']);
      expect(back, settings);
    });

    test('a missing or bad field gives none and keeps the other fields', () {
      expect(AppSettings.fromJson({'sort': 'year'}).unlockedScenes, isEmpty);
      final bad = AppSettings.fromJson({
        'unlockedScenes': ['a', 3, '', null, 'b'],
        'sort': 'year',
      });
      expect(bad.unlockedScenes, ['a', 'b']);
      expect(bad.sort, SortOrder.year);
      expect(
        AppSettings.fromJson({'unlockedScenes': 'x'}).unlockedScenes,
        isEmpty,
      );
    });

    test('settings with different unlocked scenes are not equal', () {
      expect(
        const AppSettings(unlockedScenes: ['a']),
        isNot(const AppSettings()),
      );
      expect(
        const AppSettings(unlockedScenes: ['a']).hashCode,
        const AppSettings(unlockedScenes: ['a']).hashCode,
      );
    });
  });
}
