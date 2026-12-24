import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/outline_region.dart';
import 'package:mukihylly/ui/widgets/mug_outline.dart';

void main() {
  test('the outline height ratio is the drawn outline\'s', () {
    expect(OutlineGeometry.aspect, MugOutline.aspect);
  });

  test('the outline sits at 90 % of the width, above the middle', () {
    final r = OutlineGeometry.outlineRect(const Size(400, 800));
    expect(r.width, closeTo(360, 1e-9));
    expect(r.height, closeTo(360 * 0.92, 1e-9));
    expect(r.center.dx, closeTo(200, 1e-9));
    // Alignment y -0.2: 40 % of the free height above it.
    expect(r.top, closeTo((800 - r.height) * 0.4, 1e-9));
  });

  test('a frame of the view\'s own shape maps one to one', () {
    const view = Size(400, 800);
    final region = OutlineGeometry.outlineRegion(view, 0.5);
    final r = OutlineGeometry.outlineRect(view);
    final grown = r.width * OutlineGeometry.pad;
    // The outline is nearly as wide as the view: the padding is cut at the
    // frame's edge.
    expect(region.left, closeTo(max(0.0, (r.left - grown) / 400), 1e-9));
    expect(region.right, closeTo(min(1.0, (r.right + grown) / 400), 1e-9));
    final grownY = r.height * OutlineGeometry.pad;
    expect(region.top, closeTo((r.top - grownY) / 800, 1e-9));
  });

  test('a big outline, and the crop follows it', () {
    expect(OutlineGeometry.widthShare, 0.9);
    // A 19.5:9 phone, 16:9 stream: the crop covers the outline's area.
    const view = Size(384, 777);
    final r = OutlineGeometry.outlineRect(view);
    final region = OutlineGeometry.outlineRegion(view, 9 / 16);
    final frameW = 9 / 16 * view.height;
    final ox = (view.width - frameW) / 2;
    expect(region.left, lessThanOrEqualTo((r.left - ox) / frameW));
    expect(region.right, greaterThanOrEqualTo((r.right - ox) / frameW));
    expect(region.top, lessThanOrEqualTo(r.top / view.height));
    expect(region.bottom, greaterThanOrEqualTo(r.bottom / view.height));
  });

  test('a wider frame is cropped at the sides, as the preview is', () {
    // A 9:16 view and a 3:4 frame: the frame is scaled to the view's height,
    // so its sides are cut off and the outline covers less of its width.
    const view = Size(360, 640);
    final narrow = OutlineGeometry.outlineRegion(view, 9 / 16);
    final wide = OutlineGeometry.outlineRegion(view, 3 / 4);
    expect(wide.right - wide.left, lessThan(narrow.right - narrow.left));
    // Both stay inside the frame and around its middle.
    expect(wide.left, inInclusiveRange(0.0, 0.5));
    expect(wide.right, inInclusiveRange(0.5, 1.0));
  });

  test('a wide view keeps the whole outline; a phone keeps its size', () {
    for (final view in const [
      Size(673, 791),
      Size(841, 623),
      Size(1280, 750),
      Size(960, 550),
    ]) {
      final r = OutlineGeometry.outlineRect(view);
      expect(r.top, greaterThan(0));
      expect(r.height, lessThanOrEqualTo(view.height * 0.56 + 0.01));
      expect(r.height / r.width, closeTo(OutlineGeometry.aspect, 0.001));
      expect(r.center.dx, view.width / 2);
    }
    for (final view in const [Size(320, 548), Size(360, 590), Size(412, 865)]) {
      expect(
        OutlineGeometry.outlineRect(view).width,
        closeTo(view.width * OutlineGeometry.widthShare, 0.001),
      );
    }
  });
}
