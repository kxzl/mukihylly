// The paper lift at the end of a scroll: no stretch or glow, the floor sheet's
// edge lifts under the finger and settles in about 200 ms; reduced motion
// stops hard.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';

import '../../helpers/fake_catalog.dart';
import '../motion/motion_test_utils.dart';

final _android = AppTheme.light.copyWith(platform: TargetPlatform.android);
final _ios = AppTheme.light.copyWith(platform: TargetPlatform.iOS);

const _lastRow = ValueKey('last-row');

/// A long page: [before] slivers, 1200 dp of floor, a tappable row, then the
/// end.
Widget _page({
  bool reduced = false,
  ThemeData? theme,
  List<Widget> before = const [],
  VoidCallback? onLastRow,
}) => motionApp(
  theme: theme ?? _android,
  reduced: reduced,
  home: BookPage(
    pageKey: 'lift',
    crease: BookCrease.tall,
    header: const BookHeader(title: 'Title'),
    slivers: [
      ...before,
      const SliverToBoxAdapter(child: SizedBox(height: 1200)),
      SliverToBoxAdapter(
        child: GestureDetector(
          key: _lastRow,
          behavior: HitTestBehavior.opaque,
          onTap: onLastRow,
          child: const SizedBox(height: 60),
        ),
      ),
    ],
  ),
);

Future<void> _pump(
  WidgetTester tester, {
  bool reduced = false,
  ThemeData? theme,
  List<Widget> before = const [],
  VoidCallback? onLastRow,
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _page(reduced: reduced, theme: theme, before: before, onLastRow: onLastRow),
  );
  await tester.pumpAndSettle();
}

/// The page's own scroll position, jumped to its end (or its start).
void _jump(WidgetTester tester, {required bool end}) {
  final position = tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position;
  position.jumpTo(end ? position.maxScrollExtent : 0);
}

