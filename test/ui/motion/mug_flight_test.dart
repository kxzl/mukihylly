// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/missing/missing_body.dart';
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_mug.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';

import '../../helpers/fake_catalog.dart';
import 'motion_test_utils.dart';

/// Opens [route] on a phone-sized screen with [owned] mugs of the sample
/// catalog on the Shelf, and settles.
Future<CollectionStore> openApp(
  WidgetTester tester,
  String route, {
  int owned = 0,
  bool reduced = false,
  bool warm = false,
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
  if (warm) {
    // Home builds its hidden pages offstage when idle, as on a phone.
    for (int i = 0; i < 3; i++) {
      await tester.pump(ms(BookMotion.warmIdle + 50));
      await tester.pump();
    }
  }
  return store;
}

/// The mug tags of the heroes on screen.
List<MugFlightTag> mugTags(WidgetTester tester) => tester
    .widgetList<Hero>(find.byType(Hero))
    .map((h) => h.tag)
    .whereType<MugFlightTag>()
    .toList();

Finder get shuttle => find.byType(MugFlightShuttle);

/// Steps through a flight in 20 ms frames and checks the layer tree on each:
/// no filter or clip layer, and every partly transparent [OpacityLayer] is the
/// page fade drawing its page from a snapshot, not a live subtree.
Future<void> flightLayersAreClean(WidgetTester tester, String way) async {
  for (int i = 0; i < 14; i++) {
    await tester.pump(ms(20));
    final layers = tester.layers;
    for (final layer in layers) {
      expect(
        layer,
        isNot(
          anyOf(
            isA<ImageFilterLayer>(),
            isA<BackdropFilterLayer>(),
            isA<ShaderMaskLayer>(),
            isA<ColorFilterLayer>(),
          ),
        ),
        reason: '$way frame $i',
      );
    }
    final fading = layers
        .whereType<OpacityLayer>()
        .where((l) => (l.alpha ?? 255) < 255)
        .length;
    // The boxes that may fade: the page box of the mug route, while its page
    // is drawn from a snapshot.
    final snapshotted = find
        .ancestor(
          of: find.byType(MugDetailScreen, skipOffstage: false),
          matching: find.byType(MotionPoseBox),
        )
        .evaluate()
        .where((e) {
          final box = e.renderObject! as RenderMotionPoseBox;
          final o = box.pose.opacityAt(box.animation.value);
          if (o <= 0 || o >= 1) return false;
          final snap = find.descendant(
            of: find.byWidget(e.widget),
            matching: find.byType(SnapshotWidget),
          );
          return snap.evaluate().isNotEmpty &&
              tester
                  .widget<SnapshotWidget>(snap.first)
                  .controller
                  .allowSnapshotting;
        })
        .length;
    expect(fading, lessThanOrEqualTo(snapshotted), reason: '$way frame $i');
  }
}

void main() {
  group('tokens', () {
    test('the flight is under 300 ms both ways', () {
      const AppMotion m = AppMotion.standard;
      expect(m.mugFlight, ms(280));
      expect(m.mugFlightBack, ms(240));
      expect(m.mugFlight, lessThan(ms(300)));
      expect(m.mugFlightBack, lessThan(ms(300)));
    });

    test('reduced motion is the 150 ms fade', () {
      const AppMotion r = AppMotion.reducedMotion;
      expect(r.mugFlight, ms(150));
      expect(r.mugFlightBack, ms(150));
      expect(r.flightSettle, Curves.linear);
    });

    test('the flight phases are in order', () {
      expect(AppMotion.flightTravelStart, lessThan(AppMotion.flightLiftPeak));
      expect(AppMotion.flightLiftPeak, lessThan(AppMotion.flightLiftEnd));
      expect(AppMotion.flightLiftEnd, lessThan(AppMotion.flightTravelEnd));
      expect(AppMotion.flightTravelEnd, lessThan(1));
    });
  });

  group('SpringCurve', () {
    const SpringCurve curve = SpringCurve(ratio: 0.62, stiffness: 53);

    test('starts at 0 and lands exactly on 1', () {
      expect(curve.transform(0), 0);
      expect(curve.transform(1), 1);
      expect(curve.transform(0.999), closeTo(1, 0.01));
    });

    test('follows the SDK spring', () {
      final SpringSimulation sim = SpringSimulation(
        SpringDescription.withDampingRatio(mass: 1, stiffness: 53, ratio: 0.62),
        0,
        1,
        0,
      );
      for (double t = 0.05; t < 1; t += 0.05) {
        // Within the small residual that is taken out over the run.
        expect(curve.transform(t), closeTo(sim.x(t), 0.006), reason: '$t');
      }
    });

    test('overshoots once, by 6 to 10 percent', () {
      double peak = 0;
      int runsAbove = 0;
      bool above = false;
      for (int i = 1; i < 1000; i++) {
        final double v = curve.transform(i / 1000);
        if (v > peak) peak = v;
        final bool now = v > 1.002;
        if (now && !above) runsAbove++;
        above = now;
      }
      expect(peak, inInclusiveRange(1.06, 1.10));
      expect(runsAbove, 1);
      // Any swing back below 1 is too small to see.
      for (int i = 600; i < 1000; i++) {
        expect(curve.transform(i / 1000), greaterThan(0.99));
      }
    });
  });

  group('MugLiftPose', () {
    test('flat at take-off and from the end of the lift on', () {
      const MugLiftPose pose = MugLiftPose();
      const Size size = Size(64, 64);
      for (final double t in [0.0, AppMotion.flightLiftEnd, 0.9, 1.0]) {
        expect(MugLiftPose.lift(t), 0, reason: '$t');
        expect(pose.writeTransform(Matrix4.identity(), t, size), isFalse);
      }
      expect(pose.opacityAt(0.5), 1);
    });

    test('lifted most at the peak: bigger, higher, tipped', () {
      const MugLiftPose pose = MugLiftPose();
      const Size size = Size(100, 100);
      expect(MugLiftPose.lift(AppMotion.flightLiftPeak), 1);
      final Matrix4 m = Matrix4.identity();
      expect(pose.writeTransform(m, AppMotion.flightLiftPeak, size), isTrue);
      final Offset centre = MatrixUtils.transformPoint(m, const Offset(50, 50));
      expect(centre.dx, closeTo(50, 0.001));
      expect(centre.dy, closeTo(50 - AppMotion.flightLiftRise, 0.001));
      expect(m.getMaxScaleOnAxis(), closeTo(AppMotion.flightLiftScale, 0.001));
    });
  });

  group('MugFlightRectTween', () {
    const Rect shelf = Rect.fromLTWH(20, 500, 64, 64);
    const Rect page = Rect.fromLTWH(120, 100, 160, 160);

    test('begins and ends on the two places', () {
      final MugFlightRectTween tween = MugFlightRectTween(
        begin: shelf,
        end: page,
      );
      expect(tween.transform(0), shelf);
      expect(tween.transform(1), page);
      expect(
        tween.lerp(AppMotion.flightTravelStart / 2)!.center,
        shelf.center,
        reason: 'waits while it lifts',
      );
      final Rect there = tween.lerp(AppMotion.flightTravelEnd)!;
      expect(there.center.dx, closeTo(page.center.dx, 0.001));
      expect(there.center.dy, closeTo(page.center.dy, 0.001));
    });

    test('lands a touch too big, then settles', () {
      final MugFlightRectTween tween = MugFlightRectTween(
        begin: shelf,
        end: page,
      );
      double widest = 0;
      for (int i = 1; i < 100; i++) {
        final double w = tween.lerp(i / 100)!.width;
        if (w > widest) widest = w;
      }
      final double grow = page.width - shelf.width;
      expect(widest, greaterThan(page.width));
      expect(widest - page.width, lessThan(grow * 0.1));
    });
  });

  group('route picking', () {
    test('the mug route flies, every other route turns the page', () {
      expect(
        AppRoutes.onGenerateRoute(RouteSettings(name: AppRoutes.mug('x'))),
        isA<MugFlightRoute<void>>(),
      );
      for (final String name in [
        AppRoutes.home,
        AppRoutes.shelf,
        AppRoutes.missing,
        AppRoutes.missingWishlist,
        AppRoutes.series('Lantern'),
        AppRoutes.overview,
        AppRoutes.settings,
        AppRoutes.scenery,
        AppRoutes.sponsors,
        AppRoutes.about,
      ]) {
        expect(
          AppRoutes.onGenerateRoute(RouteSettings(name: name)),
          isA<PageTurnRoute<void>>(),
          reason: name,
        );
      }
      expect(
        AppRoutes.onUnknownRoute(const RouteSettings(name: '/nope')),
        isA<PageTurnRoute<void>>(),
      );
    });

    test('MugFlightRoute runs for the flight tokens', () {
      final MugFlightRoute<void> route = MugFlightRoute<void>(
        builder: (BuildContext context) => const SizedBox(),
      );
      expect(route.transitionDuration, ms(280));
      expect(route.reverseTransitionDuration, ms(240));
    });
  });

  group('Hero tags', () {
    testWidgets('unique on the Shelf', (tester) async {
      await openApp(tester, AppRoutes.shelf, owned: 12);
      final tags = mugTags(tester);
      expect(tags, isNotEmpty);
      expect(tags.toSet().length, tags.length);
    });

    testWidgets('unique on Not yet owned', (tester) async {
      await openApp(tester, AppRoutes.missing);
      final tags = mugTags(tester);
      expect(tags, isNotEmpty);
      expect(tags.toSet().length, tags.length);
    });

    testWidgets('unique on the page of a series', (tester) async {
      await openApp(tester, AppRoutes.series('Valley Days'), owned: 12);
      final tags = mugTags(tester);
      expect(tags, isNotEmpty);
      expect(tags.toSet().length, tags.length);
    });

    testWidgets('one on the mug detail, the mug of the page', (tester) async {
      await openApp(tester, AppRoutes.mug('vd-1991-lantern'));
      expect(mugTags(tester), [const MugFlightTag('vd-1991-lantern')]);
    });

    test('tags compare by mug id', () {
      expect(const MugFlightTag('a'), const MugFlightTag('a'));
      expect(const MugFlightTag('a'), isNot(const MugFlightTag('b')));
      expect(const MugFlightTag('a'), isNot('a'));
    });
  });

  group('flight in the app', () {
    testWidgets('the shelf mug flies into the detail page and back', (
      tester,
    ) async {
      await openApp(tester, AppRoutes.shelf, owned: 3);
      final Finder first = find.byType(ShelfMug).first;
      final String id = tester.widget<ShelfMug>(first).mug.id;
      final Rect onShelf = tester.getRect(
        find.descendant(of: first, matching: find.byType(MugHero)),
      );

      await tester.tap(first);
      await tester.pump(); // the route is pushed, its page is built offstage
      await tester.pump(); // the flight starts after that frame
      expect(
        ModalRoute.of(tester.element(find.byType(MugDetailScreen))),
        isA<MugFlightRoute<void>>(),
      );
      await tester.pump(ms(20));
      expect(shuttle, findsOneWidget);

      // In the air the card is drawn from one snapshot.
      final SnapshotWidget snap = tester.widget<SnapshotWidget>(
        find.descendant(of: shuttle, matching: find.byType(SnapshotWidget)),
      );
      expect(snap.controller.allowSnapshotting, isTrue);
      final Rect early = tester.getRect(shuttle);
      expect(early.center.dx, closeTo(onShelf.center.dx, 1));

      await tester.pump(ms(140));
      final Rect mid = tester.getRect(shuttle);
      expect(mid.width, greaterThan(onShelf.width));

      await tester.pump(ms(140));
      await tester.pump();
      expect(shuttle, findsNothing, reason: 'landed in 280 ms');
      await tester.pumpAndSettle();
      final Finder pageHero = find.byWidgetPredicate(
        (w) => w is Hero && w.tag == MugFlightTag(id),
      );
      expect(tester.getSize(pageHero), const Size(200, 200));

      // Back: the card flies home to the shelf.
      Navigator.of(tester.element(find.byType(MugDetailScreen))).pop();
      await tester.pump();
      await tester.pump(ms(20));
      expect(shuttle, findsOneWidget);
      await tester.pump(ms(240));
      await tester.pumpAndSettle();
      expect(shuttle, findsNothing);
      expect(find.byType(MugDetailScreen), findsNothing);
      expect(
        tester.getRect(
          find.descendant(
            of: find.byType(ShelfMug).first,
            matching: find.byType(MugHero),
          ),
        ),
        onShelf,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a mug never flies to a hidden Home page (review 131 M1)', (
      tester,
    ) async {
      final store = await openApp(
        tester,
        AppRoutes.shelf,
        owned: 3,
        warm: true,
      );
      expect(find.byType(MissingBody, skipOffstage: false), findsOneWidget);
      final String id = tester
          .widget<ShelfMug>(find.byType(ShelfMug).first)
          .mug
          .id;
      await tester.tap(find.byType(ShelfMug).first);
      await tester.pumpAndSettle();
      // Now only the hidden Not yet owned page shows this mug.
      store.mark(id, Mark.wishlist);
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(MugDetailScreen))).pop();
      await tester.pump();
      for (int i = 0; i < 30; i++) {
        await tester.pump(ms(10));
        expect(shuttle, findsNothing, reason: 'frame $i');
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('a Not yet owned row flies too', (tester) async {
      await openApp(tester, AppRoutes.missing);
      await tester.tap(find.byType(MugHero).first);
      await tester.pump();
      await tester.pump();
      await tester.pump(ms(20));
      expect(shuttle, findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(MugDetailScreen), findsOneWidget);
      expect(shuttle, findsNothing);
    });

    testWidgets('the spread stands up around the mug once it has landed', (
      tester,
    ) async {
      await openApp(tester, AppRoutes.shelf, owned: 3);
      await tester.tap(find.byType(ShelfMug).first);
      await tester.pump();
      await tester.pump();
      // Every standing piece of the page reads this one value.
      final Animation<double> stand = BookPage.of(
        tester.element(find.byType(MugHero).last),
      ).stand;
      final Animation<double> route = ModalRoute.of(
        tester.element(find.byType(MugDetailScreen)),
      )!.animation!;
      expect(find.byType(StandUp), findsWidgets);
      // The card is in the air until the route is done, then it lands in
      // the page's Hero. (A1's BookPage reads the route too early to hold
      // the spread flat during the flight: A2 makes it wait.)
      while (!route.isCompleted) {
        expect(find.byType(MugFlightShuttle), findsOneWidget);
        await tester.pump(ms(10));
      }
      for (int i = 0; i < 35; i++) {
        await tester.pump(ms(10));
      }
      expect(find.byType(MugFlightShuttle), findsNothing);
      expect(stand.value, 1);
      await tester.pumpAndSettle();
    });

    testWidgets('reduced motion: a plain fade, no flight', (tester) async {
      await openApp(tester, AppRoutes.shelf, owned: 3, reduced: true);
      await tester.tap(find.byType(ShelfMug).first);
      await tester.pump();
      await tester.pump();
      RenderMotionPoseBox pageBox() => tester.renderObject<RenderMotionPoseBox>(
        find
            .ancestor(
              of: find.byType(MugDetailScreen),
              matching: find.byType(MotionPoseBox),
            )
            .first,
      );
      expect(pageBox().pose, isA<FadePose>());
      for (int i = 0; i < 30; i++) {
        expect(shuttle, findsNothing, reason: 'frame $i');
        await tester.pump(ms(10));
      }
      // The fade is done at 150 ms; the route runs on to 280 ms.
      expect(opacityOf(pageBox()), 1);
      await tester.pumpAndSettle();

      Navigator.of(tester.element(find.byType(MugDetailScreen))).pop();
      await tester.pump();
      for (int i = 0; i < 24; i++) {
        expect(shuttle, findsNothing, reason: 'back, frame $i');
        await tester.pump(ms(10));
      }
      await tester.pumpAndSettle();
      expect(find.byType(MugDetailScreen), findsNothing);
    });
  });

  group('perf during the flight', () {
    /// Taps the first shelf mug and records, for each frame of the flight
    /// after the first two, which widgets were built again.
    Future<List<Map<String, int>>> flyAndCount(WidgetTester tester) async {
      await openApp(tester, AppRoutes.shelf, owned: 12, warm: true);
      await tester.tap(find.byType(ShelfMug).first);
      await tester.pump();
      await tester.pump();
      await tester.pump(ms(10)); // the shuttle is built and snapshotted
      final List<Map<String, int>> frames = [];
      Map<String, int> now = {};
      debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
        final String type = e.widget.runtimeType.toString();
        now[type] = (now[type] ?? 0) + 1;
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      while (find.byType(MugFlightShuttle).evaluate().isNotEmpty) {
        now = {};
        await tester.pump(ms(16));
        frames.add(now);
      }
      debugOnRebuildDirtyWidget = null;
      return frames;
    }

    testWidgets('no text, picture or page is built again while it flies', (
      tester,
    ) async {
      final frames = await flyAndCount(tester);
      expect(frames.length, greaterThan(10));
      // The last frame is the landing: the hero swaps placeholder for child.
      for (final frame in frames.take(frames.length - 1)) {
        for (final type in [
          'Text',
          'RichText',
          'MugPicture',
          'CatalogMugImage',
          'MugImage',
          'Image',
          'MugDetailScreen',
          'ShelfMug',
          'PencilIcon',
        ]) {
          expect(frame[type], isNull, reason: '$type built again: $frame');
        }
        // What does build each frame is small and cheap: the hero overlay
        // (its Positioned box) and the two routes' transition wrappers, which
        // pass their page through unchanged.
        expect(
          frame.keys.toSet().difference({
            'AnimatedBuilder',
            'Positioned',
            'ListenableBuilder',
            'PaperSlideTransition',
            '_EdgeLine',
            '_MugPageTurn',
            '_TurnEdge',
          }),
          isEmpty,
          reason: '$frame',
        );
      }
    });

    testWidgets('no offscreen layer in the flight or the page fade', (
      tester,
    ) async {
      // A mug from Not yet owned: its detail page has no layer of its own
      // (see first_frame_test), so any layer here would be the flight's.
      await openApp(tester, AppRoutes.missing, warm: true);
      await tester.tap(find.byType(MugHero).first);
      await tester.pump();
      await tester.pump();
      await flightLayersAreClean(tester, 'push');
      await tester.pumpAndSettle();

      Navigator.of(tester.element(find.byType(MugDetailScreen))).pop();
      await tester.pump();
      await flightLayersAreClean(tester, 'pop');
      await tester.pumpAndSettle();
    });

    testWidgets('after landing nothing keeps a layer or a snapshot', (
      tester,
    ) async {
      await openApp(tester, AppRoutes.shelf, owned: 12);
      await tester.tap(find.byType(ShelfMug).first);
      await tester.pumpAndSettle();
      final boundaries = tester
          .renderObjectList<RenderMotionPoseBox>(find.byType(MotionPoseBox))
          .where((box) => box.isRepaintBoundary);
      expect(boundaries.length, lessThanOrEqualTo(1));
      final snapshots = tester
          .widgetList<SnapshotWidget>(find.byType(SnapshotWidget))
          .where((w) => w.controller.allowSnapshotting);
      expect(snapshots, isEmpty);
    });
  });

  group('review fixes', () {
    testWidgets('reduced motion turned on while away: the shelf spot is filled '
        'again after the pop', (tester) async {
      await openApp(tester, AppRoutes.shelf, owned: 3);
      await tester.tap(find.byType(ShelfMug).first);
      await tester.pumpAndSettle();

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpAndSettle();

      Navigator.of(tester.element(find.byType(MugDetailScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(MugDetailScreen), findsNothing);
      for (final mug in find.byType(ShelfMug).evaluate()) {
        expect(
          find.descendant(
            of: find.byWidget(mug.widget),
            matching: find.byType(MugPicture),
          ),
          findsOneWidget,
          reason: 'no outline left where the picture belongs',
        );
      }
    });

    testWidgets('the page turns from a snapshot, live at rest', (tester) async {
      await openApp(tester, AppRoutes.shelf, owned: 3);
      await tester.tap(find.byType(ShelfMug).first);
      await tester.pump();
      await tester.pump();
      await tester.pump(ms(20));
      SnapshotController page() => tester
          .widget<SnapshotWidget>(
            find
                .ancestor(
                  of: find.byType(MugDetailScreen),
                  matching: find.byType(SnapshotWidget),
                )
                .first,
          )
          .controller;
      expect(page().allowSnapshotting, isTrue);
      await tester.pumpAndSettle();
      expect(page().allowSnapshotting, isFalse);
      Navigator.of(tester.element(find.byType(MugDetailScreen))).pop();
      await tester.pump();
      await tester.pump(ms(20));
      expect(page().allowSnapshotting, isTrue);
      await tester.pumpAndSettle();
    });

    testWidgets('only the die-cut mug flies: hidden from screen readers, '
        'no card or paper drawn behind it', (tester) async {
      await openApp(tester, AppRoutes.shelf, owned: 3);
      await tester.tap(find.byType(ShelfMug).first);
      await tester.pump();
      await tester.pump();
      await tester.pump(ms(40));
      expect(
        find.descendant(of: shuttle, matching: find.byType(ExcludeSemantics)),
        findsWidgets,
      );
      // Everything the shuttle paints comes from the mug picture inside its
      // snapshot: no painter of its own around it (art pass F5: a square
      // paper card flew behind the mug).
      final Finder picture = find.descendant(
        of: shuttle,
        matching: find.byType(SnapshotWidget),
      );
      expect(picture, findsOneWidget);
      final Set<Element> inPicture = find
          .descendant(of: picture, matching: find.byType(CustomPaint))
          .evaluate()
          .toSet();
      for (final Element e
          in find
              .descendant(of: shuttle, matching: find.byType(CustomPaint))
              .evaluate()) {
        if (inPicture.contains(e)) continue;
        final CustomPaint paint = e.widget as CustomPaint;
        expect(paint.painter, isNull, reason: '${paint.painter}');
        expect(paint.foregroundPainter, isNull);
      }
      expect(
        find.descendant(of: shuttle, matching: find.byType(DecoratedBox)),
        findsNothing,
      );
      await tester.pumpAndSettle();
    });

    testWidgets('the detail page turns in flat under the mug, never '
        'cross-fades, while the shelf folds flat', (tester) async {
      await openApp(tester, AppRoutes.shelf, owned: 3);
      // The shelf page's stand value (a page under a push reads its fold).
      final BookPageState shelfPage = BookPage.of(
        tester.element(find.byType(ShelfMug).first),
      );
      await tester.tap(find.byType(ShelfMug).first);
      await tester.pump();
      await tester.pump();
      RenderMotionPoseBox pageBox() => tester.renderObject<RenderMotionPoseBox>(
        find
            .ancestor(
              of: find.byType(MugDetailScreen),
              matching: find.byType(MotionPoseBox),
            )
            .first,
      );
      expect(pageBox().pose, isA<PageTurnPose>());
      final Animation<double> stand = BookPage.of(
        tester.element(find.byType(MugHero).last),
      ).stand;
      var turned = false;
      for (int i = 0; i < 30; i++) {
        await tester.pump(ms(10));
        final double o = opacityOf(pageBox());
        expect(o == 0 || o == 1, isTrue, reason: 'frame $i: opacity $o');
        final Matrix4 m = Matrix4.identity();
        if (pageBox().pose.writeTransform(
          m,
          pageBox().animation.value,
          pageBox().size,
        )) {
          turned = true;
        }
        if (shuttle.evaluate().isNotEmpty) {
          expect(stand.value, 0, reason: 'flat while the mug flies, $i');
        }
        if (i == 16) {
          expect(
            shelfPage.stand.value,
            0,
            reason: 'the shelf lies flat by mid-flight',
          );
        }
      }
      expect(turned, isTrue, reason: 'the page turns in on the spine');
      await tester.pumpAndSettle();
      expect(stand.value, 1);
      expect(opacityOf(pageBox()), 1);

      // Back: the page turns away, the shelf stands up again.
      Navigator.of(tester.element(find.byType(MugDetailScreen))).pop();
      await tester.pump();
      for (int i = 0; i < 24; i++) {
        await tester.pump(ms(10));
        if (find.byType(MugDetailScreen).evaluate().isEmpty) break;
        final double o = opacityOf(pageBox());
        expect(o == 0 || o == 1, isTrue, reason: 'back $i: opacity $o');
      }
      await tester.pumpAndSettle();
      expect(shelfPage.stand.value, 1);
    });
  });
}
