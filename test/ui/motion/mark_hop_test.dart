// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/motion/motion.dart';

import 'motion_test_utils.dart';

Widget host(ValueNotifier<bool> owned, {bool reduced = false, Widget? tag}) =>
    motionApp(
      reduced: reduced,
      home: Scaffold(
        body: ValueListenableBuilder<bool>(
          valueListenable: owned,
          builder: (BuildContext context, bool value, Widget? child) => Center(
            child: MarkHop(
              active: value,
              tag: tag,
              child: const SizedBox(width: 80, height: 80, child: Text('mug')),
            ),
          ),
        ),
      ),
    );

double scaleOf(RenderMotionPoseBox box) {
  final Matrix4 m = Matrix4.identity();
  return box.pose.writeTransform(m, box.animation.value, box.size)
      ? m.storage[0]
      : 1;
}

void main() {
  testWidgets('hops 1 to 1.12 to 1 in 200 ms when marked', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> owned = ValueNotifier<bool>(false);
    await tester.pumpWidget(host(owned));
    final RenderMotionPoseBox box = poseBoxes(tester).single;
    expect(box.mode, MotionPoseMode.rest);

    owned.value = true;
    await tester.pump();
    await tester.pump();
    expect(box.mode, MotionPoseMode.play);
    expect(box.pose, isA<HopPose>());

    await tester.pump(ms(100));
    expect(scaleOf(box), closeTo(1.12, 0.005));
    await tester.pump(ms(99));
    expect(box.mode, MotionPoseMode.play);
    await tester.pump(ms(1));
    expect(box.animation.value, 1);
    await tester.pump(ms(1));
    expect(box.mode, MotionPoseMode.rest, reason: 'back to a plain child');
  });

  testWidgets('does not hop on the first build, or when unmarked', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> owned = ValueNotifier<bool>(true);
    await tester.pumpWidget(host(owned));
    final RenderMotionPoseBox box = poseBoxes(tester).single;
    expect(box.mode, MotionPoseMode.rest);
    owned.value = false;
    await tester.pump();
    await tester.pump(ms(50));
    expect(box.mode, MotionPoseMode.rest);
  });

  testWidgets('reduced motion: the sticker stays, nothing blinks', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> owned = ValueNotifier<bool>(false);
    await tester.pumpWidget(host(owned, reduced: true));
    expect(find.text('mug'), findsOneWidget);
    expect(poseBoxes(tester), isEmpty);

    owned.value = true;
    await tester.pump();
    // The sticker is painted at once, fully opaque, with no layer over it.
    expect(find.text('mug'), findsOneWidget);
    expect(poseBoxes(tester), isEmpty);
    await tester.pump(ms(75));
    expect(find.text('mug'), findsOneWidget);
  });

  testWidgets('reduced motion: only the tag fades in over 150 ms', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> owned = ValueNotifier<bool>(false);
    await tester.pumpWidget(host(owned, reduced: true, tag: const Text('tag')));
    expect(find.text('mug'), findsOneWidget);
    expect(find.text('tag'), findsNothing);

    owned.value = true;
    await tester.pump();
    await tester.pump();
    final RenderMotionPoseBox box = poseBoxes(tester).single;
    expect(box.pose, isA<FadePose>());
    expect(find.text('mug'), findsOneWidget);
    expect(opacityOf(box), 0);
    await tester.pump(ms(75));
    expect(scaleOf(box), 1);
    expect(opacityOf(box), closeTo(0.5, 0.02));
    await tester.pump(ms(75));
    expect(opacityOf(box), 1);
    await tester.pump(ms(1));
    expect(box.mode, MotionPoseMode.rest);
    expect(find.text('mug'), findsOneWidget);
    expect(find.text('tag'), findsOneWidget);

    owned.value = false;
    await tester.pump();
    expect(find.text('tag'), findsNothing);
    expect(find.text('mug'), findsOneWidget);
  });

  testWidgets('the tag hops with the sticker and shows while active', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> owned = ValueNotifier<bool>(false);
    await tester.pumpWidget(host(owned, tag: const Text('tag')));
    expect(find.text('tag'), findsNothing);
    owned.value = true;
    await tester.pump();
    await tester.pump();
    final RenderMotionPoseBox box = poseBoxes(tester).single;
    expect(box.pose, isA<HopPose>());
    expect(find.text('tag'), findsOneWidget);
    await tester.pump(ms(100));
    expect(scaleOf(box), closeTo(1.12, 0.005));
    await tester.pump(ms(101));
    expect(box.mode, MotionPoseMode.rest);
    expect(find.text('tag'), findsOneWidget);
  });
}
