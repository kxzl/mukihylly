// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_motion.dart';
import 'package:mukihylly/ui/motion/motion.dart';

import 'motion_test_utils.dart';

const double itemHeight = 100;

/// A list of tall items in a scope: 6 fit the 600 px test screen.
class ListPage extends StatelessWidget {
  const ListPage({super.key, this.count = 40, this.onTap});

  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PopUpScope(
        child: ListView.builder(
          itemCount: count,
          itemExtent: itemHeight,
          itemBuilder: (BuildContext context, int i) => PopUp(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: i == 0 ? onTap : null,
              child: Center(child: Text('item $i')),
            ),
          ),
        ),
      ),
    );
  }
}

class Launcher extends StatelessWidget {
  const Launcher({super.key, required this.page});

  final Widget page;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: TextButton(
        onPressed: () =>
            Navigator.of(context)
                .push(PageTurnRoute<void>(builder: (_) => page)),
        child: const Text('go'),
      ),
    );
  }
}

Future<void> pushPage(WidgetTester tester) async {
  await tester.tap(find.text('go'));
  await tester.pump();
  await tester.pump();
}

/// The pop-up boxes: every box but the first, which is the page's own.
List<RenderMotionPoseBox> popBoxes(WidgetTester tester) =>
    poseBoxes(tester).skip(1).toList();

Iterable<RenderMotionPoseBox> playing(WidgetTester tester) =>
    popBoxes(tester)
        .where((RenderMotionPoseBox b) => b.mode == MotionPoseMode.play);

