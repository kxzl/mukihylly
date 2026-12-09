// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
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

Route<void> turnRoute() => PageTurnRoute<void>(
  builder: (BuildContext context) =>
      const Scaffold(key: pageKey, body: Text('page two')),
);

RenderMotionPoseBox pageBox(WidgetTester tester) {
  final Finder box = find.ancestor(
    of: find.byKey(pageKey),
    matching: find.byType(MotionPoseBox),
  );
  return tester.renderObject<RenderMotionPoseBox>(box.first);
}

Future<void> push(WidgetTester tester) async {
  await tester.tap(find.text('go'));
  await tester.pump(); // the route is pushed
  await tester.pump(); // its page is built, the animation starts
}

void main() {
  test('PageTurnRoute runs for 280 ms both ways', () {
    final PageTurnRoute<void> route = PageTurnRoute<void>(
      builder: (BuildContext context) => const SizedBox(),
    );
    expect(route.transitionDuration, const Duration(milliseconds: 280));
    expect(route.reverseTransitionDuration, const Duration(milliseconds: 280));
  });

  test('PageTurnTransitionsBuilder runs for 280 ms both ways', () {
    const PageTurnTransitionsBuilder builder = PageTurnTransitionsBuilder();
    expect(builder.transitionDuration, const Duration(milliseconds: 280));
    expect(
      builder.reverseTransitionDuration,
      const Duration(milliseconds: 280),
    );
  });

  testWidgets('the new page turns in around the spine and keeps its size', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(motionApp(home: Launcher(route: turnRoute)));
    await push(tester);
    final RenderMotionPoseBox box = pageBox(tester);
    expect(box.pose, isA<PageTurnPose>());
    final Size full = tester.getSize(find.byType(MaterialApp));

    expect(box.animation.status, AnimationStatus.forward);
    expect(box.pose.opacityAt(box.animation.value), 0, reason: 'edge-on');

    await tester.pump(ms(140));
    expect(box.animation.value, closeTo(0.5, 0.01));
    expect(box.pose.opacityAt(box.animation.value), 1);
    final Matrix4 mid = Matrix4.identity();
    expect(box.pose.writeTransform(mid, box.animation.value, box.size), isTrue);
    expect(mid.storage[11], isNot(0), reason: 'perspective');
    expect(box.size, full, reason: 'layout does not animate');

    await tester.pump(ms(139));
    expect(box.animation.status, AnimationStatus.forward);
    await tester.pump(ms(1));
    expect(box.animation.value, 1);
    await tester.pump(ms(1));
    expect(box.animation.status, AnimationStatus.completed);
    expect(
      box.pose.writeTransform(Matrix4.identity(), 1, box.size),
      isFalse,
      reason: 'flat at the end',
    );
  });

  group('snapshot', () {
    /// The snapshot controller of the page being turned.
    SnapshotController pageSnapshot(WidgetTester tester) {
      final Finder widget = find.ancestor(
        of: find.byKey(pageKey),
        matching: find.byType(SnapshotWidget),
      );
      return tester.widget<SnapshotWidget>(widget.first).controller;
    }

    testWidgets('the page is drawn from one snapshot while it turns', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(motionApp(home: Launcher(route: turnRoute)));
      await push(tester);
      // Impeller keeps no raster cache: without this the glyphs of the whole
      // page would be drawn again at a new size on every frame of the turn.
      expect(pageSnapshot(tester).allowSnapshotting, isTrue);
      await tester.pump(ms(140));
      expect(pageSnapshot(tester).allowSnapshotting, isTrue);

      await tester.pump(ms(140));
      await tester.pump(ms(1));
      expect(
        pageSnapshot(tester).allowSnapshotting,
        isFalse,
        reason: 'flat again: live and sharp',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('pop turns from a snapshot too', (WidgetTester tester) async {
      await tester.pumpWidget(motionApp(home: Launcher(route: turnRoute)));
      await push(tester);
      await tester.pump(ms(300));
      final SnapshotController controller = pageSnapshot(tester);
      expect(controller.allowSnapshotting, isFalse);

      Navigator.of(tester.element(find.byKey(pageKey))).pop();
      await tester.pump();
      await tester.pump(ms(100));
      expect(controller.allowSnapshotting, isTrue);
      await tester.pumpAndSettle();
    });

    testWidgets('the fade of reduced motion needs no snapshot', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        motionApp(reduced: true, home: Launcher(route: turnRoute)),
      );
      await push(tester);
      expect(find.byType(SnapshotWidget), findsNothing);
    });
  });

  testWidgets('pop turns the page away the same way', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(motionApp(home: Launcher(route: turnRoute)));
    await push(tester);
    await tester.pump(ms(280));
    final RenderMotionPoseBox box = pageBox(tester);

    Navigator.of(tester.element(find.byKey(pageKey))).pop();
    await tester.pump();
    await tester.pump(ms(140));
    expect(box.animation.status, AnimationStatus.reverse);
    expect(box.animation.value, closeTo(0.5, 0.01));
    await tester.pump(ms(140));
    expect(box.animation.value, 0);
    await tester.pumpAndSettle();
    expect(find.byKey(pageKey), findsNothing);
  });

  testWidgets('reduced motion fades the page in over 150 ms', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      motionApp(reduced: true, home: Launcher(route: turnRoute)),
    );
    await push(tester);
    final RenderMotionPoseBox box = pageBox(tester);
    expect(box.pose, isA<FadePose>());
    expect(box.pose.opacityAt(box.animation.value), 0);

    await tester.pump(ms(75));
    expect(box.pose.opacityAt(box.animation.value), closeTo(0.5, 0.02));
    await tester.pump(ms(75));
    expect(box.pose.opacityAt(box.animation.value), 1);
    expect(
      box.pose.writeTransform(
        Matrix4.identity(),
        box.animation.value,
        box.size,
      ),
      isFalse,
      reason: 'a fade has no transform',
    );
  });

  testWidgets('PageTurnTransitionsBuilder turns MaterialPageRoute pages', (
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
    expect(pageBox(tester).pose, isA<PageTurnPose>());
    await tester.pump(ms(280));
    expect(pageBox(tester).animation.value, 1);
  });

  testWidgets('reduced motion fades the page out at once on pop', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      motionApp(reduced: true, home: Launcher(route: turnRoute)),
    );
    await push(tester);
    await tester.pump(ms(280));
    await tester.pump(ms(1));
    final RenderMotionPoseBox box = pageBox(tester);
    expect(box.pose.opacityAt(box.animation.value), 1);

    Navigator.of(tester.element(find.byKey(pageKey))).pop();
    await tester.pump();
    await tester.pump(ms(1));
    await tester.pump(ms(37));
    // A quarter into the fade: no waiting before it starts.
    expect(box.pose.opacityAt(box.animation.value), closeTo(0.75, 0.05));
    await tester.pump(ms(37));
    expect(box.pose.opacityAt(box.animation.value), closeTo(0.5, 0.05));
    await tester.pump(ms(76));
    expect(box.pose.opacityAt(box.animation.value), closeTo(0, 0.02));
    await tester.pumpAndSettle();
    expect(find.byKey(pageKey), findsNothing);
  });

  group('edge line', () {
    Finder edge(WidgetTester tester) => find.descendant(
      of: find.ancestor(
        of: find.byKey(pageKey),
        matching: find.byType(MotionPoseBox),
      ),
      matching: find.byWidgetPredicate(
        (Widget w) => w is ColoredBox && w.color == AppColors.light.pencil,
      ),
    );

    testWidgets('a thin solid line on the free edge while the page turns', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(motionApp(home: Launcher(route: turnRoute)));
      await push(tester);
      await tester.pump(ms(100));
      expect(edge(tester), findsOneWidget);
      // Sizes are the page's own, before the turn is applied.
      final Size line = tester.getSize(edge(tester));
      final Size page = tester.getSize(find.byKey(pageKey));
      expect(line.width, AppSizes.pageEdgeLine);
      expect(line.width, lessThanOrEqualTo(3));
      expect(line.height, page.height);
      // The line is on the right edge of the page, the edge away from the spine.
      final Positioned spot = tester.widget<Positioned>(
        find.ancestor(of: edge(tester), matching: find.byType(Positioned)),
      );
      expect(spot.right, 0);
      expect(spot.left, isNull);
      // A solid fill: no shadow or blur decoration on the line.
      final Widget colored = tester.widget(edge(tester));
      expect(colored, isA<ColoredBox>());
    });

    testWidgets('gone once the page lies flat, back on pop', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(motionApp(home: Launcher(route: turnRoute)));
      await push(tester);
      await tester.pump(ms(280));
      await tester.pump(ms(1));
      expect(edge(tester), findsNothing);

      Navigator.of(tester.element(find.byKey(pageKey))).pop();
      await tester.pump();
      await tester.pump(ms(100));
      expect(edge(tester), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('reduced motion has no line', (WidgetTester tester) async {
      await tester.pumpWidget(
        motionApp(reduced: true, home: Launcher(route: turnRoute)),
      );
      await push(tester);
      await tester.pump(ms(60));
      expect(edge(tester), findsNothing);
    });
  });
}
