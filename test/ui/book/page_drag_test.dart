// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/motion/motion.dart';

import '../motion/motion_test_utils.dart';

const Size page = Size(400, 800);

/// Three pages with a list each; a row counts its taps and its long presses.
class _Book extends StatefulWidget {
  const _Book({this.first = 0, this.short = false});

  final int first;

  /// Pages too short to scroll.
  final bool short;

  @override
  State<_Book> createState() => _BookState();
}

class _BookState extends State<_Book> {
  late int index = widget.first;
  final List<int> taps = [0, 0, 0];
  final List<int> presses = [0, 0, 0];
  final List<int> turned = [];
  int builds = 0;

  void show(int i) => setState(() => index = i);

  @override
  Widget build(BuildContext context) => BookTurnSwitcher(
    index: index,
    count: 3,
    onTurned: (i) {
      turned.add(i);
      show(i);
    },
    builder: (context, i) {
      builds++;
      return ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: ListView.builder(
          itemCount: widget.short ? 2 : 60,
          itemExtent: 60,
          itemBuilder: (context, row) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps[i]++,
            onLongPress: () => presses[i]++,
            child: Text('row $row of $i'),
          ),
        ),
      );
    },
  );
}

Future<_BookState> _pump(
  WidgetTester tester, {
  int first = 0,
  bool reduced = false,
  bool short = false,
  EdgeInsets gestures = EdgeInsets.zero,
}) async {
  tester.view
    ..physicalSize = page
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    motionApp(
      reduced: reduced,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(systemGestureInsets: gestures),
          child: _Book(first: first, short: short),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  // The other two pages are built while the app is idle.
  for (var i = 0; i < 2; i++) {
    await tester.pump(ms(BookMotion.warmIdle + 1));
    await tester.pump();
  }
  return tester.state<_BookState>(find.byType(_Book));
}

/// The page that turns, or null.
PageCurl? _leaf(WidgetTester tester) => tester
    .widgetList<PageCurl>(find.byType(PageCurl, skipOffstage: false))
    .where((c) => c.active)
    .firstOrNull;

/// Moves by [by] in [steps], [each] ms apart.
Future<void> _move(
  WidgetTester tester,
  TestGesture finger,
  Offset by, {
  int steps = 10,
  int each = 16,
  int from = 0,
}) async {
  for (var i = 1; i <= steps; i++) {
    await finger.moveBy(by / steps.toDouble(), timeStamp: ms(from + i * each));
    await tester.pump(ms(each));
  }
}

void main() {
  test('letting go: far enough, or fast enough, and never on the way back', () {
    bool turns(double travelled, double speed, {double width = 400}) =>
        PageDrag.turns(travelled: travelled, speed: speed, width: width);
    expect(turns(111, 0), isFalse);
    expect(turns(113, 0), isTrue);
    expect(turns(60, 600), isTrue, reason: 'a flick');
    expect(turns(40, 2000), isFalse, reason: 'a twitch');
    expect(turns(60, 400), isFalse, reason: 'half-hearted');
    expect(turns(300, -300), isFalse, reason: 'on its way back');
    expect(turns(89, 0, width: 200), isFalse);
    expect(turns(141, 0, width: 1200), isTrue, reason: 'no arm wave needed');
  });

  testWidgets('forward: the corner stays under the finger, back and forth, '
      'and nothing builds', (tester) async {
    final book = await _pump(tester);
    final finger = await tester.startGesture(const Offset(380, 700));
    await _move(tester, finger, const Offset(-30, 0), steps: 3);
    final leaf = _leaf(tester)!;
    final builds = book.builds;
    Offset corner() =>
        CurlGeometry(page, leaf.turn.value, leaf.grip.value).held;
    await _move(tester, finger, const Offset(-150, -20));
    expect((corner() - const Offset(200, 680)).distance, lessThan(1));
    await _move(tester, finger, const Offset(90, 0));
    expect((corner() - const Offset(290, 680)).distance, lessThan(1));
    expect(book.index, 0, reason: 'not turned before the finger lets go');
    expect(book.builds, builds);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('held high, the top corner comes', (tester) async {
    await _pump(tester);
    final finger = await tester.startGesture(const Offset(380, 150));
    await _move(tester, finger, const Offset(-200, 0));
    final leaf = _leaf(tester)!;
    expect(leaf.grip.value.top, isTrue);
    expect(
      (CurlGeometry(page, leaf.turn.value, leaf.grip.value).held -
              const Offset(180, 150))
          .distance,
      lessThan(1),
    );
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a short slow drag settles back; a longer one turns, and the '
      'new page is told at once', (tester) async {
    final book = await _pump(tester);
    var finger = await tester.startGesture(const Offset(300, 600));
    await _move(tester, finger, const Offset(-100, 0), each: 60);
    await finger.up(timeStamp: ms(900));
    await tester.pump();
    expect(book.turned, isEmpty);
    expect(_leaf(tester), isNotNull, reason: 'calmly, not in one frame');
    await tester.pumpAndSettle();
    expect(_leaf(tester), isNull);
    expect(book.index, 0);
    expect(find.text('row 0 of 0').hitTestable(), findsOneWidget);

    finger = await tester.startGesture(const Offset(300, 600));
    await _move(tester, finger, const Offset(-130, 0), each: 60);
    await finger.up(timeStamp: ms(900));
    expect(book.turned, [1], reason: 'before the page has landed');
    await tester.pumpAndSettle();
    expect(find.text('row 0 of 1').hitTestable(), findsOneWidget);
    expect(find.text('row 0 of 0'), findsNothing);
  });

  testWidgets('back: the earlier page comes back from the left', (
    tester,
  ) async {
    final book = await _pump(tester, first: 1);
    final finger = await tester.startGesture(const Offset(100, 600));
    await _move(tester, finger, const Offset(30, 0), steps: 3);
    final leaf = _leaf(tester)!;
    expect(
      find.descendant(
        of: find.byWidget(leaf),
        matching: find.text('row 0 of 0'),
      ),
      findsOneWidget,
    );
    expect(leaf.turn.value, greaterThan(0.95));
    await _move(tester, finger, const Offset(200, 0), each: 40);
    expect(leaf.turn.value, closeTo(0.5, 0.03));
    await finger.up();
    await tester.pumpAndSettle();
    expect(book.turned, [0]);
    expect(find.text('row 0 of 0').hitTestable(), findsOneWidget);
  });

  testWidgets('a flick turns sooner; one light tick when the page lands', (
    tester,
  ) async {
    final ticks = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') ticks.add(call.arguments);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final book = await _pump(tester);
    await tester.flingFrom(const Offset(300, 600), const Offset(-80, 0), 1200);
    expect(book.turned, [1]);
    expect(ticks, isEmpty);
    await tester.pumpAndSettle();
    expect(ticks, ['HapticFeedbackType.selectionClick']);
    book.show(2);
    await tester.pumpAndSettle();
    expect(ticks, hasLength(1), reason: 'a tab does not tick');
  });

  testWidgets('caught in mid-air the page stops, and can be pushed back', (
    tester,
  ) async {
    final book = await _pump(tester);
    book.show(1);
    await tester.pump();
    await tester.pump(ms(1));
    await tester.pump(ms(150));
    final leaf = _leaf(tester)!;
    final finger = await tester.startGesture(const Offset(200, 600));
    final at = leaf.turn.value;
    expect(at, inExclusiveRange(0.3, 0.7));
    await tester.pump(ms(400));
    expect(leaf.turn.value, at, reason: 'it stays while the finger does');
    await _move(tester, finger, const Offset(180, 0), each: 40, from: 400);
    expect(leaf.turn.value, lessThan(at - 0.3));
    expect(book.presses, [0, 0, 0], reason: 'a drag, not a press');
    await finger.up();
    expect(book.turned, [0]);
    await tester.pumpAndSettle();
    expect(find.text('row 0 of 0').hitTestable(), findsOneWidget);
  });

  testWidgets('a second try right after a half-hearted one turns; so does a '
      'swipe back right after one past the end', (tester) async {
    final book = await _pump(tester, first: 1);
    var finger = await tester.startGesture(const Offset(300, 600));
    await _move(tester, finger, const Offset(-100, 0), each: 60);
    await finger.up(timeStamp: ms(900));
    await tester.pump(ms(60));
    expect(_leaf(tester), isNotNull, reason: 'still settling');
    finger = await tester.startGesture(const Offset(300, 600));
    await _move(tester, finger, const Offset(-130, 0), each: 40);
    await finger.up(timeStamp: ms(900));
    expect(book.turned, [2]);
    await tester.pumpAndSettle();

    finger = await tester.startGesture(const Offset(300, 600));
    await _move(tester, finger, const Offset(-200, 0));
    await finger.up(timeStamp: ms(900));
    await tester.pump(ms(30));
    expect(_leaf(tester)!.last, isTrue);
    await tester.flingFrom(const Offset(100, 600), const Offset(150, 0), 1000);
    expect(book.turned, [2, 1]);
    await tester.pumpAndSettle();
    expect(find.text('row 0 of 1').hitTestable(), findsOneWidget);
  });

  testWidgets('a tap on a running turn does its work and the turn runs on', (
    tester,
  ) async {
    final book = await _pump(tester);
    book.show(1);
    await tester.pump();
    await tester.pump(ms(1));
    await tester.pump(ms(120));
    await tester.tapAt(const Offset(200, 600));
    expect(book.taps, [0, 1, 0]);
    await tester.pumpAndSettle();
    expect(book.index, 1);
    expect(_leaf(tester), isNull);
  });

  testWidgets('a slow tap right after a change reaches the row', (
    tester,
  ) async {
    Future<void> slowTap(_BookState book, int page, int held) async {
      final before = book.taps[page];
      final finger = await tester.startGesture(const Offset(200, 600));
      await tester.pump(ms(held));
      await finger.up();
      await tester.pumpAndSettle();
      expect(book.taps[page], before + 1);
      expect(book.index, page);
      expect(_leaf(tester), isNull);
    }

    final book = await _pump(tester);
    for (final held in [350, 450]) {
      for (final after in [60, 150, 280]) {
        final to = 1 - book.index;
        book.show(to);
        await tester.pump();
        await tester.pump(ms(1));
        await tester.pump(ms(after));
        expect(_leaf(tester), isNotNull, reason: 'the turn still runs');
        await slowTap(book, to, held);
      }
    }
    for (final held in [350, 450]) {
      for (final after in [240, 320]) {
        final to = 1 - book.index;
        final finger = await tester.startGesture(
          Offset(to == 1 ? 300 : 100, 600),
        );
        await _move(tester, finger, Offset(to == 1 ? -200 : 200, 0), each: 40);
        await finger.up(timeStamp: ms(900));
        await tester.pump();
        await tester.pump(ms(after));
        expect(_leaf(tester), isNotNull, reason: 'the page still falls');
        await slowTap(book, to, held);
      }
    }
  });

  testWidgets('a finger that rests on a running turn and then moves up '
      'scrolls', (tester) async {
    final book = await _pump(tester);
    book.show(1);
    await tester.pump();
    await tester.pump(ms(1));
    await tester.pump(ms(150));
    final finger = await tester.startGesture(const Offset(200, 600));
    await tester.pump(ms(350));
    await _move(tester, finger, const Offset(0, -300), each: 40, from: 350);
    await finger.up();
    await tester.pumpAndSettle();
    final list = tester.state<ScrollableState>(
      find.byType(Scrollable).hitTestable(),
    );
    expect(list.position.pixels, greaterThan(200));
    expect(book.index, 1);
    expect(_leaf(tester), isNull);
  });

  testWidgets('a small nudge on a running turn stays with the chosen page', (
    tester,
  ) async {
    final book = await _pump(tester);
    for (final by in [-30.0, 30.0]) {
      book.show(0);
      await tester.pumpAndSettle();
      book.show(1);
      await tester.pump();
      await tester.pump(ms(1));
      await tester.pump(ms(110));
      final finger = await tester.startGesture(const Offset(200, 600));
      expect(_leaf(tester)!.turn.value, lessThan(0.5));
      await _move(tester, finger, Offset(by, 0), steps: 5, each: 40);
      await finger.up(timeStamp: ms(400));
      await tester.pumpAndSettle();
      expect(book.index, 1, reason: 'nudged by $by');
    }
    book.show(0);
    await tester.pumpAndSettle();

    // A swipe whose finger bounces and goes on a little the same way.
    var finger = await tester.startGesture(const Offset(300, 600));
    await _move(tester, finger, const Offset(-130, 0), each: 60);
    await finger.up(timeStamp: ms(900));
    await tester.pump();
    await tester.pump(ms(48));
    finger = await tester.startGesture(const Offset(170, 600));
    expect(_leaf(tester)!.turn.value, lessThan(0.5));
    await _move(tester, finger, const Offset(-30, 0), steps: 5, each: 40);
    await finger.up(timeStamp: ms(400));
    await tester.pumpAndSettle();
    expect(book.index, 1);
    expect(book.turned, [1]);
  });

  testWidgets('a scroll started on a running turn scrolls, and the turn '
      'lands', (tester) async {
    final book = await _pump(tester, first: 1);
    book.show(0);
    await tester.pump();
    await tester.pump(ms(1));
    await tester.pump(ms(120));
    final finger = await tester.startGesture(const Offset(200, 600));
    await _move(tester, finger, const Offset(4, -200), each: 40);
    await tester.pump(ms(200));
    expect(_leaf(tester), isNull);
    expect(book.index, 0);
    expect(find.text('row 0 of 0').hitTestable(), findsNothing);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a tab, or a tap with another finger, during a drag', (
    tester,
  ) async {
    final book = await _pump(tester);
    final finger = await tester.startGesture(const Offset(380, 600));
    await _move(tester, finger, const Offset(-150, 0));
    await tester.tapAt(const Offset(60, 100), pointer: 7);
    expect(book.taps, [1, 0, 0]);
    expect(_leaf(tester), isNotNull);
    book.show(2);
    await tester.pump();
    await _move(tester, finger, const Offset(-50, 0));
    await finger.up();
    await tester.pumpAndSettle();
    expect(book.index, 2);
    expect(book.turned, isEmpty);
    expect(_leaf(tester), isNull);
    expect(find.text('row 0 of 2').hitTestable(), findsOneWidget);
  });

  group('by accident nothing turns:', () {
    Future<void> still(
      WidgetTester tester,
      List<Offset> path, {
      int each = 16,
      bool short = false,
    }) async {
      final book = await _pump(tester, first: 1, short: short);
      final finger = await tester.startGesture(const Offset(200, 500));
      var from = 0;
      for (final by in path) {
        await _move(tester, finger, by, each: each, from: from);
        from += 10 * each;
        expect(_leaf(tester), isNull, reason: 'after $by');
      }
      await finger.up();
      await tester.pumpAndSettle();
      expect(book.turned, isEmpty);
    }

    testWidgets('a scroll', (tester) => still(tester, [const Offset(0, -300)]));

    testWidgets('a slanted scroll, up to 45 degrees and past it', (
      tester,
    ) async {
      await still(tester, [const Offset(100, -200)]);
      await still(tester, [const Offset(-180, -180)]);
      await still(tester, [const Offset(170, 100)]);
    });

    testWidgets(
      'a scroll that goes sideways later',
      (tester) => still(tester, [const Offset(0, -60), const Offset(-200, 0)]),
    );

    testWidgets(
      'a page too short to scroll, moved up and then sideways',
      (tester) => still(tester, [
        const Offset(0, -60),
        const Offset(-200, 0),
      ], short: true),
    );

    testWidgets(
      'a shaky thumb',
      (tester) => still(tester, const [
        Offset(20, 4),
        Offset(-38, -6),
        Offset(30, 5),
      ], each: 4),
    );

    testWidgets('a resting thumb that slides off, and its long press', (
      tester,
    ) async {
      final book = await _pump(tester);
      final finger = await tester.startGesture(const Offset(200, 500));
      await tester.pump(ms(600));
      await _move(tester, finger, const Offset(-200, 0), from: 600);
      await finger.up();
      await tester.pumpAndSettle();
      expect(book.presses, [1, 0, 0]);
      expect(book.turned, isEmpty);
    });

    testWidgets('a tap', (tester) async {
      final book = await _pump(tester);
      final finger = await tester.startGesture(const Offset(200, 500));
      await finger.moveBy(const Offset(12, 3));
      await finger.up();
      await tester.pumpAndSettle();
      expect(book.taps, [1, 0, 0]);
      expect(book.turned, isEmpty);
    });
  });

  testWidgets('the ends of the book: the corner gives a little and drops, no '
      'page is there', (tester) async {
    for (final (first, by) in [(0, 250.0), (2, -250.0)]) {
      await tester.pumpWidget(const SizedBox());
      final book = await _pump(tester, first: first);
      final finger = await tester.startGesture(const Offset(200, 600));
      await _move(tester, finger, Offset(by, 0));
      final leaf = _leaf(tester)!;
      expect(leaf.last, isTrue);
      expect(leaf.turn.value, inExclusiveRange(0, PageDrag.giveAfter));
      await finger.up();
      await tester.pumpAndSettle();
      expect(book.turned, isEmpty);
      expect(book.index, first);
      expect(_leaf(tester), isNull);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the edges belong to the Back gesture of the phone', (
    tester,
  ) async {
    final book = await _pump(
      tester,
      first: 1,
      gestures: const EdgeInsets.symmetric(horizontal: 30),
    );
    for (final (x, by) in [(10.0, 300.0), (390.0, -300.0)]) {
      final finger = await tester.startGesture(Offset(x, 600));
      await _move(tester, finger, Offset(by, 0));
      expect(_leaf(tester), isNull);
      await finger.up();
      await tester.pumpAndSettle();
    }
    expect(book.turned, isEmpty);
    // When the system takes a finger that is turning, the page settles back.
    final finger = await tester.startGesture(const Offset(340, 600));
    await _move(tester, finger, const Offset(-250, 0));
    expect(_leaf(tester), isNotNull);
    await finger.cancel();
    await tester.pumpAndSettle();
    expect(book.turned, isEmpty);
    expect(_leaf(tester), isNull);
  });

  testWidgets('reduced motion: a swipe changes the page with the fade, and '
      'nothing follows the finger', (tester) async {
    final book = await _pump(tester, reduced: true);
    final finger = await tester.startGesture(const Offset(300, 600));
    await _move(tester, finger, const Offset(-200, 0));
    expect(_leaf(tester), isNull);
    expect(book.turned, isEmpty);
    await finger.up();
    expect(book.turned, [1]);
    await tester.pump();
    await tester.pump(ms(1));
    await tester.pump(ms(75));
    final fading = poseBoxes(tester)
        .where((b) => b.mode == MotionPoseMode.play)
        .single;
    expect(opacityOf(fading), closeTo(0.5, 0.05));
    await tester.pumpAndSettle();
    expect(find.text('row 0 of 1').hitTestable(), findsOneWidget);
    // Past the end: nothing.
    await tester.dragFrom(const Offset(100, 600), const Offset(200, 0));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(100, 600), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(book.index, 0);
  });

  testWidgets('the scroll place of each page is kept', (tester) async {
    await _pump(tester);
    await tester.drag(find.text('row 5 of 0'), const Offset(0, -600));
    await tester.pumpAndSettle();
    final at = tester.getTopLeft(find.text('row 12 of 0'));
    await tester.flingFrom(const Offset(300, 600), const Offset(-150, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('row 0 of 1').hitTestable(), findsOneWidget);
    await tester.flingFrom(const Offset(100, 600), const Offset(150, 0), 1000);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('row 12 of 0')), at);
  });

  testWidgets('a screen reader gets no swipe action, and never the other '
      'page of a drag', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, first: 1);
    final finger = await tester.startGesture(const Offset(380, 600));
    await _move(tester, finger, const Offset(-200, 0));
    final shown = find.semantics.byLabel(RegExp(r'of 1$')).evaluate();
    expect(shown, isNotEmpty);
    expect(find.semantics.byLabel(RegExp(r'of [02]$')).evaluate(), isEmpty);
    // Neither the rows nor anything above them offers a sideways scroll.
    for (SemanticsNode? node = shown.first; node != null; node = node.parent) {
      final data = node.getSemanticsData();
      expect(data.hasAction(SemanticsAction.scrollLeft), isFalse);
      expect(data.hasAction(SemanticsAction.scrollRight), isFalse);
    }
    await finger.up();
    await tester.pumpAndSettle();
    handle.dispose();
  });

  testWidgets('while something on the page still moves it is drawn live, then '
      'from one picture', (tester) async {
    await _pump(tester);
    SnapshotController picture() => _leaf(tester)!.picture;
    final other = AnimationController(vsync: tester, duration: ms(100));
    addTearDown(other.dispose);
    final finger = await tester.startGesture(const Offset(380, 600));
    other.forward();
    await _move(tester, finger, const Offset(-60, 0), steps: 4, each: 10);
    expect(picture().allowSnapshotting, isFalse);
    await _move(tester, finger, const Offset(-60, 0), steps: 10);
    expect(picture().allowSnapshotting, isTrue);
    await finger.up();
    await tester.pumpAndSettle();
  });
}
