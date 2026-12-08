// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/motion/motion.dart';

/// A MaterialApp whose MediaQuery says whether animations are disabled.
Widget motionApp({
  required Widget home,
  bool reduced = false,
  ThemeData? theme,
}) {
  return MaterialApp(
    theme: theme ?? AppTheme.light,
    builder: (BuildContext context, Widget? child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: child!,
    ),
    home: home,
  );
}

/// All pose boxes in the tree, in tree order.
List<RenderMotionPoseBox> poseBoxes(WidgetTester tester) => tester
    .renderObjectList<RenderMotionPoseBox>(find.byType(MotionPoseBox))
    .toList();

/// The opacity a box paints with right now.
double opacityOf(RenderMotionPoseBox box) => switch (box.mode) {
  MotionPoseMode.rest => 1,
  MotionPoseMode.hidden => 0,
  MotionPoseMode.play => box.pose.opacityAt(box.animation.value),
};

/// Pumps the first frame after a state change, then [d].
Future<void> pumpFor(WidgetTester tester, Duration d) async {
  await tester.pump();
  await tester.pump(d);
}

const Duration ms1 = Duration(milliseconds: 1);

Duration ms(int n) => Duration(milliseconds: n);
