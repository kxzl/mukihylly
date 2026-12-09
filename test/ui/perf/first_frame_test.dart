// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';

/// Opens [route] on a phone-sized screen with 12 mugs in the catalog and
/// [owned] of them on the Shelf, and settles every animation.
Future<void> open(
  WidgetTester tester,
  String route, {
  int owned = 0,
  bool reduced = false,
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final catalog = sampleCatalog();
  final store = fakeCollection(
    settings: AppSettings(
      motion: reduced ? MotionSetting.reduced : MotionSetting.system,
    ),
    entries: {
      for (final mug in catalog.mugs.take(owned))
        mug.id: CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1)),
    },
  );
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: catalog),
      collection: store,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(route);
  await tester.pumpAndSettle();
}

/// Widgets that make the engine draw a subtree into an offscreen layer, or
/// filter it, and so cost a render pass of their own.
final List<(String, Finder)> layerMakers = [
  ('Opacity', find.byType(Opacity)),
  ('ShaderMask', find.byType(ShaderMask)),
  ('BackdropFilter', find.byType(BackdropFilter)),
  ('ImageFiltered', find.byType(ImageFiltered)),
  ('ColorFiltered', find.byType(ColorFiltered)),
  (
    'ClipRRect with anti-aliasing',
    find.byWidgetPredicate(
      (w) =>
          w is ClipRRect &&
          (w.clipBehavior == Clip.antiAlias ||
              w.clipBehavior == Clip.antiAliasWithSaveLayer),
    ),
  ),
];

void main() {
  // The real fonts, so the screens lay out with the real glyph widths.
  setUpAll(loadBundledFonts);

  final screens = {
    'Shelf with 12 mugs': (AppRoutes.shelf, 12),
    'Not yet owned with 12 rows': (AppRoutes.missing, 0),
    'Settings': (AppRoutes.settings, 0),
    'Mug detail': (AppRoutes.mug('vd-1991-lantern'), 0),
    // Owned, so the copies stepper is drawn; at 0 copies its minus is off.
    'Owned mug detail': (AppRoutes.mug('vd-1991-lantern'), 1),
    'Overview': (AppRoutes.overview, 3),
  };

  group('no offscreen layer on a screen', () {
    for (final entry in screens.entries) {
      testWidgets(entry.key, (tester) async {
        final (route, owned) = entry.value;
        await open(tester, route, owned: owned);
        for (final (name, finder) in layerMakers) {
          expect(finder, findsNothing, reason: '$name on ${entry.key}');
        }
      });
    }
  });

  group('at rest nothing keeps a layer', () {
    for (final entry in screens.entries) {
      for (final reduced in [false, true]) {
        testWidgets('${entry.key}${reduced ? ', reduced motion' : ''}', (
          tester,
        ) async {
          final (route, owned) = entry.value;
          await open(tester, route, owned: owned, reduced: reduced);

          // Only the page itself may stay a repaint boundary. Every pop-up
          // item has gone back to a plain child, and no snapshot is held.
          final boundaries = tester
              .renderObjectList<RenderMotionPoseBox>(find.byType(MotionPoseBox))
              .where((box) => box.isRepaintBoundary);
          expect(boundaries.length, lessThanOrEqualTo(1), reason: entry.key);
          final snapshots = tester
              .widgetList<SnapshotWidget>(find.byType(SnapshotWidget))
              .where((w) => w.controller.allowSnapshotting);
          expect(snapshots, isEmpty, reason: entry.key);
        });
      }
    }
  });
}
