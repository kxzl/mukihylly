// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/motion/motion.dart';

import '../motion/motion_test_utils.dart';

/// The Mug spread: a book page with one standing piece.
Widget _spread() => const BookPage(
  pageKey: 'mug',
  crease: BookCrease.spread,
  slivers: [
    SliverToBoxAdapter(
      child: StandUp(
        depth: BookDepth.floor,
        child: SizedBox(key: ValueKey('piece'), width: 100, height: 60),
      ),
    ),
  ],
);

/// How far the spread's piece stands now: 1 upright, below 1 tipped back.
bool _flat(WidgetTester tester) {
  final box = tester
      .renderObjectList<RenderMotionPoseBox>(
        find.ancestor(
          // The first frame of a push with a Hero is built offstage.
          of: find.byKey(const ValueKey('piece'), skipOffstage: false),
          matching: find.byType(MotionPoseBox, skipOffstage: false),
        ),
      )
      .first;
  return box.mode == MotionPoseMode.play &&
      box.pose.writeTransform(
        Matrix4.identity(),
        box.animation.value,
        box.size,
      );
}

void main() {
  testWidgets('the Mug spread lies flat during the flight and stands after '
      'it lands', (tester) async {
    await tester.pumpWidget(motionApp(home: const Text('shelf')));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MugFlightRoute<void>(builder: (_) => _spread()));
    await tester.pump();
    expect(_flat(tester), isTrue, reason: 'first frame of the flight');
    await tester.pump(const Duration(milliseconds: 150));
    expect(_flat(tester), isTrue, reason: 'mid flight');
    await tester.pump(const Duration(milliseconds: 140));
    // Landed (280 ms): the spread stands up now.
    await tester.pumpAndSettle();
    expect(_flat(tester), isFalse);
  });

  testWidgets('the first page of a cold start stands at once', (tester) async {
    await tester.pumpWidget(motionApp(home: _spread()));
    final box = tester
        .renderObjectList<RenderMotionPoseBox>(
          find.ancestor(
            of: find.byKey(const ValueKey('piece')),
            matching: find.byType(MotionPoseBox),
          ),
        )
        .first;
    expect(box.mode, MotionPoseMode.rest);
  });
}
