// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book_page.dart' show StandsUpWhileMoving;
import 'package:mukihylly/ui/motion/motion.dart';

import 'motion_test_utils.dart';

const Key pageKey = Key('page');

class Launcher extends StatelessWidget {
  const Launcher({super.key, required this.route});

  final Route<void> Function() route;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => Navigator.of(context).push(route()),
          child: const Text('go'),
        ),
      ),
    );
  }
}

/// Taps on the new page, counted.
int taps = 0;

Route<void> turnRoute() => PageTurnRoute<void>(
  builder: (BuildContext context) => Scaffold(
    key: pageKey,
    body: Center(
      child: TextButton(onPressed: () => taps++, child: const Text('page two')),
    ),
  ),
);

/// The pose box that slides the page in (the inner one of the two).
RenderMotionPoseBox pageBox(WidgetTester tester) {
  final Finder box = find.ancestor(
    of: find.byKey(pageKey),
    matching: find.byType(MotionPoseBox),
  );
  return tester.renderObject<RenderMotionPoseBox>(box.first);
}

/// The pose box that drifts the page under a slide (the outer one).
RenderMotionPoseBox driftBox(WidgetTester tester, Finder page) {
  final Finder box = find.ancestor(
    of: page,
    matching: find.byType(MotionPoseBox),
  );
  return tester.renderObject<RenderMotionPoseBox>(box.at(1));
}

/// How far the box moves its child right now, in logical pixels.
double dxOf(RenderMotionPoseBox box) {
  if (box.mode != MotionPoseMode.play) return 0;
  final Matrix4 m = Matrix4.identity();
  if (!box.pose.writeTransform(m, box.animation.value, box.size)) return 0;
  return m.getTranslation().x;
}

/// The edge painter of the sliding page, or null.
CustomPainter? edgePainter(WidgetTester tester) {
  final Finder paint = find.ancestor(
    of: find.byKey(pageKey),
    matching: find.byType(CustomPaint),
  );
  for (final CustomPaint p in tester.widgetList<CustomPaint>(paint)) {
    if (p.foregroundPainter is SlideEdgePainter) return p.foregroundPainter;
  }
  return null;
}

Future<void> push(WidgetTester tester) async {
  await tester.tap(find.text('go'));
  await tester.pump(); // the route is pushed
  await tester.pump(); // its page is built, the animation starts
}

