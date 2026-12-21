import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/scene_pack_library.dart';
import 'package:mukihylly/logic/scene_pick.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/scene_art.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';

import '../helpers/fake_scene_pack.dart';

/// The scene pack in the scene lists and the random pick.
void main() {
  void install(List<String> ids) {
    ScenePackLibrary.installed.value = InstalledScenes(
      parseScenePackIndex(
        jsonEncode({
          'schema': 1,
          'scenes': [
            for (final id in ids)
              sceneEntry(id, style: id.startsWith('ink') ? 'ink' : 'pencil'),
          ],
        }),
        folder: '/nowhere',
      ),
    );
  }

  tearDown(ScenePackLibrary.reset);

  test('pack scenes are listed only while the pack is installed', () {
    final before = allScenes.length;
    install(['pencil-test-a', 'ink-test-b']);
    expect(allScenes.length, before + 2);
    expect(allScenes.last.id, 'ink-test-b');
    expect(allScenes.last.style, SceneStyleSet.ink);
    expect(allScenes.last.fromPack, isTrue);
    expect(allScenes.last.title, 'Test b');
    ScenePackLibrary.reset();
    expect(allScenes.length, before);
    expect(sceneById('ink-test-b'), isNull);
  });

  test('the random pick may choose a pack scene, by style', () {
    install(['pencil-test-a', 'ink-test-b']);
    final pencil = randomCandidates(SceneStyleSet.pencil, const []);
    final ink = randomCandidates(SceneStyleSet.ink, const []);
    expect(pencil.map((s) => s.id), contains('pencil-test-a'));
    expect(pencil.map((s) => s.id), isNot(contains('ink-test-b')));
    expect(ink.map((s) => s.id), contains('ink-test-b'));
  });

  test('a chosen pack scene shows while the pack is there, then gives way '
      'to the random pick', () {
    install(['pencil-test-a']);
    final session = SceneSession(random: Random(1));
    const settings = AppSettings(
      scenery: 'pencil-test-a',
      sceneStyle: SceneStyleSet.both,
    );
    expect(session.current(settings).id, 'pencil-test-a');

    ScenePackLibrary.reset();

    final fallback = session.current(settings);
    expect(fallback.id, isNot('pencil-test-a'));
    expect(fallback.fromPack, isFalse);
  });

  test('a random pick of a pack scene is picked again once it is gone', () {
    install(['pencil-test-a', 'pencil-test-c', 'pencil-test-d']);
    // Try seeds until the random pick lands on a pack scene.
    for (var seed = 0; seed < 200; seed++) {
      final session = SceneSession(random: Random(seed));
      const settings = AppSettings(sceneStyle: SceneStyleSet.pencil);
      if (!session.current(settings).fromPack) continue;
      ScenePackLibrary.reset();
      expect(session.current(settings).fromPack, isFalse);
      return;
    }
    fail('no seed picked a pack scene');
  });

  test('scenes with the same id are equal', () {
    install(['pencil-test-a']);
    final first = sceneById('pencil-test-a');
    install(['pencil-test-a']);
    expect(sceneById('pencil-test-a'), first);
    expect(identical(sceneById('pencil-test-a'), first), isFalse);
  });
}
