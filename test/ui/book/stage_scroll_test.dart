// The stage stops where the floor sheet does: no piece lifts off the floor or
// rises out of the picture's frame on a long scroll.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';

import '../../helpers/bundled_fonts.dart';

const _prop = ValueKey('prop');

void main() {
  setUpAll(loadBundledFonts);

  for (final crease in BookCrease.values) {
    testWidgets('the stage of a ${crease.name} page stops with the floor', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: BookPage(
            pageKey: 'p',
            crease: crease,
            header: const SizedBox(height: 80),
            wallProps: const [
              Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(key: _prop, width: 40, height: 40),
              ),
            ],
            slivers: const [SliverToBoxAdapter(child: SizedBox(height: 3000))],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final page = BookPage.of(tester.element(find.byKey(_prop)));
      final rest = tester.getBottomLeft(find.byKey(_prop)).dy;

      tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .jumpTo(1000);
      await tester.pump();

      expect(page.scroll.value, closeTo(rest - page.bandBottom, 0.01));
      expect(page.floorTop, closeTo(page.bandBottom, 0.01));
      expect(
        tester.getBottomLeft(find.byKey(_prop)).dy,
        greaterThanOrEqualTo(page.bandBottom),
      );
    });
  }

  testWidgets('a list that gets shorter than the scroll takes the floor back '
      'with it', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final length = ValueNotifier<double>(3000);
    addTearDown(length.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: BookPage(
          pageKey: 'p',
          crease: BookCrease.low,
          header: const SizedBox(key: _prop, height: 80),
          slivers: [
            SliverToBoxAdapter(
              child: ValueListenableBuilder(
                valueListenable: length,
                builder: (_, height, _) => SizedBox(height: height),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final page = BookPage.of(tester.element(find.byKey(_prop)));
    final rest = page.floorTop;
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    position.jumpTo(60);
    await tester.pump();
    expect(page.floorTop, lessThan(rest));

    length.value = 0;
    await tester.pumpAndSettle();

    expect(position.pixels, lessThan(60));
    expect(page.scroll.value, position.pixels);
    expect(page.floorTop, closeTo(rest - position.pixels, 0.01));
  });
}
