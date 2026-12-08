// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/motion/motion.dart';

import 'motion_test_utils.dart';

Widget host(ValueNotifier<bool> owned, {bool reduced = false}) => motionApp(
  reduced: reduced,
  home: Scaffold(
    body: ValueListenableBuilder<bool>(
      valueListenable: owned,
      builder: (BuildContext context, bool value, Widget? child) => Center(
        child: MarkHop(
          active: value,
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

  testWidgets('reduced motion: a 150 ms fade, no scale', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> owned = ValueNotifier<bool>(false);
    await tester.pumpWidget(host(owned, reduced: true));
    final RenderMotionPoseBox box = poseBoxes(tester).single;
    owned.value = true;
    await tester.pump();
    await tester.pump();
    expect(box.pose, isA<FadePose>());
    await tester.pump(ms(75));
    expect(scaleOf(box), 1);
    expect(opacityOf(box), closeTo(0.5, 0.02));
    await tester.pump(ms(75));
    expect(opacityOf(box), 1);
    await tester.pump(ms(1));
    expect(box.mode, MotionPoseMode.rest);
  });
}
