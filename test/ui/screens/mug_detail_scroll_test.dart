// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_mug.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

/// The big mug of the Mug page while the page scrolls.
void main() {
  setUpAll(loadBundledFonts);

  CollectionStore owned() => fakeCollection(
    entries: {
      'alpha': CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1)),
    },
  );

  Future<NavigatorState> open(
    WidgetTester tester,
    Size size, {
    String route = AppRoutes.shelf,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 28);
    addTearDown(tester.view.reset);
    final store = owned();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: fixtureCatalog()),
        collection: store,
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator))
      ..pushReplacementNamed(route);
    await tester.pumpAndSettle();
    return navigator;
  }

  Future<void> scrollTo(WidgetTester tester, double offset) async {
    tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .jumpTo(offset);
    await tester.pump();
  }

  final mug = find.byType(MugHero);
  final sign = find.byType(BookHeader);

  testWidgets('with room over it, the mug rises by 0.3 of the scroll', (
    tester,
  ) async {
    await open(tester, const Size(400, 800), route: AppRoutes.mug('alpha'));
    final rest = tester.getRect(mug);
    for (final offset in [40.0, 100.0]) {
      await scrollTo(tester, offset);
      final now = tester.getRect(mug);
      expect(
        rest.bottom - now.bottom,
        closeTo(offset * BookTokens.parallaxMug, 0.5),
      );
      expect(now.size, rest.size);
    }
    await scrollTo(tester, 0);
    expect(tester.getRect(mug), rest);
  });

  for (final size in const [Size(400, 640), Size(320, 640)]) {
    testWidgets('${size.width.toInt()} wide: the mug never goes up into the '
        'title sign', (tester) async {
      await open(tester, size, route: AppRoutes.mug('alpha'));
      final rest = tester.getRect(mug);
      final limit = tester.getRect(sign).bottom;
      for (var offset = 0.0; offset <= 300; offset += 20) {
        await scrollTo(tester, offset);
        final top = tester.getRect(mug).top;
        expect(
          top,
          greaterThanOrEqualTo(rest.top < limit ? rest.top - 0.5 : limit),
          reason: 'scrolled $offset',
        );
      }
    });
  }

  /// Opens the page of a mug with a very long name on a small phone, from the
  /// shelf, so the title sign is taller than the guess the stage starts from.
  Future<NavigatorState> openLongName(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 28);
    addTearDown(tester.view.reset);
    final store = owned();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(
          catalog: Catalog.fromJson({
            'version': 1,
            'mugs': [
              {
                'id': 'alpha',
                'name':
                    'The Lighthouse Keeper and the Long Midsummer Evening '
                    'Boat Ride',
              },
            ],
          }),
        ),
        collection: store,
      ),
    );
    return tester.state<NavigatorState>(find.byType(Navigator))
      ..pushReplacementNamed(AppRoutes.shelf);
  }

  testWidgets('a long name in large text on a small phone: the mug starts '
      'under the title sign', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final navigator = await openLongName(tester);
    navigator.pushReplacementNamed(AppRoutes.mug('alpha'));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(mug).top,
      greaterThanOrEqualTo(tester.getRect(sign).bottom),
    );
  });

  testWidgets('a long name on a small phone: the mug flies in at the size it '
      'lands at', (tester) async {
    final navigator = await openLongName(tester);
    await tester.pumpAndSettle();
    navigator.pushNamed(AppRoutes.mug('alpha'));
    await tester.pump();
    Rect? last;
    while (tester.binding.hasScheduledFrame) {
      await tester.pump(const Duration(milliseconds: 1));
      if (find.byType(MugFlightShuttle).evaluate().isNotEmpty) {
        last = tester.getRect(find.byType(MugFlightShuttle));
      }
    }
    final rest = tester.getRect(mug);
    expect(last, isNotNull);
    expect(last!.width, closeTo(rest.width, 1));
    expect(last.height, closeTo(rest.height, 1));
    expect((last.center - rest.center).distance, lessThan(1));
  });

  testWidgets('reduced motion: the mug stays where it is', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester, const Size(400, 800), route: AppRoutes.mug('alpha'));
    final rest = tester.getRect(mug);
    await scrollTo(tester, 120);
    expect(tester.getRect(mug), rest);
  });

  testWidgets('Back from a scrolled page flies the mug onto the shelf', (
    tester,
  ) async {
    final navigator = await open(tester, const Size(400, 800));
    final shelfMug = find.descendant(of: find.byType(ShelfMug), matching: mug);
    final onShelf = tester.getRect(shelfMug.first);
    navigator.pushNamed(AppRoutes.mug('alpha'));
    await tester.pumpAndSettle();
    await scrollTo(tester, 100);

    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(MugFlightShuttle), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(MugFlightShuttle), findsNothing);
    expect(tester.getRect(shelfMug.first), onShelf);
  });
}