void main() {
  setUp(() => taps = 0);

  test('PageTurnRoute runs for 240 ms both ways', () {
    final PageTurnRoute<void> route = PageTurnRoute<void>(
      builder: (BuildContext context) => const SizedBox(),
    );
    expect(route.transitionDuration, const Duration(milliseconds: 240));
    expect(route.reverseTransitionDuration, const Duration(milliseconds: 240));
    expect(route, isA<StandsUpWhileMoving>());
  });

  test('PageTurnTransitionsBuilder runs for 240 ms both ways', () {
    const PageTurnTransitionsBuilder builder = PageTurnTransitionsBuilder();
    expect(builder.transitionDuration, const Duration(milliseconds: 240));
    expect(
      builder.reverseTransitionDuration,
      const Duration(milliseconds: 240),
    );
  });

  test('SlidePose moves flat, by its share of the width', () {
    const SlidePose pose = SlidePose(1, 0);
    const Size size = Size(400, 800);
    final Matrix4 m = Matrix4.identity();
    expect(pose.writeTransform(m, 0, size), isTrue);
    expect(m.getTranslation().x, 400);
    expect(m.storage[11], 0, reason: 'no perspective');
    expect(pose.writeTransform(Matrix4.identity(), 1, size), isFalse);
    expect(pose.opacityAt(0), 1, reason: 'never an opacity layer');
    const SlidePose drift = SlidePose(0, -SlideMotion.drift);
    expect(drift.dx(1, 400), closeTo(-88, 1e-9));
  });

  testWidgets('the new page slides in from the right, frame by frame, and '
      'keeps its size', (WidgetTester tester) async {
    await tester.pumpWidget(motionApp(home: Launcher(route: turnRoute)));
    await push(tester);
    final RenderMotionPoseBox box = pageBox(tester);
    expect(box.pose, isA<SlidePose>());
    final Size full = tester.getSize(find.byType(MaterialApp));
    expect(box.animation.status, AnimationStatus.forward);
    expect(dxOf(box), closeTo(full.width, 0.01), reason: 'starts off right');

    var elapsed = 0;
    for (final int at in [60, 120, 180]) {
      await tester.pump(ms(at - elapsed));
      elapsed = at;
      final double t = at / SlideMotion.slide;
      expect(
        dxOf(box),
        closeTo(full.width * (1 - SlideMotion.curve.transform(t)), 0.5),
        reason: '$at ms',
      );
      expect(box.size, full, reason: 'layout does not animate');
    }
    await tester.pump(ms(60));
    await tester.pump(ms(1));
    expect(box.mode, MotionPoseMode.rest, reason: 'no layer at rest');
    expect(edgePainter(tester), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('taps reach the new page at its resting rect from 0 ms', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(motionApp(home: Launcher(route: turnRoute)));
    await push(tester);
    // The page still lies off to the right: the tap lands on its button's
    // resting rect anyway.
    expect(dxOf(pageBox(tester)), greaterThan(300));
    await tester.tapAt(tester.getCenter(find.text('page two')));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('a tap while it slides in jumps the slide to its end', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(motionApp(home: Launcher(route: turnRoute)));
    await push(tester);
    await tester.pump(ms(40));
    final RenderMotionPoseBox box = pageBox(tester);
    expect(box.animation.value, lessThan(1));
    await tester.tapAt(const Offset(20, 20));
    await tester.pump();
    expect(box.animation.value, 1);
    expect(box.mode, MotionPoseMode.rest);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a hard flat shadow band and a pencil line on the leading '
      'edge while it moves', (WidgetTester tester) async {
    await tester.pumpWidget(motionApp(home: Launcher(route: turnRoute)));
    await push(tester);
    await tester.pump(ms(100));
    final CustomPainter? painter = edgePainter(tester);
    expect(painter, isA<SlideEdgePainter>());
    final PaperInk colors = (painter! as SlideEdgePainter).colors;
    expect(colors.edge, AppColors.light.pencil);
    expect(
      colors.shadow.a,
      closeTo(BookTokens.shadowAlpha(dark: false), 0.01),
      reason: 'one fixed shadow alpha, no blur',
    );
    // It paints two flat rects, left of the edge and on it.
    final _Recorder canvas = _Recorder();
    painter.paint(canvas, const Size(400, 800));
    expect(canvas.rects, [
      const Rect.fromLTWH(
        -SlideMotion.shadowBand,
        0,
        SlideMotion.shadowBand,
        800,
      ),
      const Rect.fromLTWH(0, 0, SlideMotion.edgeLine, 800),
    ]);
    expect(canvas.saveLayers, 0);
    await tester.pumpAndSettle();
  });

  testWidgets('pop slides the page away the same way', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(motionApp(home: Launcher(route: turnRoute)));
    await push(tester);
    await tester.pump(ms(240));
    await tester.pump(ms(1));
    final RenderMotionPoseBox box = pageBox(tester);
    final double width = box.size.width;

    Navigator.of(tester.element(find.byKey(pageKey))).pop();
    await tester.pump();
    await tester.pump(ms(120));
    expect(box.animation.status, AnimationStatus.reverse);
    final double t = box.animation.value;
    expect(dxOf(box), closeTo(width * (1 - t), 0.5));
    expect(dxOf(box), greaterThan(width / 2), reason: 'leaves fast at once');
    expect(edgePainter(tester), isA<SlideEdgePainter>());
    await tester.pumpAndSettle();
    expect(find.byKey(pageKey), findsNothing);
  });

  group('the page under it', () {
    const Key underKey = Key('under');

    Route<void> under(Route<void> Function() next) => PageTurnRoute<void>(
      builder: (BuildContext context) => KeyedSubtree(
        key: underKey,
        child: Launcher(route: next),
      ),
    );

    testWidgets('drifts 22 % left under a slide, and back on pop', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(motionApp(home: const SizedBox()));
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(under(turnRoute));
      await tester.pumpAndSettle();
      await push(tester);
      final double width = tester.getSize(find.byType(MaterialApp)).width;
      final RenderMotionPoseBox drift = driftBox(
        tester,
        find.byKey(underKey, skipOffstage: false),
      );
      await tester.pump(ms(120));
      expect(drift.mode, MotionPoseMode.play);
      expect(
        dxOf(drift),
        closeTo(
          -SlideMotion.drift * width * SlideMotion.curve.transform(0.5),
          0.5,
        ),
      );
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byKey(pageKey))).pop();
      await tester.pump();
      await tester.pump(ms(120));
      expect(dxOf(drift), lessThan(0));
      await tester.pumpAndSettle();
      expect(dxOf(drift), 0);
      expect(drift.mode, MotionPoseMode.rest);
    });

    testWidgets('stays put under a route that does not slide', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(motionApp(home: const SizedBox()));
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            under(
              () => PageRouteBuilder<void>(
                pageBuilder: (_, _, _) => const SizedBox(key: pageKey),
              ),
            ),
          );
      await tester.pumpAndSettle();
      await push(tester);
      await tester.pump(ms(120));
      final RenderMotionPoseBox drift = driftBox(
        tester,
        find.byKey(underKey, skipOffstage: false),
      );
      expect(dxOf(drift), 0);
      await tester.pumpAndSettle();
    });
  });

  testWidgets('reduced motion fades the page in over 150 ms, nothing moves', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      motionApp(reduced: true, home: Launcher(route: turnRoute)),
    );
    await push(tester);
    final RenderMotionPoseBox box = pageBox(tester);
    expect(box.pose, isA<FadePose>());
    expect(box.pose.opacityAt(box.animation.value), 0);
    expect(edgePainter(tester), isNull, reason: 'no edge');

    await tester.pump(ms(75));
    expect(box.pose.opacityAt(box.animation.value), closeTo(0.5, 0.02));
    expect(
      box.pose.writeTransform(
        Matrix4.identity(),
        box.animation.value,
        box.size,
      ),
      isFalse,
      reason: 'a fade has no transform',
    );
    await tester.pump(ms(75));
    expect(box.pose.opacityAt(box.animation.value), 1);
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion fades the page out at once on pop', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      motionApp(reduced: true, home: Launcher(route: turnRoute)),
    );
    await push(tester);
    await tester.pump(ms(240));
    await tester.pump(ms(1));
    final RenderMotionPoseBox box = pageBox(tester);

    Navigator.of(tester.element(find.byKey(pageKey))).pop();
    await tester.pump();
    await tester.pump(ms(1));
    await tester.pump(ms(37));
    // A quarter into the fade: no waiting before it starts.
    expect(box.pose.opacityAt(box.animation.value), closeTo(0.75, 0.05));
    await tester.pump(ms(113));
    expect(box.pose.opacityAt(box.animation.value), closeTo(0, 0.02));
    await tester.pumpAndSettle();
  });

  testWidgets('PageTurnTransitionsBuilder slides MaterialPageRoute pages', (
    WidgetTester tester,
  ) async {
    final ThemeData theme = ThemeData(
      pageTransitionsTheme: PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          for (final TargetPlatform p in TargetPlatform.values)
            p: const PageTurnTransitionsBuilder(),
        },
      ),
    );
    await tester.pumpWidget(
      motionApp(
        theme: theme,
        home: Launcher(
          route: () => MaterialPageRoute<void>(
            builder: (BuildContext context) =>
                const Scaffold(key: pageKey, body: Text('page two')),
          ),
        ),
      ),
    );
    await push(tester);
    expect(pageBox(tester).pose, isA<SlidePose>());
    await tester.pump(ms(240));
    expect(pageBox(tester).animation.value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no exceptions in the dark theme, both ways', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      motionApp(
        theme: AppTheme.dark,
        home: Launcher(route: turnRoute),
      ),
    );
    await push(tester);
    await tester.pump(ms(100));
    final SlideEdgePainter painter = edgePainter(tester)! as SlideEdgePainter;
    expect(painter.colors.edge, AppColors.dark.pencil);
    expect(
      painter.colors.shadow.a,
      closeTo(BookTokens.shadowAlpha(dark: true), 0.01),
    );
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byKey(pageKey))).pop();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

/// A canvas that records the rects drawn and counts `saveLayer` calls.
class _Recorder implements Canvas {
  final List<Rect> rects = [];
  int saveLayers = 0;

  @override
  void drawRect(Rect rect, Paint paint) => rects.add(rect);

  @override
  void saveLayer(Rect? bounds, Paint paint) => saveLayers++;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
