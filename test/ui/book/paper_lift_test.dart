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

Widget _page({bool reduced = false}) => motionApp(
  theme: _android,
  reduced: reduced,
  home: const BookPage(
    pageKey: 'lift',
    crease: BookCrease.tall,
    header: BookHeader(title: 'Title'),
    slivers: [SliverToBoxAdapter(child: SizedBox(height: 1200))],
  ),
);

Future<void> _pump(WidgetTester tester, {bool reduced = false}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_page(reduced: reduced));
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
Future<TestGesture> _pull(WidgetTester tester, double pull) async {
  final gesture = await tester.startGesture(const Offset(200, 400));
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

    testWidgets('the list is skewed with the sheet, and the end stays '
        'reachable', (tester) async {
      await _pump(tester);
      _jump(tester, end: true);
      await tester.pump();
      final gesture = await _pull(tester, -96);
      final skews = tester
          .widgetList<Transform>(
            find.descendant(
              of: find.byType(PaperLiftSkew),
              matching: find.byType(Transform),
            ),
          )
          .first;
      expect(skews.transform.entry(1, 0), isNot(0));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .extentAfter,
        0,
      );
    });

    testWidgets('a fling into the end gives a small kick that settles', (
      tester,
    ) async {
      await _pump(tester);
      _jump(tester, end: true);
      await tester.pump();
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, -300),
        3000,
      );
      await tester.pump();
      expect(_lift(tester), lessThan(0));
      await tester.pump(const Duration(milliseconds: 250));
      expect(_lift(tester), 0);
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
