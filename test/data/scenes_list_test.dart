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
    expect(treatScenes.every((s) => s.treatUnlocks && !s.tipUnlocks), isTrue);
    expect(treatScenes.map((s) => s.id), [
      'pencil-midsummer-night',
      'pencil-bonfire-shore',
      'pencil-midsummer-meadow',
    ]);
  });

  test('the tip scenes match the json entries with unlock "tip"', () {
    expect(of(tipScenes), listed('tip'));
    expect(tipScenes.every((s) => s.tipUnlocks && !s.treatUnlocks), isTrue);
    expect(tipScenes.map((s) => s.id), [
      'ink-northern-lights',
      'ink-aurora-curtains',
      'ink-paper-aurora',
    ]);
  });

  test('every json entry is in exactly one list', () {
    expect(allScenes, hasLength(json.length));
    expect({for (final s in allScenes) s.id}, {for (final s in json) s['id']});
  });

  test('the treat scenes open together, the tip ones each on their own', () {
    final ids = [for (final s in treatScenes) s.id];
    for (final s in treatScenes) {
      expect(s.isAvailable(const []), isFalse);
      expect(s.isAvailable(ids), isTrue);
    }
    for (final s in tipScenes) {
      expect(s.isAvailable(ids), isFalse, reason: s.id);
    }
    expect(tipScenes[1].isAvailable([tipScenes[1].id]), isTrue);
    expect(tipScenes[0].isAvailable([tipScenes[1].id]), isFalse);
    expect(sceneById(treatScenes[2].id, unlocked: ids), treatScenes[2]);
    expect(sceneById(treatScenes[2].id), isNull);
  });
}
