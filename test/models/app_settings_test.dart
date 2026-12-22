import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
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

  test('a file with the dropped hint count still loads', () {
    final s = AppSettings.fromJson({
      'longPressHintViews': 2,
      'sort': 'year',
      'reviewAsked': true,
    });
    expect(s, const AppSettings(sort: SortOrder.year, reviewAsked: true));
    expect(s.toJson(), isNot(contains('longPressHintViews')));
  });

  // The setting "Add sure matches automatically" is gone: the camera always
  // asks. Phones and saved copies still hold its key.
  test('a stored "autoAddScans" is ignored, whatever it says', () {
    for (final old in [true, false, 'true', 1, null]) {
      final s = AppSettings.fromJson({'autoAddScans': old, 'sort': 'year'});
      expect(s, const AppSettings(sort: SortOrder.year), reason: '$old');
      expect(s.toJson(), isNot(contains('autoAddScans')));
    }
  });

  test('a saved collection that had it on still loads whole', () async {
    final dir = Directory.systemTemp.createTempSync('old-setting');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/user_data.json').writeAsStringSync(
      jsonEncode({
        'schema': CollectionStore.schema,
        'entries': {
          'a': {'mark': 'owned', 'added': '2026-12-01'},
        },
        'settings': {'autoAddScans': true, 'sort': 'year'},
      }),
    );
    final store = CollectionStore(file: CollectionFile(() async => dir));
    addTearDown(store.dispose);
    await store.load();
    expect(store.keptBadFile, isFalse);
    expect(store.value.isOwned('a'), isTrue);
    expect(store.value.settings.sort, SortOrder.year);
    // A saved copy is read the same way.
    final text = File('${dir.path}/user_data.json').readAsStringSync();
    expect(store.decode(text)!.entries, hasLength(1));
  });
}
