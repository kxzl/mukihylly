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

  group('longPressHintViews', () {
    test('starts at 0 and survives a round trip', () {
      expect(const AppSettings().longPressHintViews, 0);
      const settings = AppSettings(longPressHintViews: 2);
      expect(settings.toJson()['longPressHintViews'], 2);
      expect(AppSettings.fromJson(settings.toJson()), settings);
    });

    test('a missing or bad count reads as 0 and keeps the other fields', () {
      expect(AppSettings.fromJson({'sort': 'year'}).longPressHintViews, 0);
      for (final bad in [-3, 'x', 1.5, null]) {
        final s = AppSettings.fromJson({
          'longPressHintViews': bad,
          'sort': 'year',
        });
        expect(s.longPressHintViews, 0, reason: '$bad');
        expect(s.sort, SortOrder.year);
      }
    });

    test('copyWith and equality see the count', () {
      final one = const AppSettings().copyWith(longPressHintViews: 1);
      expect(one.longPressHintViews, 1);
      expect(one, isNot(const AppSettings()));
      expect(one.hashCode, const AppSettings(longPressHintViews: 1).hashCode);
    });
  });

  group('autoAddScans', () {
    test('is off by default and survives a round trip', () {
      expect(const AppSettings().autoAddScans, isFalse);
      const on = AppSettings(autoAddScans: true);
      expect(on.toJson()['autoAddScans'], isTrue);
      expect(AppSettings.fromJson(on.toJson()), on);
    });

    test('a missing or odd value reads as off and keeps the other fields', () {
      expect(AppSettings.fromJson({'sort': 'year'}).autoAddScans, isFalse);
      for (final bad in ['true', 1, null]) {
        final s = AppSettings.fromJson({'autoAddScans': bad, 'sort': 'year'});
        expect(s.autoAddScans, isFalse, reason: '$bad');
        expect(s.sort, SortOrder.year);
      }
    });

    test('copyWith and equality see it', () {
      final on = const AppSettings().copyWith(autoAddScans: true);
      expect(on.autoAddScans, isTrue);
      expect(on, isNot(const AppSettings()));
      expect(on.hashCode, const AppSettings(autoAddScans: true).hashCode);
    });
  });
}
