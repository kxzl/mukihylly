import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/scene_pack_library.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/scene_pick.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/scene_art.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';

import '../helpers/fake_scene_pack.dart';

/// Four old scenes are gone. Whoever chose one meets the scene that took its
/// place, never a missing, locked or empty one.
void main() {
  const northern = 'pencil-northern-lights';
  const expected = {
    'ink-northern-lights': northern,
    'ink-aurora-curtains': northern,
    'ink-paper-aurora': northern,
    'ink-starry-verandah': 'pencil-starry-verandah',
  };

  void install(List<String> ids) {
    ScenePackLibrary.installed.value = InstalledScenes(
      parseScenePackIndex(
        jsonEncode({
          'schema': 1,
          'scenes': [for (final id in ids) sceneEntry(id)],
        }),
        folder: '/nowhere',
      ),
    );
  }

  tearDown(() {
    ScenePackLibrary.reset();
    L10n.setLanguage('en');
  });

  test('each old id gives its new scene, which is bundled and open', () {
    expect(replacedScenes, expected);
    final bundled = {
      for (final s in jsonDecode(
        File('assets/scenes/scenes.json').readAsStringSync(),
      ) as List)
        s['id'],
    };
    for (final MapEntry(key: old, value: now) in expected.entries) {
      expect(sceneById(old)?.id, now, reason: old);
      expect(allScenes.map((s) => s.id), isNot(contains(old)));
      expect(bundled, contains(now));
      expect(bundled, isNot(contains(old)));
    }
  });

  test('a saved old choice shows the new scene, whatever the style', () {
    for (final MapEntry(key: old, value: now) in expected.entries) {
      for (final style in SceneStyleSet.values) {
        final saved = AppSettings.fromJson({
          'scenery': old,
          'sceneStyle': style.name,
        });
        final session = SceneSession(random: Random(1));
        expect(session.current(saved).id, now, reason: '$old $style');
      }
    }
  });

  test('the saved id stays, so an older version finds its own scene', () {
    final saved = AppSettings.fromJson({'scenery': 'ink-paper-aurora'});
    expect(saved.toJson()['scenery'], 'ink-paper-aurora');
    // Another setting that changes does not touch it.
    final changed = saved.copyWith(theme: ThemeSetting.dark);
    expect(changed.toJson()['scenery'], 'ink-paper-aurora');
  });

  test('a scene id this version does not know is a random pick and is kept, '
      'as an older version does with a new id', () {
    final saved = AppSettings.fromJson({
      'scenery': 'pencil-from-the-future',
      'currency': 'NOK',
      'language': 'fi',
    });
    expect(sceneById(saved.scenery), isNull);
    expect(allScenes, contains(SceneSession().current(saved)));
    expect(saved.toJson()['scenery'], 'pencil-from-the-future');
    expect(saved.currency, DisplayCurrency.nok);
    expect(saved.language, 'fi');
  });

  test('changing scenes find a scene in every style, on every day', () {
    for (final style in SceneStyleSet.values) {
      for (var month = 1; month <= 12; month++) {
        final found = randomCandidates(
          style,
          const [],
          date: DateTime(2026, month, 15),
        );
        expect(found, isNotEmpty);
        expect(found.any((s) => expected.containsKey(s.id)), isFalse);
        if (style != SceneStyleSet.both) {
          expect(found.every((s) => s.style == style), isTrue);
        }
      }
    }
    expect(scenes.where((s) => s.style == SceneStyleSet.ink), hasLength(3));
  });

  test('old ids among the unlocked ones lock nothing', () {
    final unlocked = [...expected.keys, for (final s in treatScenes) s.id];
    for (final old in expected.keys) {
      expect(sceneById(old, unlocked: unlocked)?.id, expected[old]);
    }
    expect(sceneById(treatScenes.first.id, unlocked: unlocked), isNotNull);
    expect(
      randomCandidates(SceneStyleSet.both, unlocked),
      hasLength(scenes.length + treatScenes.length),
    );
  });

  test(
    'a downloaded pack never brings an old scene back or lists one twice',
    () {
      install([
        ...expected.keys,
        northern,
        treatScenes.first.id,
        'pencil-test-a',
      ]);
      expect(allScenes.map((s) => s.id).toSet(), hasLength(allScenes.length));
      expect(allScenes.where((s) => s.fromPack).map((s) => s.id), [
        'pencil-test-a',
      ]);
      expect(sceneById('ink-aurora-curtains')?.fromPack, isFalse);
    },
  );

  test('Winter Village has a name in every language', () {
    final village = sceneById('pencil-winter-village')!;
    final names = [
      for (final code in L10n.supported)
        () {
          L10n.setLanguage(code);
          return village.name;
        }(),
    ];
    expect(names, ['Winter Village', 'Vinterbygda', 'Talvikylä', 'Vinterbyn']);
    L10n.setLanguage('en');
  });

  test('every scene this build knows has a translated name', () {
    addTearDown(() => L10n.setLanguage('en'));
    for (final scene in [...scenes, ...treatScenes, ...packScenes]) {
      L10n.setLanguage('en');
      expect(scene.name, scene.title);
      for (final code in ['nb', 'fi', 'sv']) {
        L10n.setLanguage(code);
        expect(scene.name, isNot(scene.title), reason: '$code ${scene.id}');
      }
    }
    // A scene of a newer pack keeps the pack's title.
    expect(
      const SceneInfo('pencil-new', 'New Scene', SceneStyleSet.pencil).name,
      'New Scene',
    );
  });
}
