import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';

/// The scene lists in `lib/ui/screens/settings/scenes.dart` against
/// `assets/scenes/scenes.json`: ids, titles, styles and unlock rules.
void main() {
  final json = (jsonDecode(
    File('assets/scenes/scenes.json').readAsStringSync(),
  ) as List).cast<Map<String, dynamic>>();

  List<(Object?, Object?, Object?)> listed(String? unlock) => [
    for (final s in json)
      if (s['unlock'] == unlock) (s['id'], s['title'], s['style']),
  ];

  List<(String, String, String)> of(List<SceneInfo> list) => [
    for (final s in list) (s.id, s.title, s.style.name),
  ];

  test('free scenes match the json entries with no unlock', () {
    expect(of(scenes), listed(null));
  });

  test('the treat scenes match the json entries with unlock "treat"', () {
    expect(of(treatScenes), listed('treat'));
    expect(treatScenes.every((s) => s.treatUnlocks), isTrue);
    expect(treatScenes.map((s) => s.id), [
      'pencil-midsummer-night',
      'pencil-bonfire-shore',
      'pencil-midsummer-meadow',
    ]);
  });

  test('the aurora scenes and the verandah are free', () {
    expect(
      scenes.map((s) => s.id),
      containsAll([
        'pencil-northern-lights',
        'pencil-winter-village',
        'pencil-starry-verandah',
      ]),
    );
    expect(scenes.every((s) => s.isAvailable(const [])), isTrue);
  });

  test('every json entry is in exactly one list', () {
    expect(allScenes, hasLength(json.length));
    expect({for (final s in allScenes) s.id}, {for (final s in json) s['id']});
  });

  test('the treat scenes open together', () {
    final ids = [for (final s in treatScenes) s.id];
    for (final s in treatScenes) {
      expect(s.isAvailable(const []), isFalse);
      expect(s.isAvailable(ids), isTrue);
    }
    expect(sceneById(treatScenes[2].id, unlocked: ids), treatScenes[2]);
    expect(sceneById(treatScenes[2].id), isNull);
  });

  test('the scene pack scenes are not bundled and are marked', () {
    final bundled = {for (final s in json) s['id']};
    for (final s in packScenes) {
      expect(bundled, isNot(contains(s.id)), reason: s.id);
      expect(s.fromPack, isTrue, reason: s.id);
      expect(s.treatUnlocks, isFalse, reason: s.id);
    }
    expect({for (final s in packScenes) s.id}, hasLength(packScenes.length));
  });

  test('the pack sources hold exactly the pack scenes, with every file', () {
    final src = (jsonDecode(
      File('tools/scenes/pack-src/scenes.json').readAsStringSync(),
    ) as List).cast<Map<String, dynamic>>();
    expect(
      [for (final s in src) (s['id'], s['title'], s['style'])],
      [for (final s in packScenes) (s.id, s.title, s.style.name)],
    );
    for (final s in src) {
      for (final block in ['diorama', 'diorama_dark']) {
        final art = s[block] as Map<String, dynamic>;
        final files = [
          art['sky'] as String,
          for (final strip in art['strips'] as List) ...[
            strip['file'] as String,
            if (strip['shadow'] != null) strip['shadow'] as String,
          ],
        ];
        for (final f in files) {
          expect(
            File('tools/scenes/pack-src/$f').existsSync(),
            isTrue,
            reason: f,
          );
        }
      }
    }
  });
}
