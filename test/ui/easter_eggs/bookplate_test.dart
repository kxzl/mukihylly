// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';

import '../motion/motion_test_utils.dart';

final _android = AppTheme.light.copyWith(platform: TargetPlatform.android);
final _ios = AppTheme.light.copyWith(platform: TargetPlatform.iOS);

const _line = '12 mugs, kept with care.';

Widget _page({required ThemeData theme, bool reduced = false}) => motionApp(
  theme: theme,
  reduced: reduced,
  home: const BookPage(
    pageKey: 'plate',
    crease: BookCrease.tall,
    header: BookHeader(title: 'Title'),
    bookplate: Bookplate(title: 'Ex libris', line: _line),
    slivers: [SliverToBoxAdapter(child: SizedBox(height: 1500))],
  ),
);

Future<void> _pump(
  WidgetTester tester, {
  required ThemeData theme,
  bool reduced = false,
}) async {
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_page(theme: theme, reduced: reduced));
  await tester.pumpAndSettle();
}

/// Puts the finger down in the middle of the page and drags it [pull] dp
/// down in steps of 20, past the touch slop. Keeps it down.
Future<TestGesture> _drag(WidgetTester tester, double pull) async {
  final gesture = await tester.startGesture(const Offset(200, 500));
  await gesture.moveBy(const Offset(0, 30));
  for (var done = 0.0; done < pull; done += 20) {
    await gesture.moveBy(const Offset(0, 20));
    await tester.pump(const Duration(milliseconds: 16));
  }
  return gesture;
}

bool _shown(WidgetTester tester) => find.text(_line).evaluate().isNotEmpty;

void main() {
  for (final (name, theme) in [('clamping', _android), ('bouncing', _ios)]) {
    group('bookplate, $name physics', () {
      testWidgets('a short pull shows nothing', (tester) async {
        await _pump(tester, theme: theme);
        final gesture = await _drag(tester, 20);
        await tester.pump(const Duration(milliseconds: 300));
        expect(_shown(tester), isFalse);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(_shown(tester), isFalse);
      });

      testWidgets('a long pull at the top slides the plate down; letting go '
          'slides it back', (tester) async {
        await _pump(tester, theme: theme);
        final gesture = await _drag(tester, 400);
        await tester.pump(const Duration(milliseconds: 300));
        expect(_shown(tester), isTrue);
        final plate = tester.getRect(find.byType(Bookplate));
        final header = tester.getRect(find.byType(BookHeader));
        expect(plate.top, greaterThanOrEqualTo(header.bottom - 1));
        expect(
          plate.bottom,
          lessThan(500),
          reason: 'on the wall, not the floor',
        );
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(_shown(tester), isFalse);
      });

      testWidgets('a long pull at the bottom does not show it', (tester) async {
        await _pump(tester, theme: theme);
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pump();
        final gesture = await tester.startGesture(const Offset(200, 500));
        await gesture.moveBy(const Offset(0, -30));
        for (var i = 0; i < 20; i++) {
          await gesture.moveBy(const Offset(0, -20));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pump(const Duration(milliseconds: 300));
        expect(_shown(tester), isFalse);
        await gesture.up();
        await tester.pumpAndSettle();
      });

      testWidgets('scrolling down the page and back does not show it', (
        tester,
      ) async {
        await _pump(tester, theme: theme);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 250));
        await tester.pumpAndSettle();
        expect(_shown(tester), isFalse);
      });

      testWidgets(
        'the plate takes no touch and says nothing to a screen reader',
        (tester) async {
          await _pump(tester, theme: theme);
          final gesture = await _drag(tester, 400);
          await tester.pump(const Duration(milliseconds: 300));
          expect(
            find.ancestor(
              of: find.byType(Bookplate),
              matching: find.byType(IgnorePointer),
            ),
            findsWidgets,
          );
          expect(
            find.ancestor(
              of: find.byType(Bookplate),
              matching: find.byType(ExcludeSemantics),
            ),
            findsWidgets,
          );
          await gesture.up();
          await tester.pumpAndSettle();
        },
      );

      testWidgets('reduced motion: it fades in for 1.5 s and shows again only '
          'after the finger has let go', (tester) async {
        await _pump(tester, theme: theme, reduced: true);
        final gesture = await _drag(tester, 400);
        await tester.pump(const Duration(milliseconds: 200));
        expect(_shown(tester), isTrue);
        // No slide: the plate stands where it stops, fully.
        final at = tester.getTopLeft(find.byType(Bookplate));
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.getTopLeft(find.byType(Bookplate)), at);
        await tester.pump(PullReveal.reducedHold);
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          _shown(tester),
          isFalse,
          reason: 'gone after 1.5 s, finger down',
        );
        await gesture.up();
        await tester.pumpAndSettle();
        final again = await _drag(tester, 400);
        await tester.pump(const Duration(milliseconds: 200));
        expect(_shown(tester), isTrue);
        await again.up();
        await tester.pump(PullReveal.reducedHold);
        await tester.pumpAndSettle();
      });
    });
  }
}
