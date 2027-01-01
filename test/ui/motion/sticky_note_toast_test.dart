import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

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
  testWidgets('rises in 220 ms, stays, sinks in 180 ms', (
    WidgetTester tester,
  ) async {
    await pumpHost(tester);
    final StickyNoteToastHandle handle = StickyNoteToast.show(
      hostContext(tester),
      message: text,
      tint: StickyTint.spruce,
    );
    await tester.pump();
    await tester.pump();
    final RenderMotionPoseBox box = noteBox(tester);
    expect(find.text(text), findsOneWidget);
    expect(box.pose, isA<SlipPose>());
    expect(box.animation.value, 0);
    expect(opacityOf(box), 0);

    await tester.pump(ms(110));
    expect(box.animation.value, inExclusiveRange(0.2, 0.8));
    await tester.pump(ms(110));
    expect(box.animation.value, 1);
    expect(opacityOf(box), 1);

    await tester.pump(ms(1)); // the flip reports done, the hold starts

    // It stays for 4 s, still at rest.
    await tester.pump(ms(3999));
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

  for (final bool dark in <bool>[false, true]) {
    final String theme = dark ? 'dark' : 'light';
    testWidgets('the slip is flat paper in the theme tint and takes no '
        'touches, $theme', (WidgetTester tester) async {
      await tester.pumpWidget(
        motionApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          home: const Scaffold(body: SizedBox()),
        ),
      );
      StickyNoteToast.show(
        hostContext(tester),
        message: text,
        tint: StickyTint.heart,
      );
      await tester.pump();
      await tester.pump(ms(220));
      final AppColors colors = dark ? AppColors.dark : AppColors.light;
      // Flat note paper with a pencil outline: the light pastel by day and
      // the dimmed night note at night. No tape, no tilt, no cut.
      final SlipPainter paper = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(StickyNoteToast),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((CustomPaint p) => p.painter)
          .whereType<SlipPainter>()
          .single;
      expect(paper.fill, dark ? colors.noteHeart : colors.tintHeart);
      expect(paper.line, colors.pencil);
      final Text message = tester.widget<Text>(find.text(text));
      expect(message.style?.color, colors.noteInk);
      expect(find.byType(PencilNote), findsNothing);
      expect(
        find.descendant(
          of: find.byType(StickyNoteToast),
          matching: find.byType(Transform),
        ),
        findsNothing,
        reason: 'the message is printed straight',
      );
      expect(
        find.descendant(
          of: find.byType(StickyNoteToast),
          matching: find.byType(DecoratedBox),
        ),
        findsNothing,
        reason: 'no flat box with a shadow or gradient',
      );
      expect(
        find.ancestor(
          of: find.byType(StickyNoteToast),
          matching: find.byType(IgnorePointer),
        ),
        findsWidgets,
      );
      await tester.pumpAndSettle(ms(2000));
    });
  }

  group('a note with a button', () {
    Future<StickyNoteToastHandle> showWithAction(
      WidgetTester tester,
      List<String> log,
    ) async {
      await pumpHost(tester);
      final StickyNoteToastHandle handle = StickyNoteToast.show(
        hostContext(tester),
        message: text,
        actionLabel: 'Undo',
        onAction: () => log.add('undo'),
      );
      await tester.pump();
      await tester.pump(ms(220));
      await tester.pump(ms(1));
      return handle;
    }

    testWidgets('a tap on the button runs it once and peels the note off', (
      WidgetTester tester,
    ) async {
      final List<String> log = <String>[];
      final StickyNoteToastHandle handle = await showWithAction(tester, log);

      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(log, <String>['undo']);

      await tester.pump(ms(181));
      await tester.pump(ms(1));
      expect(handle.isGone, isTrue);
      expect(log, <String>['undo']);
    });

    testWidgets('the paper and the message take no touches', (
      WidgetTester tester,
    ) async {
      final List<String> log = <String>[];
      final StickyNoteToastHandle handle = await showWithAction(tester, log);

      expect(find.text('Undo').hitTestable(), findsOneWidget);
      expect(find.text(text).hitTestable(), findsNothing);

      // A tap on the paper reaches the page below instead.
      await tester.tap(find.text(text), warnIfMissed: false);
      await tester.pump();
      expect(log, isEmpty);
      expect(handle.isGone, isFalse);
      handle.dismiss();
      await tester.pumpAndSettle(ms(200));
    });

    testWidgets('the button is tap sized and is a labelled button', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final List<String> log = <String>[];
      final StickyNoteToastHandle handle = await showWithAction(tester, log);

      final Size size = tester.getSize(
        find.ancestor(
          of: find.text('Undo'),
          matching: find.byType(GestureDetector),
        ),
      );
      expect(size.width, greaterThanOrEqualTo(AppSizes.tap));
      expect(size.height, greaterThanOrEqualTo(AppSizes.tap));
      expect(
        tester.getSemantics(find.text('Undo')),
        // The kit's secondary button.
        matchesSemantics(
          label: 'Undo',
          isButton: true,
          hasTapAction: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );
      handle.dismiss();
      await tester.pumpAndSettle(ms(200));
      semantics.dispose();
    });

    testWidgets('it stays 10 s, then peels off without running the button', (
      WidgetTester tester,
    ) async {
      final List<String> log = <String>[];
      final StickyNoteToastHandle handle = await showWithAction(tester, log);

      await tester.pump(ms(9998));
      expect(handle.isGone, isFalse);
      expect(find.text('Undo'), findsOneWidget);
      await tester.pump(ms(2));
      await tester.pump(ms(181));
      await tester.pump(ms(1));
      expect(handle.isGone, isTrue);
      expect(log, isEmpty);
    });

    testWidgets('its time runs in the background, also mid-rise', (
      WidgetTester tester,
    ) async {
      await pumpHost(tester);
      final StickyNoteToastHandle handle = StickyNoteToast.show(
        hostContext(tester),
        message: text,
        actionLabel: 'Undo',
        onAction: () {},
      );
      await tester.pump();
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 40));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(ms(181));
      await tester.pump(ms(1));
      expect(handle.isGone, isTrue);
    });

    testWidgets('no time limit while a screen reader is on', (
      WidgetTester tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pumpHost(tester);
      int gone = 0;
      final StickyNoteToastHandle handle = StickyNoteToast.show(
        hostContext(tester),
        message: text,
        actionLabel: 'Undo',
        onAction: () {},
        onGone: () => gone++,
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(hours: 1));
      expect(handle.isGone, isFalse);
      expect(gone, 0);

      // Switched off again: the usual time starts.
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await tester.pump();
      await tester.pump(MotionSpecs.noteHoldUndo);
      await tester.pumpAndSettle();
      expect(handle.isGone, isTrue);
      expect(gone, greaterThan(0));
    });

    testWidgets('onGone also comes when a newer slip replaces it', (
      WidgetTester tester,
    ) async {
      await pumpHost(tester);
      int gone = 0;
      StickyNoteToast.show(
        hostContext(tester),
        message: text,
        actionLabel: 'Undo',
        onAction: () {},
        onGone: () => gone++,
      );
      // Before the first frame of the first one.
      StickyNoteToast.show(hostContext(tester), message: 'next');
      expect(gone, 1);
      await tester.pumpAndSettle();
      await tester.pump(MotionSpecs.noteHold);
      await tester.pumpAndSettle();
    });

    test('a label needs an action and the other way round', () {
      expect(
        () => StickyNoteToast(message: text, actionLabel: 'Undo'),
        throwsAssertionError,
      );
      expect(
        () => StickyNoteToast(message: text, onAction: () {}),
        throwsAssertionError,
      );
    });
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
    await tester.pump(MotionSpecs.noteHold);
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

  testWidgets('on a page with tabs the slip stands above them (art pass 3, '
      'finding 10)', (WidgetTester tester) async {
    Future<Rect> shown(BuildContext context) async {
      final note = StickyNoteToast.show(context, message: text);
      await tester.pump();
      await tester.pump(ms(220));
      final rect = tester.getRect(find.byType(StickyNoteToast));
      note.dismiss();
      await tester.pump(ms(1));
      await tester.pump(ms(400));
      return rect;
    }

    final inset = ValueNotifier<double>(72);
    addTearDown(inset.dispose);
    await tester.pumpWidget(
      motionApp(
        home: Scaffold(
          body: Column(
            children: [
              const Expanded(child: SizedBox(key: ValueKey('plain'))),
              Expanded(
                child: BookTabsInset(
                  inset: inset,
                  child: Container(key: const ValueKey('home')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final plain = await shown(
      tester.element(find.byKey(const ValueKey('plain'))),
    );
    final onHome = await shown(
      tester.element(find.byKey(const ValueKey('home'))),
    );
    expect(plain.bottom - onHome.bottom, 72);
    // So the tabs at the foot stay clear.
    final screen = tester.getSize(find.byType(Scaffold));
    expect(onHome.bottom, lessThanOrEqualTo(screen.height - 72));
  });

  testWidgets('the slip rises from below its place and sinks back into the '
      'page stack, with no fade', (WidgetTester tester) async {
    const pose = SlipPose();
    const size = Size(176, 60);
    final start = Matrix4.identity();
    expect(pose.writeTransform(start, 0, size), isTrue);
    expect(start.getTranslation().y, PagesBookTokens.slipRise * 60);
    expect(pose.opacityAt(0), 0);
    expect(pose.writeTransform(Matrix4.identity(), 1, size), isFalse);
    expect(pose.opacityAt(0.4), 1, reason: 'no layer in between');
    final gone = Matrix4.identity();
    expect(pose.writeTransform(gone, 2, size), isTrue);
    expect(
      gone.getTranslation().y,
      closeTo(PagesBookTokens.slipRise * 60, 1e-9),
    );
    expect(pose.opacityAt(2), 0);
  });

  testWidgets('an error note stays 10 s and an info note 4 s', (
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
    // Still at rest just before its time is up.
    await tester.pump(ms(9999));
    expect(box.animation.value, 1);
    expect(error.isGone, isFalse);
    // The peel-off starts at 10 s and takes 180 ms.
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
    await tester.pump(MotionSpecs.noteHold);
    await tester.pump(ms(181));
    await tester.pump(ms(1));
    expect(info.isGone, isTrue);
  });

  testWidgets('a second error under a kept slip leaves the first one', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: SizedBox()),
      ),
    );
    final context = tester.element(find.byType(Scaffold));
    StickyNoteToast.show(
      context,
      message: 'removed',
      actionLabel: 'Undo',
      onAction: () {},
      keep: true,
    );
    for (final (message, about) in [
      (Strings.saveFailed, SlipTopic.save),
      ('no copy', SlipTopic.copy),
      ('no copy', SlipTopic.copy),
    ]) {
      StickyNoteToast.show(
        context,
        message: message,
        isError: true,
        about: about,
      );
    }
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('removed\n${Strings.saveFailed}\nno copy'), findsOneWidget);

    StickyNoteToast.settle(context, SlipTopic.save);
    await tester.pump();
    expect(find.text('removed\nno copy'), findsOneWidget);
    await tester.pump(const Duration(seconds: 15));
  });

  for (final way in ['its button', 'a page that opens']) {
    testWidgets('an error under a kept slip is told when $way takes the slip '
        'away', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: SizedBox()),
        ),
      );
      final context = tester.element(find.byType(Scaffold));
      StickyNoteToast.show(
        context,
        message: 'removed',
        actionLabel: 'Undo',
        onAction: () {},
        keep: true,
      );
      StickyNoteToast.show(context, message: 'no copy', isError: true);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      way == 'its button'
          ? await tester.tap(find.text('Undo'))
          : StickyNoteToast.dismissAction(context);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('no copy'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
      // A later note does not hide it either.
      StickyNoteToast.show(context, message: 'done');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('done\nno copy'), findsOneWidget);
      // Told once more is enough: the one after that is clean.
      StickyNoteToast.show(context, message: 'next');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('next'), findsOneWidget);
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(find.textContaining('no copy'), findsNothing);
    });
  }

  testWidgets('what works again takes back only the errors about it, also the '
      "slip's own", (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: SizedBox()),
      ),
    );
    final context = tester.element(find.byType(Scaffold));
    void error(SlipTopic about) => StickyNoteToast.show(
      context,
      message: 'phone full',
      isError: true,
      about: about,
    );
    StickyNoteToast.show(
      context,
      message: 'removed',
      actionLabel: 'Undo',
      onAction: () {},
      keep: true,
    );
    error(SlipTopic.restore);
    error(SlipTopic.copy);
    await tester.pump();
    // The same words about two things are said once.
    expect(find.text('removed\nphone full'), findsOneWidget);
    StickyNoteToast.settle(context, SlipTopic.copy);
    await tester.pump();
    expect(find.text('removed\nphone full'), findsOneWidget);
    StickyNoteToast.settle(context, SlipTopic.restore);
    await tester.pump();
    expect(find.text('removed'), findsOneWidget);
    StickyNoteToast.dismissAction(context);

    error(SlipTopic.restore);
    await tester.pump(const Duration(seconds: 1));
    StickyNoteToast.settle(context, SlipTopic.copy);
    await tester.pumpAndSettle();
    expect(find.text('phone full'), findsOneWidget);
    StickyNoteToast.settle(context, SlipTopic.restore);
    await tester.pumpAndSettle();
    expect(find.text('phone full'), findsNothing);
  });

  for (final reader in [true, false]) {
    testWidgets('a slip out of sight keeps its time, screen reader $reader at '
        'the start', (tester) async {
      final features = tester.platformDispatcher;
      addTearDown(features.clearAccessibilityFeaturesTestValue);
      void screenReader(bool on) => features.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(accessibleNavigation: on);
      screenReader(reader);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: SizedBox()),
        ),
      );
      final context = tester.element(find.byType(Scaffold));
      StickyNoteToast.show(
        context,
        message: 'removed',
        actionLabel: 'Undo',
        onAction: () {},
      );
      if (reader) await tester.pump(const Duration(seconds: 1));
      final answered = Completer<void>();
      unawaited(
        StickyNoteToast.hiddenWhile(context, () => answered.future),
      );
      await tester.pump();
      // The screen reader changes while the question is open.
      screenReader(!reader);
      await tester.pump();
      screenReader(false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 30));

      answered.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Undo'), findsOneWidget);
      await tester.pump(const Duration(seconds: 15));
    });
  }
}
