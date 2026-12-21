import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/scene_art.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';

import '../helpers/fake_scene_pack.dart';

void main() {
  final source = File('assets/scenes/scenes.json').readAsStringSync();
  final library = parseSceneArt(source);

  test('every free scene has a day and an evening version', () {
    for (final scene in scenes) {
      final set = library[scene.id];
      expect(set, isNotNull, reason: scene.id);
      for (final art in [set!.day, set.dark]) {
        expect(art.strips, isNotEmpty, reason: scene.id);
        expect(art.front, inInclusiveRange(0, art.strips.length - 1));
      }
      expect(set.day.strips.length, set.dark.strips.length);
      expect(set.day.front, set.dark.front);
      expect(set.day.sky, isNot(set.dark.sky));
      // A mode switch changes colour, not layout.
      for (var i = 0; i < set.day.strips.length; i++) {
        expect(set.day.strips[i].y, set.dark.strips[i].y);
        expect(set.day.strips[i].x, set.dark.strips[i].x);
        expect(set.day.strips[i].w, set.dark.strips[i].w);
      }
    }
  });

  test('a full-height post stays inside the page margin', () {
    // A post hangs on the left edge; on a 360 px phone it must end before the
    // 16 px margin, so it never sits behind the title or the rows.
    for (final MapEntry(:key, :value) in library.entries) {
      for (final art in [value.day, value.dark]) {
        for (final strip in art.strips.where((s) => s.w < 0.1 && s.y <= 0)) {
          expect(
            (strip.x + strip.w) * 360,
            lessThanOrEqualTo(AppSpacing.m),
            reason: '$key ${strip.file}',
          );
        }
      }
    }
  });

  test('every picture a scene uses is a file and is bundled in pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final used = {
      for (final set in library.values)
        for (final art in [set.day, set.dark]) ...[
          art.sky,
          for (final strip in art.strips) strip.file,
        ],
    };
    expect(used, isNotEmpty);
    for (final file in used) {
      expect(File('assets/scenes/$file').existsSync(), isTrue, reason: file);
      expect(pubspec, contains('    - assets/scenes/$file\n'), reason: file);
    }
    expect(pubspec, contains('    - assets/scenes/scenes.json\n'));
  });

  test('the pubspec bundles no scene picture that no scene uses', () {
    final used = {
      for (final set in library.values)
        for (final art in [set.day, set.dark]) ...[
          art.sky,
          for (final strip in art.strips) strip.file,
        ],
      // Shadow masks (`shadow` of a strip) are read from the raw json.
      for (final item in jsonDecode(source) as List)
        for (final key in ['diorama', 'diorama_dark'])
          for (final strip in (item[key]['strips'] as List))
            if (strip['shadow'] is String) strip['shadow'] as String,
    };
    final listed = RegExp(
      r'^    - assets/scenes/(.+\.webp)$',
      multiLine: true,
    ).allMatches(File('pubspec.yaml').readAsStringSync());
    for (final match in listed) {
      expect(used, contains(match.group(1)), reason: match.group(1));
    }
  });

  group('parseSceneArt', () {
    test('bad JSON and the wrong shape give an empty map', () {
      expect(parseSceneArt('not json'), isEmpty);
      expect(parseSceneArt('{}'), isEmpty);
    });

    test('a scene with a broken block is left out', () {
      final json = jsonEncode([
        {
          'id': 'a',
          'diorama': {'sky': 's', 'strips': []},
        },
        {'id': 'b'},
      ]);
      expect(parseSceneArt(json), isEmpty);
    });

    test('a missing front falls back to the last strip', () {
      final art = SceneArt.fromJson({
        'sky': 's.webp',
        'strips': [
          {'file': 'a.webp'},
          {'file': 'b.webp', 'y': 0.1, 'x': 0.5, 'w': 0.5},
        ],
      })!;
      expect(art.front, 1);
      expect(art.strips[0].w, 1);
      expect(art.strips[0].touchesBottom, isTrue);
      expect(art.strips[1].touchesBottom, isFalse);
    });

    test('a strip may name its flat shadow mask', () {
      final art = SceneArt.fromJson({
        'sky': 's.webp',
        'strips': [
          {'file': 'a.webp', 'shadow': 'x/shadow-0.webp'},
          {'file': 'b.webp', 'shadow': 3},
          {'file': 'c.webp'},
        ],
      })!;
      expect(art.strips[0].shadow, 'x/shadow-0.webp');
      expect(art.strips[1].shadow, isNull);
      expect(art.strips[2].shadow, isNull);
    });
  });

  group('parseScenePackIndex', () {
    String index(List<Object?> scenes, {int schema = 1}) =>
        jsonEncode({'schema': schema, 'scenes': scenes});

    test('reads each scene with its folder', () {
      final list = parseScenePackIndex(
        index([sceneEntry('pencil-test-a'), sceneEntry('ink-test-b')]),
        folder: '/docs/scene_pack/v3',
      );
      expect(list.map((s) => s.id), ['pencil-test-a', 'ink-test-b']);
      expect(list.first.title, 'Test a');
      expect(list.first.art.day.folder, '/docs/scene_pack/v3');
      expect(list.first.art.dark.sky, 'pencil-test-a/sky-tall-dark.webp');
      expect(list.first.art.day.files, [
        'pencil-test-a/sky-tall.webp',
        'pencil-test-a/strip-1.webp',
        'pencil-test-a/shadow-1.webp',
      ]);
    });

    test('refuses a bad index whole', () {
      final noDark = sceneEntry('pencil-test-a')..remove('diorama_dark');
      final escape = sceneEntry('pencil-test-a');
      (escape['diorama']! as Map)['sky'] = 'pencil-test-a/../../x.webp';
      final other = sceneEntry('pencil-test-a');
      (other['diorama']! as Map)['sky'] = 'ink-test-b/sky.webp';
      for (final bad in [
        '{',
        '[]',
        index([sceneEntry('pencil-test-a')], schema: 2),
        index([sceneEntry('pencil-test-a'), sceneEntry('pencil-test-a')]),
        index([sceneEntry('pencil-test-a', style: 'oil')]),
        index([
          {...sceneEntry('pencil-test-a'), 'id': 'Bad Id'},
        ]),
        index([
          {...sceneEntry('pencil-test-a'), 'title': ' '},
        ]),
        index([noDark]),
        index([escape]),
        index([other]),
      ]) {
        expect(
          () => parseScenePackIndex(bad, folder: '/f'),
          throwsFormatException,
          reason: bad,
        );
      }
    });
  });
}
