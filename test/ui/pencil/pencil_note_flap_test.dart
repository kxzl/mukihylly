// The dialog as a flap (plan, "Dialogs"): the note hangs from a crease at its
// top, unfolds from lying back to flat from one snapshot over a flat scrim,
// and a plain fade under reduced motion.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../../helpers/bundled_fonts.dart';
import '../motion/motion_test_utils.dart';

Future<void> _open(WidgetTester tester, {bool reduced = false}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    motionApp(
      reduced: reduced,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: PencilButton(
              label: 'Ask',
              onPressed: () => showPencilDialog<void>(
                context,
                builder: (context) => PencilNoteDialog(
                  title: 'Sure?',
                  content: const Text('This changes things.'),
                  actions: [
                    PencilButton(
                      label: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Ask'));
  await tester.pump();
}

RenderMotionPoseBox _flap(WidgetTester tester) => tester
    .renderObjectList<RenderMotionPoseBox>(
      find.descendant(
        of: find.byType(PencilNoteDialog),
        matching: find.byType(MotionPoseBox),
      ),
    )
    .single;

void main() {
  setUpAll(loadBundledFonts);

  test('FlapPose hangs on the top edge and is flat at rest', () {
    const pose = FlapPose(Curves.linear);
    const size = Size(300, 200);
    expect(pose.opacityAt(0), 0, reason: 'hidden before it starts');
    expect(pose.opacityAt(0.01), 1);
    final m = Matrix4.identity();
    expect(pose.writeTransform(m, 0.3, size), isTrue);
    // The crease: the top edge's middle stays where it is.
    final top = MatrixUtils.transformPoint(m, const Offset(150, 0));
    expect(top.dx, closeTo(150, 1e-6));
    expect(top.dy, closeTo(0, 1e-6));
    // The bottom edge is still folded away: shorter on screen than at rest.
    final bottom = MatrixUtils.transformPoint(m, const Offset(150, 200));
    expect(bottom.dy, lessThan(200));
    expect(pose.writeTransform(Matrix4.identity(), 1, size), isFalse);
  });

  testWidgets('the note unfolds in the note time, from a snapshot, and is '
      'live at rest', (tester) async {
    await _open(tester);

    final box = _flap(tester);
    expect(box.pose, isA<FlapPose>());
    expect(find.byType(PencilNote), findsOneWidget);
    final snapshot = tester.widget<SnapshotWidget>(
      find.descendant(
        of: find.byType(PencilNoteDialog),
        matching: find.byType(SnapshotWidget),
      ),
    );
    expect(snapshot.controller.allowSnapshotting, isTrue);
    await tester.pump(ms(110));
    expect(box.animation.value, inExclusiveRange(0.1, 0.95));
    expect(
      box.pose.writeTransform(
        Matrix4.identity(),
        box.animation.value,
        box.size,
      ),
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(box.animation.value, 1);
    expect(snapshot.controller.allowSnapshotting, isFalse);
    // At rest a button works as usual.
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(PencilNote), findsNothing);
  });

  testWidgets('the scrim is flat: no blur, no shadow, no opacity layer', (
    tester,
  ) async {
    await _open(tester);
    await tester.pumpAndSettle();

    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(Opacity), findsNothing);
    expect(find.byType(ModalBarrier), findsWidgets);
  });

  testWidgets('reduced motion: a 150 ms fade, no fold', (tester) async {
    await _open(tester, reduced: true);

    final box = _flap(tester);
    expect(box.pose, isA<FadePose>());
    expect(box.pose.writeTransform(Matrix4.identity(), 0.5, box.size), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Sure?'), findsOneWidget);
  });

  testWidgets('the dialog is a labelled route scope with a header title', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.text('Sure?')).flagsCollection.isHeader,
      isTrue,
    );
    expect(find.bySemanticsLabel('Sure?'), findsWidgets);
    semantics.dispose();
  });
}
