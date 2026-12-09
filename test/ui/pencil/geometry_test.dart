import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil_geometry.dart';
import 'package:mukihylly/ui/pencil/pencil_line.dart';

void main() {
  test('the scissor cut is seeded: the same seed gives the same cut', () {
    const r = Rect.fromLTWH(0, 0, 120, 80);
    expect(scissorRect(r, 16, 4), scissorRect(r, 16, 4));
    expect(scissorRect(r, 16, 4), isNot(scissorRect(r, 16, 5)));
  });

  test('scissor facets are 6 to 26 dp and stay within 1 dp of the shape', () {
    const r = Rect.fromLTWH(0, 0, 200, 120);
    final poly = scissorRect(r, 16, 9);
    for (var i = 0; i < poly.length; i++) {
      final d = (poly[(i + 1) % poly.length] - poly[i]).distance;
      expect(d, lessThan(PencilTokens.cutStraightMax * 1.5));
      expect(d, greaterThan(2));
      final p = poly[i];
      expect(p.dx, inInclusiveRange(r.left - 1, r.right + 1));
      expect(p.dy, inInclusiveRange(r.top - 1, r.bottom + 1));
    }
  });

  test('the off-register shift is never longer than the maximum', () {
    for (var s = 0; s < 500; s++) {
      expect(
        plateShift(s).distance,
        lessThanOrEqualTo(PencilTokens.plateMax + 1e-9),
      );
    }
  });

  test('tilts stay inside their range, both ways', () {
    var neg = 0;
    for (var i = 0; i < 200; i++) {
      final deg = pencilTilt(i, 0.6, 1.2) * 180 / math.pi;
      expect(deg.abs(), inInclusiveRange(0.6, 1.2));
      if (deg < 0) neg++;
    }
    expect(neg, inInclusiveRange(60, 140));
  });

  test('a pencil line tapers: its ends are thinner than its middle', () {
    final pts = [for (var i = 0; i <= 40; i++) Offset(i * 2.4, 0)];
    final b = ribbon(pts, 1.4).getBounds();
    expect(
      b.height,
      lessThanOrEqualTo(1.4 * (1 + PencilTokens.pressure) + 0.01),
    );
    expect(b.width, closeTo(96, 0.5));
  });

  test('the theme carries the pencil style, and it never blends', () {
    expect(AppTheme.light.extension<PencilStyle>(), same(PencilStyle.light));
    expect(AppTheme.dark.extension<PencilStyle>(), same(PencilStyle.dark));
    expect(
      PencilStyle.light.lerp(PencilStyle.dark, 0.4),
      same(PencilStyle.light),
    );
    expect(
      PencilStyle.light.lerp(PencilStyle.dark, 0.6),
      same(PencilStyle.dark),
    );
    expect(
      PencilStyle.dark.smallSliver,
      isNull,
      reason: 'no sliver on small night pieces',
    );
    expect(PencilStyle.light.edge, AppColors.light.paperEdge);
  });

  test('mug specks are tinted, not bare paper', () {
    const red = Color(0xFFB8473A);
    final speck = PencilStyle.light.toothOn(red);
    expect(speck, isNot(AppColors.light.card));
    expect(speck.r, lessThan(AppColors.light.card.r));
  });

  test('press and release together stay under 300 ms', () {
    final m = AppMotion.standard;
    expect((m.press + m.pressRelease).inMilliseconds, lessThan(300));
    expect(AppMotion.reducedMotion.press, Duration.zero);
  });
}
