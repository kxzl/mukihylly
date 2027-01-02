// Back after a shortcut on the Overview returns to the Overview.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/missing/missing_body.dart';
import 'package:mukihylly/ui/screens/missing/missing_chips.dart';
import 'package:mukihylly/ui/screens/missing/missing_filters.dart';
import 'package:mukihylly/ui/screens/overview/overview_tiles.dart';
import 'package:mukihylly/ui/screens/series_screen.dart';

import '../../helpers/fake_catalog.dart';
import 'home_screen_test.dart' show pumpHome, selectedTab, tabLabel;

void main() {
  Future<void> open(WidgetTester tester) => pumpHome(
    tester,
    AppRoutes.overview,
    height: 2400,
    collection: fakeCollection(
      // One mug of every series.
      entries: {
        for (final mug in {
          for (final mug in sampleCatalog().mugs) mug.series: mug,
        }.values)
          mug.id: CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
      },
    ),
  );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('a series row: the page of that series, Back to Overview, and '
      'again', (tester) async {
    await open(tester);
    final row = find.byType(SeriesRow).first;
    final series = tester.widget<SeriesRow>(row).progress.name;
    for (var i = 0; i < 2; i++) {
      await tap(tester, row);
      final page = tester.widget<SeriesScreen>(find.byType(SeriesScreen));
      expect(page.series, series);
      await back(tester);
      expect(find.byType(SeriesScreen), findsNothing);
      expect(selectedTab(tester), 2);
      expect(find.byType(OverviewTiles), findsOneWidget);
    }
  });

  testWidgets('the wishlist tile: the wishlist, Back to Overview', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, find.text(Strings.overviewWishlist));
    expect(selectedTab(tester), 1);
    expect(
      tester.widget<MissingBody>(find.byType(MissingBody)).wishlistOnly,
      isTrue,
    );
    await back(tester);
    expect(selectedTab(tester), 2);
  });

  testWidgets('the Missing line after the wishlist line, with a tab tap '
      'between, opens the whole list', (tester) async {
    await open(tester);
    await tap(tester, find.text(Strings.overviewWishlist));
    await tap(tester, tabLabel(Strings.navOverview));
    await tap(
      tester,
      find.descendant(
        of: find.byType(OverviewTiles),
        matching: find.text(Strings.overviewNotOwned),
      ),
    );
    expect(selectedTab(tester), 1);
    expect(
      tester
          .widget<MissingFilterChips>(find.byType(MissingFilterChips))
          .filters
          .wishlistOnly,
      isFalse,
    );
  });

  testWidgets('two fingers on two series rows: Back still works', (
    tester,
  ) async {
    await open(tester);
    final rows = find.byType(SeriesRow);
    final first = await tester.startGesture(
      tester.getCenter(rows.at(0)),
      pointer: 1,
    );
    final second = await tester.startGesture(
      tester.getCenter(rows.at(1)),
      pointer: 2,
    );
    await tester.pump(const Duration(milliseconds: 50));
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    // One page, not two on top of each other.
    expect(find.byType(SeriesScreen, skipOffstage: false), findsOneWidget);
    await back(tester);
    expect(selectedTab(tester), 2);
    await back(tester);
    expect(selectedTab(tester), 0, reason: 'the opening tab');
  });

  testWidgets('Back takes the wishlist filter the shortcut set, and keeps '
      'one set by hand', (tester) async {
    await open(tester);
    await tap(tester, find.text(Strings.overviewWishlist));
    await tap(tester, find.byKey(const ValueKey('show-only')));
    await tap(tester, find.text(Strings.filterRetired));
    await tap(tester, find.text(Strings.showOnlyDone));
    await back(tester);
    await tap(tester, tabLabel(Strings.tabMissing));
    final chips = tester.widget<MissingFilterChips>(
      find.byType(MissingFilterChips),
    );
    expect(chips.filters.wishlistOnly, isFalse);
    expect(chips.filters.availability, Availability.retired);
  });

  testWidgets('a tab tap ends the way back to Overview', (tester) async {
    await open(tester);
    await tap(tester, find.text(Strings.overviewWishlist));
    await tester.tap(tabLabel(Strings.tabShelf));
    await tester.pumpAndSettle();
    await tester.tap(tabLabel(Strings.tabMissing));
    await tester.pumpAndSettle();
    await back(tester);
    expect(selectedTab(tester), 0, reason: 'the opening tab');
    expect(find.byType(BookTabs), findsOneWidget);
  });
}
