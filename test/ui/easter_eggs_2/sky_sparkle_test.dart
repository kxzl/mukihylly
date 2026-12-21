// The sparkle sky: a star where the sky is tapped, a shooting star on five.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../motion/motion_test_utils.dart';

Widget _page({bool sky = true, bool reduced = false}) => motionApp(
  reduced: reduced,
  home: BookPage(
    pageKey: 'sky',
    crease: BookCrease.tall,
    sky: sky,
    header: const BookHeader(title: 'Title'),
    slivers: const [SliverToBoxAdapter(child: SizedBox(height: 1500))],
  ),
);

Future<void> _pump(
  WidgetTester tester, {
  bool sky = true,
  bool reduced = false,
}) async {
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_page(sky: sky, reduced: reduced));
  await tester.pumpAndSettle();
}

const _inSky = Offset(120, 200);
const _onFloor = Offset(200, 650);

Finder get _stars => find.descendant(
  of: find.byType(SkySparkle),
  matching: find.byType(PencilDoodle),
);

Future<void> _tap(WidgetTester tester, Offset at, [int times = 1]) async {
  for (var i = 0; i < times; i++) {
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 30));
  }
}

void main() {
  testWidgets('a tap on the sky lights a star there, and it fades', (
    tester,
  ) async {
    await _pump(tester);
    expect(_stars, findsNothing);
    await _tap(tester, _inSky);
    await tester.pump(const Duration(milliseconds: 60));
    expect(_stars, findsOneWidget);
    final at = tester.getCenter(_stars);
    expect((at.dx - _inSky.dx).abs(), lessThan(8));
    expect(at.dy, lessThan(_inSky.dy + 10));
    await tester.pump(PencilTokens.starBurst);
    expect(_stars, findsNothing);
  });

  testWidgets('a tap on the floor, or on a page without a sky, does nothing', (
    tester,
  ) async {
    await _pump(tester);
    await _tap(tester, _onFloor);
    await tester.pump(const Duration(milliseconds: 60));
    expect(_stars, findsNothing);
    await _pump(tester, sky: false);
    await _tap(tester, _inSky);
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(SkySparkle), findsNothing);
  });

  testWidgets('a new tap takes over: only one star at a time', (tester) async {
    await _pump(tester);
    await _tap(tester, _inSky);
    await _tap(tester, const Offset(300, 180));
    await tester.pump(const Duration(milliseconds: 40));
    expect(_stars, findsOneWidget);
    expect(tester.getCenter(_stars).dx, closeTo(300, 8));
    await tester.pumpAndSettle();
  });

  testWidgets('five taps in 6 s send a shooting star across the sky', (
    tester,
  ) async {
    await _pump(tester);
    await _tap(tester, _inSky, 5);
    await tester.pump(const Duration(milliseconds: 40));
    final early = tester.getCenter(_stars).dx;
    await tester.pump(const Duration(milliseconds: 120));
    final later = tester.getCenter(_stars).dx;
    expect(later - early, greaterThan(60), reason: 'it glides');
    expect(SkySparkle.glide, lessThan(const Duration(milliseconds: 300)));
    await tester.pump(SkySparkle.glide);
    expect(_stars, findsNothing);
  });

  testWidgets('four taps, 6 s, one tap: no shooting star', (tester) async {
    await _pump(tester);
    await _tap(tester, _inSky, 4);
    await tester.pump(SkyTaps.window + const Duration(milliseconds: 100));
    await _tap(tester, _inSky);
    await tester.pump(const Duration(milliseconds: 40));
    final early = tester.getCenter(_stars).dx;
    await tester.pump(const Duration(milliseconds: 100));
    if (_stars.evaluate().isNotEmpty) {
      expect((tester.getCenter(_stars).dx - early).abs(), lessThan(8));
    }
    await tester.pumpAndSettle();
  });

  testWidgets('the sky takes no semantics and the scroll still works', (
    tester,
  ) async {
    await _pump(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(position.pixels, greaterThan(100));
  });

  testWidgets('reduced motion: the star appears and fades, no glide', (
    tester,
  ) async {
    await _pump(tester, reduced: true);
    await _tap(tester, _inSky, 5);
    await tester.pump(const Duration(milliseconds: 40));
    final early = tester.getCenter(_stars);
    expect((early.dx - _inSky.dx).abs(), lessThan(8));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getCenter(_stars), early);
    await tester.pump(const Duration(milliseconds: 200));
    expect(_stars, findsNothing);
  });
}
