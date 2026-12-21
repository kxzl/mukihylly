import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/scene_pack_library.dart';
import 'package:mukihylly/logic/scene_pick.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/scene_art.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';

import '../helpers/fake_scene_pack.dart';

Set<String> ids(Iterable<SceneInfo> list) => {for (final s in list) s.id};

void main() {
  group('randomCandidates', () {
    test('pencil, ink and both narrow the free scenes by style', () {
      final pencil = randomCandidates(SceneStyleSet.pencil, const []);
      final ink = randomCandidates(SceneStyleSet.ink, const []);
      final both = randomCandidates(SceneStyleSet.both, const []);

      expect(pencil.every((s) => s.style == SceneStyleSet.pencil), isTrue);
      expect(ink.every((s) => s.style == SceneStyleSet.ink), isTrue);
      expect(pencil, isNotEmpty);
      expect(ink, isNotEmpty);
      expect(ids(both), ids(scenes));
    });

    test('a scene use unlocks joins only when it is unlocked', () {
      final locked = treatScenes.first;

      expect(
        ids(randomCandidates(SceneStyleSet.both, const [])),
        isNot(contains(locked.id)),
      );
      expect(
        ids(randomCandidates(SceneStyleSet.both, [locked.id])),
        contains(locked.id),
      );
      // It is a pencil scene, so it joins the pencil list but not the ink list.
      expect(
        ids(randomCandidates(SceneStyleSet.pencil, [locked.id])),
        contains(locked.id),
      );
      expect(
        ids(randomCandidates(SceneStyleSet.ink, [locked.id])),
        isNot(contains(locked.id)),
      );
    });
  });

  group('pickScene', () {
    test('is deterministic for a seeded Random', () {
      List<String> run() {
        final r = Random(7);
        return [
          for (var i = 0; i < 10; i++)
            pickScene(SceneStyleSet.both, const [], r).id,
        ];
      }

      expect(run(), run());
      expect(run().toSet().length, greaterThan(1), reason: 'it does vary');
    });

    test('only ever returns a scene of the chosen style', () {
      final random = Random(1);
      for (var i = 0; i < 50; i++) {
        expect(
          pickScene(SceneStyleSet.ink, const [], random).style,
          SceneStyleSet.ink,
        );
        expect(
          pickScene(SceneStyleSet.pencil, const [], random).style,
          SceneStyleSet.pencil,
        );
      }
    });
  });

  group('SceneSession', () {
    test('picks once per start and keeps the scene', () {
      final session = SceneSession(random: Random(3));
      const settings = AppSettings(sceneStyle: SceneStyleSet.both);

      final first = session.current(settings);
      for (var i = 0; i < 20; i++) {
        expect(session.current(settings), same(first));
      }
    });

    test('two starts with the same seed give the same scene', () {
      const settings = AppSettings(sceneStyle: SceneStyleSet.both);

      expect(
        SceneSession(random: Random(11)).current(settings),
        SceneSession(random: Random(11)).current(settings),
      );
    });

    test('a changed style that no longer fits picks again', () {
      final session = SceneSession(random: Random(5));
      final pencil = session.current(const AppSettings());
      expect(pencil.style, SceneStyleSet.pencil);

      final ink = session.current(
        const AppSettings(sceneStyle: SceneStyleSet.ink),
      );
      expect(ink.style, SceneStyleSet.ink);
      // A style that still fits keeps the scene.
      expect(
        session.current(const AppSettings(sceneStyle: SceneStyleSet.both)),
        same(ink),
      );
    });

    test('a fixed scene wins over the random pick', () {
      final session = SceneSession(random: Random(5));

      expect(
        session.current(const AppSettings(scenery: 'ink-sea-rocks')).id,
        'ink-sea-rocks',
      );
    });

    test('a fixed scene that is still locked reads as random', () {
      final session = SceneSession(random: Random(5));
      final locked = treatScenes.first;

      final shown = session.current(AppSettings(scenery: locked.id));
      expect(shown.id, isNot(locked.id));
      expect(
        session.current(
          AppSettings(scenery: locked.id, unlockedScenes: [locked.id]),
        ),
        locked,
      );
    });
  });

  group('seasons', () {
    test('months map to the four seasons', () {
      expect(Season.of(DateTime(2026, 1, 10)), Season.winter);
      expect(Season.of(DateTime(2026, 4, 10)), Season.spring);
      expect(Season.of(DateTime(2026, 7, 10)), Season.summer);
      expect(Season.of(DateTime(2026, 10, 10)), Season.autumn);
      expect(Season.of(DateTime(2026, 12, 1)), Season.winter);
    });

    test('change each time picks only from the season and all-year scenes', () {
      for (final date in [
        DateTime(2026, 1, 15),
        DateTime(2026, 4, 15),
        DateTime(2026, 7, 15),
        DateTime(2026, 10, 15),
      ]) {
        final list = randomCandidates(SceneStyleSet.both, const [], date: date);
        expect(list, isNotEmpty);
        expect(list.every((s) => s.inSeason(date)), isTrue, reason: '$date');
        // Every season has scenes of both styles to pick from.
        expect(
          randomCandidates(SceneStyleSet.pencil, const [], date: date),
          isNotEmpty,
        );
      }
      final summer = ids(
        randomCandidates(
          SceneStyleSet.both,
          const [],
          date: DateTime(2026, 7, 1),
        ),
      );
      expect(summer, contains('pencil-harbour-morning'));
      expect(summer, isNot(contains('pencil-snowy-yard')));
      expect(summer, contains('pencil-kitchen-table'), reason: 'all year');
    });

    test('the Advent scene (scene pack) shows only from 1 to 24 December', () {
      // Not bundled: it is a candidate only with the pack on the phone.
      ScenePackLibrary.installed.value = InstalledScenes(
        parseScenePackIndex(
          jsonEncode({
            'schema': 1,
            'scenes': [sceneEntry('pencil-advent-window')],
          }),
          folder: '/nowhere',
        ),
      );
      addTearDown(ScenePackLibrary.reset);
      bool advent(DateTime d) =>
          ids(randomCandidates(SceneStyleSet.both, const [], date: d))
              .contains('pencil-advent-window');
      expect(advent(DateTime(2026, 11, 30)), isFalse);
      expect(advent(DateTime(2026, 12, 1)), isTrue);
      expect(advent(DateTime(2026, 12, 24)), isTrue);
      expect(advent(DateTime(2026, 12, 25)), isFalse);
      expect(advent(DateTime(2026, 7, 1)), isFalse);
      ScenePackLibrary.reset();
      expect(advent(DateTime(2026, 12, 1)), isFalse, reason: 'pack removed');
    });

    test('the session picks a scene of the season', () {
      final date = DateTime(2026, 1, 20);
      for (var seed = 0; seed < 20; seed++) {
        final scene = SceneSession(
          random: Random(seed),
          clock: () => date,
        ).current(const AppSettings(sceneStyle: SceneStyleSet.both));
        expect(scene.inSeason(date), isTrue, reason: scene.id);
      }
    });

    test('a locked scene wins whatever the season', () {
      final session = SceneSession(
        random: Random(1),
        clock: () => DateTime(2026, 7, 1),
      );
      expect(
        session.current(const AppSettings(scenery: 'pencil-snowy-yard')).id,
        'pencil-snowy-yard',
      );
    });

    test('no date means no season narrowing', () {
      expect(ids(randomCandidates(SceneStyleSet.both, const [])), ids(scenes));
    });
  });
}
