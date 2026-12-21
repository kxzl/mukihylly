import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

void main() {
  const style = PencilStyle.light;

  test('the standing pieces have a die-cut outline for a shadow', () {
    expect(
      WhimsyPainter(
        style,
        kind: WhimsyKind.squirrel,
      ).silhouetteAt(const Size(46, 52)),
      isNotNull,
    );
    for (final pose in [0, 1, 10]) {
      expect(
        WhimsyPainter(
          style,
          kind: WhimsyKind.plant,
          pose: pose,
        ).silhouetteAt(const Size(45, 72)),
        isNotNull,
      );
    }
  });

  test('the step dressings are flat: no outline, so no shadow', () {
    for (final kind in [
      WhimsyKind.snow,
      WhimsyKind.leaves,
      WhimsyKind.spring,
    ]) {
      expect(
        WhimsyPainter(
          style,
          kind: kind,
          length: 200,
        ).silhouetteAt(WhimsyPainter.dressSize(kind, 200)),
        isNull,
      );
    }
  });

  test('every pose and length is a picture of its own', () {
    final keys = {
      for (final pose in [0, 1, 5, 10])
        WhimsyPainter(style, kind: WhimsyKind.plant, pose: pose).cacheKey,
      WhimsyPainter(style, kind: WhimsyKind.snow, length: 100).cacheKey,
      WhimsyPainter(style, kind: WhimsyKind.snow, length: 200).cacheKey,
      WhimsyPainter(PencilStyle.dark, kind: WhimsyKind.snow).cacheKey,
    };
    expect(keys.length, 7);
  });

  test('a dressing is the height of a step top face or less, plus margins', () {
    expect(WhimsyPainter.dressSize(WhimsyKind.snow, 100), const Size(103, 14));
    expect(
      WhimsyPainter.dressSize(WhimsyKind.spring, 100),
      const Size(103, 23),
    );
  });
}
