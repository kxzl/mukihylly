import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/outline_region.dart';
import 'package:mukihylly/ui/widgets/mug_outline.dart';

void main() {
  test('the outline height ratio is the drawn outline\'s', () {
    expect(OutlineGeometry.aspect, MugOutline.aspect);
  });

  test('the outline sits at 72 % of the width, above the middle', () {
    final r = OutlineGeometry.outlineRect(const Size(400, 800));
    expect(r.width, closeTo(288, 1e-9));
    expect(r.height, closeTo(288 * 0.92, 1e-9));
    expect(r.center.dx, closeTo(200, 1e-9));
    // Alignment y -0.2: 40 % of the free height above it.
    expect(r.top, closeTo((800 - r.height) * 0.4, 1e-9));
  });

  test('a frame of the view\'s own shape maps one to one', () {
    const view = Size(400, 800);
    final region = OutlineGeometry.outlineRegion(view, 0.5);
    final r = OutlineGeometry.outlineRect(view);
    final grown = r.width * OutlineGeometry.pad;
    expect(region.left, closeTo((r.left - grown) / 400, 1e-9));
    expect(region.right, closeTo((r.right + grown) / 400, 1e-9));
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
}
