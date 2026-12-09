import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/scene_art_source.dart';

/// Fails to load the scene list the first [failures] times, then serves it.
class _FlakyBundle extends CachingAssetBundle {
  _FlakyBundle(this.failures);

  int failures;
  int loads = 0;

  @override
  Future<ByteData> load(String key) async => throw UnimplementedError();

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    loads++;
    if (failures-- > 0) throw FlutterError('No asset $key');
    return '[{"id":"a","diorama":{"sky":"a/s.webp","strips":[]},'
        '"diorama_dark":{"sky":"a/d.webp","strips":[]}}]';
  }
}

void main() {
  test(
    'a failed load gives an empty map and is tried again next time',
    () async {
      final bundle = _FlakyBundle(1);

      expect(await loadSceneArt(bundle), isEmpty);
      final second = await loadSceneArt(bundle);

      expect(second.keys, ['a']);
      expect(bundle.loads, 2);
    },
  );

  test('a successful load is kept for the bundle', () async {
    final bundle = _FlakyBundle(0);

    final first = loadSceneArt(bundle);
    expect(identical(loadSceneArt(bundle), first), isTrue);
    await first;
    expect(bundle.loads, 1);
  });
}
