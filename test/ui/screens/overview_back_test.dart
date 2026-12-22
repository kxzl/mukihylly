// Back after a shortcut on the Overview returns to the Overview.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/missing/missing_body.dart';
import 'package:mukihylly/ui/screens/overview/overview_tiles.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_view.dart';

import '../../helpers/fake_catalog.dart';
import 'home_screen_test.dart' show pumpHome, selectedTab, tabLabel;

void main() {
  Future<void> open(WidgetTester tester) => pumpHome(
    tester,
    AppRoutes.overview,
    height: 2400,
    collection: fakeCollection(
      entries: {
        'vd-1998-kettle': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026),
        ),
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

  testWidgets('a series row: the shelf of that series, Back to Overview, and '
      'again', (tester) async {
    await open(tester);
    final row = find.byType(SeriesRow).first;
    final series = tester.widget<SeriesRow>(row).progress.name;
    for (var i = 0; i < 2; i++) {
      await tap(tester, row);
      expect(selectedTab(tester), 0);
      expect(find.byType(ShelfView), findsOneWidget);
      expect(tester.widget<ShelfView>(find.byType(ShelfView)).series, series);
      expect(find.byKey(const ValueKey('series-filter')), findsOneWidget);
      await back(tester);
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

  testWidgets('a tab tap ends the way back to Overview', (tester) async {
    await open(tester);
    await tap(tester, find.byType(SeriesRow).first);
    await tester.tap(tabLabel(Strings.tabMissing));
    await tester.pumpAndSettle();
    await back(tester);
    expect(selectedTab(tester), 0, reason: 'the opening tab');
    expect(find.byType(BookTabs), findsOneWidget);
  });
}