void main() {
  const AppMotion motion = AppMotion.standard;

  testWidgets('only the items on screen pop up, none off screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(motionApp(home: const Launcher(page: ListPage())));
    await pushPage(tester);
    await tester.pump(motion.pageTurn);
    await tester.pump(ms(1));

    expect(playing(tester), hasLength(6), reason: '600 px / 100 px');
  });

  testWidgets('items built but below the screen stay still', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      motionApp(
        home: Scaffold(
          body: PopUpScope(
            child: SingleChildScrollView(
              child: Column(
                children: <Widget>[
                  for (int i = 0; i < 10; i++)
                    PopUp(
                      child: SizedBox(height: itemHeight, child: Text('$i')),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      poseBoxes(tester).where((b) => b.mode == MotionPoseMode.play),
      hasLength(6),
    );
    expect(
      poseBoxes(tester).where((b) => b.mode == MotionPoseMode.rest),
      hasLength(4),
    );
  });

  testWidgets('items wait for the turn, then settle within 300 ms', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(motionApp(home: const Launcher(page: ListPage())));
    await pushPage(tester);
    // During the page turn nothing has risen yet.
    await tester.pump(ms(140));
    expect(playing(tester).map(opacityOf), everyElement(0));

    await tester.pump(ms(140)); // the turn ends
    await tester.pump(ms(1)); // the route completes, pop-up starts
    await tester.pump(ms(1));
    final List<RenderMotionPoseBox> items = playing(tester).toList();
    expect(items, hasLength(6));
    expect(items.map(opacityOf), everyElement(lessThan(1)));

    // Staggered: while the first item rises, the last one has not started.
    await tester.pump(ms(60));
    final List<double> ops = playing(tester).map(opacityOf).toList();
    expect(ops.first, greaterThan(0));
    expect(ops.last, lessThan(ops.first));

    // 300 ms after the turn, plus the frame the route needs to report it.
    await tester.pump(ms(300));
    expect(items.last.animation.value, 1);

    // The run is over: every item goes back to a plain child, with no layer
    // and no repaint boundary of its own.
    await tester.pump(ms(1));
    expect(items.map(opacityOf), everyElement(1));
    expect(items.last.animation.status, AnimationStatus.completed);
    expect(playing(tester), isEmpty);
    for (final RenderMotionPoseBox box in popBoxes(tester)) {
      expect(box.mode, MotionPoseMode.rest);
      expect(box.isRepaintBoundary, isFalse);
      expect(box.alwaysNeedsCompositing, isFalse);
    }
  });

  testWidgets('a playing item repaints alone, not the page', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(motionApp(home: const Launcher(page: ListPage())));
    await pushPage(tester);
    expect(popBoxes(tester).first.mode, MotionPoseMode.play);
    for (final RenderMotionPoseBox box in popBoxes(tester)) {
      expect(box.isRepaintBoundary, isTrue);
    }
  });

  testWidgets('the whole run is 300 ms for six items', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(motionApp(home: const Launcher(page: ListPage())));
    await pushPage(tester);
    await tester.pump(motion.pageTurn + ms(1));
    await tester.pump(ms(1));
    final RenderMotionPoseBox box = playing(tester).first;
    final AnimationController controller = box.animation as AnimationController;
    expect(controller.duration, motion.popUpTotal(6));
    expect(controller.duration, lessThanOrEqualTo(motion.popSettle));
  });

  testWidgets('items built by scrolling never animate', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(motionApp(home: const Launcher(page: ListPage())));
    await pushPage(tester);
    await tester.pump(motion.pageTurn + ms(1));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pump();
    expect(find.text('item 25'), findsOneWidget);
    expect(
      find
          .ancestor(
            of: find.text('item 25'),
            matching: find.byType(MotionPoseBox),
          )
          .evaluate(),
      hasLength(1),
      reason: 'only the page transition, no pop-up box',
    );
  });

  testWidgets('a hidden item still takes touches', (WidgetTester tester) async {
    int taps = 0;
    await tester.pumpWidget(
      motionApp(
        home: Scaffold(
          body: PopUpScope(
            waitFor: const AlwaysStoppedAnimation<double>(0),
            child: PopUp(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(poseBoxes(tester).single.mode, MotionPoseMode.play);
    expect(opacityOf(poseBoxes(tester).single), 0);
    await tester.tapAt(const Offset(100, 100));
    expect(taps, 1);
  });

  testWidgets('PopUp without a scope is just its child', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      motionApp(
        home: const Scaffold(body: PopUp(child: Text('alone'))),
      ),
    );
    expect(find.text('alone'), findsOneWidget);
    expect(find.byType(MotionPoseBox), findsNothing);
  });

  testWidgets('animation does not rebuild the children or change layout', (
    WidgetTester tester,
  ) async {
    int builds = 0;
    await tester.pumpWidget(
      motionApp(
        home: Scaffold(
          body: PopUpScope(
            child: PopUp(
              child: Builder(
                builder: (BuildContext context) {
                  builds++;
                  return const SizedBox(width: 120, height: 80);
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final int afterPlan = builds;
    final Size size = tester.getSize(find.byType(SizedBox).last);
    for (int i = 0; i < 20; i++) {
      await tester.pump(ms(16));
      expect(tester.getSize(find.byType(SizedBox).last), size);
    }
    expect(builds, afterPlan);
  });

  group('snapshots', () {
    /// The controllers of the snapshot widgets of the pop-up items.
    List<SnapshotController> controllers(WidgetTester tester) => [
      for (final SnapshotWidget w in tester.widgetList<SnapshotWidget>(
        find.byType(SnapshotWidget),
      ))
        w.controller,
    ];

    testWidgets('a playing item is drawn from a snapshot, a resting one live', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        motionApp(home: const Launcher(page: ListPage())),
      );
      await pushPage(tester);
      await tester.pump(motion.pageTurn + ms(1));
      await tester.pump(ms(1));

      // Impeller keeps no raster cache, so a scaling row would draw its
      // glyphs again on every frame. Six items play, each from one snapshot.
      expect(playing(tester), hasLength(6));
      final List<SnapshotController> playingNow = controllers(tester)
          .where((SnapshotController c) => c.allowSnapshotting)
          .toList();
      expect(playingNow, hasLength(6));

      await tester.pump(motion.popSettle + ms(50));
      await tester.pump(ms(1));
      expect(playing(tester), isEmpty);
      expect(
        controllers(tester)
            .where((SnapshotController c) => c.allowSnapshotting),
        isEmpty,
        reason: 'at rest the text is live and sharp',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('only the items that play take a snapshot', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        motionApp(home: const Launcher(page: ListPage())),
      );
      await pushPage(tester);
      await tester.pump(motion.pageTurn + ms(1));
      await tester.pump(ms(1));
      final int snapshotItems = controllers(tester).length;
      final int allowed = controllers(tester)
          .where((SnapshotController c) => c.allowSnapshotting)
          .length;
      expect(allowed, 6);
      expect(snapshotItems, lessThan(40), reason: 'the list is lazy');
    });

    testWidgets('reduced motion fades from a snapshot too', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        motionApp(reduced: true, home: const Launcher(page: ListPage())),
      );
      await pushPage(tester);
      expect(
        controllers(tester)
            .where((SnapshotController c) => c.allowSnapshotting),
        hasLength(6),
      );
      await tester.pump(ms(200));
      expect(
        controllers(tester)
            .where((SnapshotController c) => c.allowSnapshotting),
        isEmpty,
      );
    });
  });

  group('reduced motion', () {
    testWidgets('items fade in together over 150 ms, no stagger', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        motionApp(reduced: true, home: const Launcher(page: ListPage())),
      );
      await pushPage(tester);
      final List<RenderMotionPoseBox> items = playing(tester).toList();
      expect(items, hasLength(6));
      expect(items.first.pose, isA<FadePose>());

      await tester.pump(ms(75));
      final List<double> ops = items.map(opacityOf).toList();
      expect(ops.first, closeTo(0.5, 0.15));
      expect(ops.every((double o) => o == ops.first), isTrue);

      await tester.pump(ms(76));
      expect(items.map(opacityOf), everyElement(1));
      final AnimationController c =
          items.first.animation as AnimationController;
      expect(c.duration, ms(150));
    });
  });
}
