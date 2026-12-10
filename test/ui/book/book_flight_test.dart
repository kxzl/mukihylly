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

  testWidgets('a mug flies back to its standing rect on a folded shelf', (
    tester,
  ) async {
    const shelfMug = ValueKey('shelf-mug');
    // Home is a page route of the app's own (it folds under a push).
    await tester.pumpWidget(motionApp(home: const SizedBox()));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          BookTurnRoute<void>(
            builder: (_) => const BookPage(
              pageKey: 'shelf',
              crease: BookCrease.short,
              slivers: [
                SliverToBoxAdapter(
                  child: Center(
                    child: StandUp(
                      depth: BookDepth.floor,
                      child: MugHero(
                        mugId: 'm',
                        spot: MugHeroSpot.list,
                        child: SizedBox(key: shelfMug, width: 80, height: 80),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
    await tester.pumpAndSettle();
    // The Hero's box keeps its rect while its picture is away.
    final shelfHero = find.byType(Hero, skipOffstage: false).first;
    final rest = tester.getRect(shelfHero);
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MugFlightRoute<void>(
            builder: (_) => const BookPage(
              pageKey: 'mug',
              crease: BookCrease.spread,
              slivers: [
                SliverToBoxAdapter(
                  child: MugHero(
                    mugId: 'm',
                    spot: MugHeroSpot.page,
                    child: SizedBox(width: 160, height: 160),
                  ),
                ),
              ],
            ),
          ),
        );
    await tester.pumpAndSettle();
    // Under the spread the shelf lies folded flat.
    final shelf = tester
        .renderObjectList<RenderMotionPoseBox>(
          find.ancestor(
            of: shelfHero,
            matching: find.byType(MotionPoseBox, skipOffstage: false),
          ),
        )
        .first;
    expect(shelf.mode, MotionPoseMode.play);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    // The flight back aims at the rect the mug stands on, not its folded one.
    expect(tester.getRect(shelfHero), rest);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(shelfMug)), rest);
  });
}
