import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Pop-up book: every scene strip has a flat shadow mask (made by
/// `tools/pencil/popup_edges.py`), listed in `scenes.json` and bundled.
void main() {
  final scenes =
      jsonDecode(File('assets/scenes/scenes.json').readAsStringSync()) as List;
  final pubspec = File('pubspec.yaml').readAsStringSync();

  test('every strip of both blocks has a shadow file that is bundled', () {
    expect(scenes, isNotEmpty);
    for (final scene in scenes) {
      final id = scene['id'] as String;
      for (final key in ['diorama', 'diorama_dark']) {
        final strips = scene[key]['strips'] as List;
        expect(strips, isNotEmpty, reason: '$id $key');
        for (final strip in strips) {
          final shadow = strip['shadow'];
          expect(shadow, isA<String>(), reason: '$id ${strip['file']}');
          final path = shadow as String;
          expect(path, startsWith('$id/shadow-'), reason: path);
          expect(
            File('assets/scenes/$path').existsSync(),
            isTrue,
            reason: path,
          );
          expect(
            pubspec,
            contains('    - assets/scenes/$path\n'),
            reason: path,
          );
        }
      }
    }
  });

  test('a shadow is named after its strip number', () {
    for (final scene in scenes) {
      for (final key in ['diorama', 'diorama_dark']) {
        for (final strip in scene[key]['strips'] as List) {
          final n = RegExp(r'strip-(\d+)').firstMatch(strip['file'] as String)!;
          expect(
            strip['shadow'],
            matches('^${scene['id']}/shadow-${n[1]}(-dark)?\\.webp\$'),
          );
        }
      }
    }
  });

  test(
    'masks stay under 40 KB per scene and strips under 200 KB per block',
    () {
      for (final scene in scenes) {
        final masks = <String>{};
        for (final key in ['diorama', 'diorama_dark']) {
          var total = 0;
          for (final strip in scene[key]['strips'] as List) {
            masks.add(strip['shadow'] as String);
            total += File('assets/scenes/${strip['file']}').lengthSync();
          }
          expect(total, lessThan(200000), reason: '${scene['id']} $key');
        }
        final size = masks
            .map((m) => File('assets/scenes/$m').lengthSync())
            .fold<int>(0, (a, b) => a + b);
        expect(size, lessThan(40000), reason: scene['id'] as String);
      }
    },
  );

  // Drawn by tools/pencil/hand/build.py.
  test('an open scene is one rigid picture on the crease', () {
    final open = [
      for (final s in scenes)
        if (s['diorama']['open'] == true) s,
    ];
    expect(open, isNotEmpty);
    for (final scene in open) {
      for (final key in ['diorama', 'diorama_dark']) {
        final art = scene[key] as Map;
        expect(art['open'], isTrue, reason: '${scene['id']} $key');
        final strips = art['strips'] as List;
        expect(art['front'], strips.length - 1);
        for (final strip in strips) {
          expect(strip['y'], 0, reason: strip['file'] as String);
        }
      }
    }
  });
}
