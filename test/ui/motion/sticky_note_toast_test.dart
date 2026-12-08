// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/motion/motion.dart';

import 'motion_test_utils.dart';

const String text = 'On the shelf!';

BuildContext hostContext(WidgetTester tester) =>
    tester.element(find.byType(Scaffold));

RenderMotionPoseBox noteBox(WidgetTester tester) => poseBoxes(tester).single;

Future<void> pumpHost(WidgetTester tester, {bool reduced = false}) =>
    tester.pumpWidget(
      motionApp(
        reduced: reduced,
        home: const Scaffold(body: SizedBox()),
      ),
    );

void main() {
  testWidgets('flips down in 220 ms, stays, peels off in 180 ms', (
    WidgetTester tester,
  ) async {
    await pumpHost(tester);
    final StickyNoteToastHandle handle = StickyNoteToast.show(
      hostContext(tester),
      message: text,
      tint: StickyTint.spruce,
      tiltDegrees: -1.5,
    );
    await tester.pump();
    await tester.pump();
    final RenderMotionPoseBox box = noteBox(tester);
    expect(find.text(text), findsOneWidget);
    expect(box.pose, isA<StickyNotePose>());
    expect(box.animation.value, 0);
    expect(opacityOf(box), 0);

    await tester.pump(ms(110));
    expect(box.animation.value, inExclusiveRange(0.2, 0.8));
    await tester.pump(ms(110));
    expect(box.animation.value, 1);
    expect(opacityOf(box), 1);

    await tester.pump(ms(1)); // the flip reports done, the hold starts

    // It stays for 1.8 s, still at rest.
    await tester.pump(ms(1799));
    expect(box.animation.value, 1);
    expect(handle.isGone, isFalse);

    // Then it peels off in 180 ms.
    await tester.pump(ms(1));
    await tester.pump(ms(90));
    expect(box.animation.value, inExclusiveRange(1.2, 1.8));
    expect(handle.isGone, isFalse);
    await tester.pump(ms(90));
    await tester.pump(ms(1));
    expect(handle.isGone, isTrue);
    await tester.pump();
    expect(find.text(text), findsNothing);
  });

  testWidgets('the note is flat paper in the theme tint and takes no touches', (
    WidgetTester tester,
  ) async {
    await pumpHost(tester);
    StickyNoteToast.show(
      hostContext(tester),
      message: text,
      tint: StickyTint.heart,
    );
    await tester.pump();
    await tester.pump(ms(220));
    final DecoratedBox paper = tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byType(StickyNoteToast),
            matching: find.byType(DecoratedBox),
          ),
        )
        .first;
    final BoxDecoration decoration = paper.decoration as BoxDecoration;
    expect(decoration.color, hostContext(tester).appColors.tintHeart);
    expect(decoration.boxShadow, isNull);
    expect(decoration.gradient, isNull);
    expect(
      find.ancestor(
        of: find.byType(StickyNoteToast),
        matching: find.byType(IgnorePointer),
      ),
      findsWidgets,
    );
    await tester.pumpAndSettle(ms(2000));
  });

  testWidgets('a new note replaces the one that is showing', (
    WidgetTester tester,
  ) async {
    await pumpHost(tester);
    final StickyNoteToastHandle first = StickyNoteToast.show(
      hostContext(tester),
      message: 'one',
    );
    await tester.pump();
    final StickyNoteToastHandle second = StickyNoteToast.show(
      hostContext(tester),
      message: 'two',
    );
    await tester.pump();
    expect(first.isGone, isTrue);
    expect(find.text('one'), findsNothing);
    expect(find.text('two'), findsOneWidget);
    second.dismiss();
    await tester.pumpAndSettle(ms(200));
    expect(second.isGone, isTrue);
  });

  testWidgets('dismiss peels the note off early', (WidgetTester tester) async {
    await pumpHost(tester);
    final StickyNoteToastHandle handle = StickyNoteToast.show(
      hostContext(tester),
      message: text,
    );
    await tester.pump();
    await tester.pump(ms(300));
    handle.dismiss();
    await tester.pump();
    await tester.pump(ms(181));
    await tester.pump(ms(1));
    expect(handle.isGone, isTrue);
  });

  testWidgets('reduced motion: 150 ms fade in, 150 ms fade out', (
    WidgetTester tester,
  ) async {
    await pumpHost(tester, reduced: true);
    final StickyNoteToastHandle handle = StickyNoteToast.show(
      hostContext(tester),
      message: text,
    );
    await tester.pump();
    await tester.pump();
    final RenderMotionPoseBox box = noteBox(tester);
    expect(box.pose, isA<FadeInOutPose>());
    expect(box.pose.writeTransform(Matrix4.identity(), 0.5, box.size), isFalse);

    await tester.pump(ms(75));
    expect(opacityOf(box), closeTo(0.5, 0.02));
    await tester.pump(ms(75));
    expect(opacityOf(box), 1);

    await tester.pump(ms(1));
    await tester.pump(ms(1800));
    await tester.pump(ms(75));
    expect(opacityOf(box), closeTo(0.5, 0.05));
    await tester.pump(ms(75));
    await tester.pump(ms(1));
    expect(handle.isGone, isTrue);
  });

  testWidgets('the widget alone builds and calls onDismissed', (
    WidgetTester tester,
  ) async {
    int dismissed = 0;
    await tester.pumpWidget(
      motionApp(
        home: Scaffold(
          body: StickyNoteToast(
            message: text,
            hold: ms(100),
            onDismissed: () => dismissed++,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(ms(220));
    await tester.pump(ms(1));
    await tester.pump(ms(100));
    await tester.pump(ms(180));
    await tester.pump(ms(1));
    expect(dismissed, 1);
  });

  testWidgets('two notes in one frame leave no old note behind', (
    WidgetTester tester,
  ) async {
    await pumpHost(tester);
    final BuildContext context = hostContext(tester);
    // No frame between the calls: the first entry has never been built.
    final StickyNoteToastHandle first = StickyNoteToast.show(
      context,
      message: 'one',
    );
    final StickyNoteToastHandle second = StickyNoteToast.show(
      context,
      message: 'two',
    );
    await tester.pump();
    await tester.pump(ms(220));
    expect(first.isGone, isTrue);
    expect(find.text('one'), findsNothing);
    expect(find.byType(StickyNoteToast), findsOneWidget);
    expect(find.text('two'), findsOneWidget);
    expect(tester.takeException(), isNull);
    second.dismiss();
    await tester.pump(ms(1));
    await tester.pump(ms(181));
    await tester.pump(ms(1));
    expect(second.isGone, isTrue);
    expect(find.byType(StickyNoteToast), findsNothing);
  });

  testWidgets('the note is a live region that a screen reader announces', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await pumpHost(tester);
    final StickyNoteToastHandle note = StickyNoteToast.show(
      hostContext(tester),
      message: text,
    );
    await tester.pump();
    await tester.pump(ms(220));
    expect(
      tester.getSemantics(find.byType(StickyNoteToast)),
      matchesSemantics(label: text, isLiveRegion: true),
    );
    expect(find.bySemanticsLabel(text), findsOneWidget);
    note.dismiss();
    await tester.pump(ms(1));
    await tester.pump(ms(181));
    await tester.pump(ms(1));
    handle.dispose();
  });

  testWidgets('a playing note repaints alone', (WidgetTester tester) async {
    await pumpHost(tester);
    final StickyNoteToastHandle note = StickyNoteToast.show(
      hostContext(tester),
      message: text,
    );
    await tester.pump();
    expect(noteBox(tester).isRepaintBoundary, isTrue);
    note.dismiss();
    await tester.pump(ms(1));
    await tester.pump(ms(400));
  });

  testWidgets("a note sits in the lower half, clear of the app bar", (
    WidgetTester tester,
  ) async {
    await pumpHost(tester);
    final StickyNoteToastHandle note = StickyNoteToast.show(
      hostContext(tester),
      message: text,
    );
    await tester.pump();
    await tester.pump(ms(220));
    final Rect rect = tester.getRect(find.byType(StickyNoteToast));
    final Size screen = tester.getSize(find.byType(Scaffold));
    expect(rect.top, greaterThan(screen.height / 2));
    expect(rect.bottom, lessThan(screen.height));
    note.dismiss();
    await tester.pump(ms(1));
    await tester.pump(ms(400));
  });

  testWidgets('an error note stays 4 s, an info note 1.8 s', (
    WidgetTester tester,
  ) async {
    await pumpHost(tester);
    final StickyNoteToastHandle error = StickyNoteToast.show(
      hostContext(tester),
      message: text,
      isError: true,
    );
    await tester.pump();
    await tester.pump();
    final RenderMotionPoseBox box = noteBox(tester);
    await tester.pump(ms(220));
    await tester.pump(ms(1));
    // Still at rest long after an info note would have left.
    await tester.pump(ms(3999));
    expect(box.animation.value, 1);
    expect(error.isGone, isFalse);
    // The peel-off starts at 4 s and takes 180 ms.
    await tester.pump(ms(1));
    await tester.pump(ms(90));
    expect(box.animation.value, inExclusiveRange(1.2, 1.8));
    await tester.pump(ms(91));
    await tester.pump(ms(1));
    expect(error.isGone, isTrue);

    final StickyNoteToastHandle info = StickyNoteToast.show(
      hostContext(tester),
      message: text,
    );
    await tester.pump();
    await tester.pump(ms(221));
    await tester.pump(ms(1800));
    await tester.pump(ms(181));
    await tester.pump(ms(1));
    expect(info.isGone, isTrue);
  });
}