/// The lift the floor sheet paints with right now.
double _lift(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((c) => c.painter)
    .whereType<FloorSheetPainter>()
    .single
    .lift!
    .value;

/// Drags the finger [pull] dp past the end it is at, and keeps it down.
Future<TestGesture> _pull(
  WidgetTester tester,
  double pull, {
  Offset from = const Offset(200, 400),
}) async {
  final gesture = await tester.startGesture(from);
  // The touch slop eats the first move; the rest of it is past the end.
  await gesture.moveBy(Offset(0, pull.sign * 30));
  await gesture.moveBy(Offset(0, pull));
  await tester.pump();
  return gesture;
}

void main() {
  group('paper lift', () {
    testWidgets('at the bottom the sheet lifts under the finger, then '
        'settles within 250 ms', (tester) async {
      await _pump(tester);
      _jump(tester, end: true);
      await tester.pump();
      expect(_lift(tester), 0);

      final gesture = await _pull(tester, -48);
      final lifted = _lift(tester);
      expect(lifted, lessThan(-0.3), reason: 'follows the finger');
      expect(lifted, greaterThanOrEqualTo(-1));
      await gesture.moveBy(const Offset(0, -48));
      await tester.pump();
      final deepest = _lift(tester);
      expect(deepest, lessThan(lifted), reason: 'and deepens with it');

      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final mid = _lift(tester);
      expect(mid, lessThan(0), reason: 'not an instant drop');
      expect(mid, greaterThan(deepest), reason: 'on its way back');
      await tester.pump(const Duration(milliseconds: 150));
      expect(_lift(tester), 0, reason: 'settled flat by 250 ms');
    });

    testWidgets('at the top the leading edge lifts the other way', (
      tester,
    ) async {
      await _pump(tester);
      final gesture = await _pull(tester, 60);
      expect(_lift(tester), greaterThan(0.3));
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(_lift(tester), 0);
    });

    testWidgets('the list is skewed with the sheet, and its last row can '
        'still be tapped while it is lifted', (tester) async {
      var taps = 0;
      await _pump(tester, onLastRow: () => taps++);
      _jump(tester, end: true);
      await tester.pump();
      final gesture = await _pull(tester, -96);
      await gesture.up();
      // Finger up, the lift is still on its way back.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(_lift(tester), lessThan(-0.3));
      final skew = tester.widget<Transform>(
        find.descendant(
          of: find.byType(PaperLiftSkew),
          matching: find.byType(Transform),
        ),
      );
      expect(skew.transform.entry(1, 0), isNot(0));
      await tester.tapAt(tester.getCenter(find.byKey(_lastRow)));
      expect(taps, 1);
      await tester.pump(const Duration(milliseconds: 250));
      expect(_lift(tester), 0);
    });

    testWidgets('a fling that runs into the end kicks the lift by its speed '
        'and settles', (tester) async {
      await _pump(tester);
      // Mid-list: the fling itself does not drag past the end.
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      position.jumpTo(position.maxScrollExtent - 300);
      await tester.pump();
      expect(_lift(tester), 0);
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, -200),
        4000,
      );
      var deepest = 0.0;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        deepest = deepest < _lift(tester) ? deepest : _lift(tester);
      }
      expect(deepest, lessThan(-0.2), reason: 'the kick');
      expect(deepest, greaterThanOrEqualTo(-BookTokens.liftFlingMax));
      await tester.pump(const Duration(milliseconds: 250));
      expect(_lift(tester), 0);
    });

    testWidgets('on iOS the lift follows the bounce past the end', (
      tester,
    ) async {
      await _pump(tester, theme: _ios);
      _jump(tester, end: true);
      await tester.pump();
      final gesture = await _pull(tester, -90);
      expect(_lift(tester), lessThan(-0.1));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(_lift(tester), 0);
      // And at the top.
      _jump(tester, end: false);
      await tester.pump();
      final top = await _pull(tester, 90);
      expect(_lift(tester), greaterThan(0.1));
      await top.up();
      await tester.pumpAndSettle();
      expect(_lift(tester), 0);
    });

    testWidgets('a nested scrollable never lifts the page', (tester) async {
      await _pump(
        tester,
        before: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: 50,
              child: SingleChildScrollView(
                key: const ValueKey('chips'),
                scrollDirection: Axis.horizontal,
                child: Container(width: 900, height: 50, color: Colors.red),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 100,
              child: ListView(
                key: const ValueKey('inner'),
                children: const [SizedBox(height: 400)],
              ),
            ),
          ),
        ],
      );
      for (final key in const ['chips', 'inner']) {
        final at = tester.getCenter(find.byKey(ValueKey(key)));
        // Past the start of the inner one, which is where it is at rest.
        final gesture = await tester.startGesture(at);
        await gesture.moveBy(const Offset(40, 30));
        await gesture.moveBy(const Offset(60, 90));
        await tester.pump();
        expect(_lift(tester), 0, reason: key);
        await gesture.up();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('lifting does not rebuild the list', (tester) async {
      var builds = 0;
      await _pump(
        tester,
        before: [
          SliverToBoxAdapter(
            child: Builder(
              builder: (context) {
                builds++;
                return const SizedBox(height: 10);
              },
            ),
          ),
        ],
      );
      _jump(tester, end: true);
      await tester.pump();
      _jump(tester, end: false);
      await tester.pump();
      final before = builds;
      final gesture = await _pull(tester, 90);
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(0, 10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_lift(tester), greaterThan(0.5));
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(_lift(tester), 0);
      expect(builds, before, reason: 'only the transform and the sheet change');
    });

    testWidgets('the top shadow grows from nothing, it does not pop in', (
      tester,
    ) async {
      final lift = ValueNotifier<double>(0.05);
      final scroll = ValueNotifier<double>(0);
      addTearDown(lift.dispose);
      addTearDown(scroll.dispose);
      const shadow = Color(0x2E2A3A2E);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: CustomPaint(
              size: const Size(400, 600),
              painter: FloorSheetPainter(
                scroll: scroll,
                gap: 200,
                lead: 4,
                paper: const Color(0xFFFFFFFF),
                line: const Color(0xFF000000),
                shadow: shadow,
                lift: lift,
              ),
            ),
          ),
        ),
      );
      final box = tester.renderObject<RenderBox>(find.byType(CustomPaint));
      const top = 4 + 200.0;
      final reach = BookTokens.sheetEdgeShadow + 0.05 * BookTokens.liftShadow;
      expect(
        box,
        paints
          ..rect() // the paper
          ..rect() // the valley bands, under the line
          ..rect()
          ..rect(
            rect: Rect.fromLTRB(0, top - reach, 400, top),
            color: shadow.withValues(alpha: shadow.a * 0.05),
          ),
      );
    });

    testWidgets('reduced motion: a hard stop, no lift', (tester) async {
      await _pump(tester, reduced: true);
      _jump(tester, end: true);
      await tester.pump();
      final gesture = await _pull(tester, -96);
      expect(_lift(tester), 0);
      await gesture.up();
      await tester.pump();
      expect(_lift(tester), 0);
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, -300),
        3000,
      );
      await tester.pump();
      expect(_lift(tester), 0);
      await tester.pumpAndSettle();
    });
  });

  group('no stretch or glow', () {
    Future<void> overscroll(WidgetTester tester) async {
      _jump(tester, end: true);
      await tester.pump();
      final gesture = await _pull(tester, -96);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(StretchingOverscrollIndicator), findsNothing);
      expect(find.byType(GlowingOverscrollIndicator), findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
    }

    testWidgets('a book page builds neither indicator, before or during '
        'an overscroll', (tester) async {
      await _pump(tester);
      expect(find.byType(StretchingOverscrollIndicator), findsNothing);
      expect(find.byType(GlowingOverscrollIndicator), findsNothing);
      await overscroll(tester);
    });

    testWidgets('the app has the behavior, so any list stops plainly', (
      tester,
    ) async {
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: fakeCollection(),
        ),
      );
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.scrollBehavior, isA<PaperLiftScrollBehavior>());
    });

    testWidgets('a list under the behavior builds none, Material\'s own '
        'builds the stretch', (tester) async {
      Widget list(ScrollBehavior? behavior) => MaterialApp(
        theme: _android,
        scrollBehavior: behavior,
        home: ListView(children: const [SizedBox(height: 2000)]),
      );
      await tester.pumpWidget(list(null));
      expect(find.byType(StretchingOverscrollIndicator), findsOneWidget);
      await tester.pumpWidget(list(const PaperLiftScrollBehavior()));
      expect(find.byType(StretchingOverscrollIndicator), findsNothing);
      expect(find.byType(GlowingOverscrollIndicator), findsNothing);
    });
  });
}
