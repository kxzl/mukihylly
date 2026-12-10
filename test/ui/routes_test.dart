// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';

import '../helpers/fake_catalog.dart';

final Finder backButton = find.byTooltip(Strings.back);

/// The hanging sign of a SubPage that carries [title].
Finder signTitle(String title) =>
    find.byWidgetPredicate((w) => w is PencilSignTitle && w.text == title);

Future<void> pumpApp(
  WidgetTester tester, {
  bool withCatalog = true,
  String? error,
  bool tall = false,
}) async {
  if (tall) {
    // Kit cards are taller than the old rows: room for the whole list.
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(
        catalog: withCatalog ? sampleCatalog() : null,
        error: error,
      ),
      collection: fakeCollection(),
    ),
  );
}

NavigatorState navigator(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator));

/// Opens [name] on top of the home screen, as a tap would.
Future<void> open(WidgetTester tester, String name) async {
  unawaitedPush(tester, name);
  await tester.pumpAndSettle();
}

void unawaitedPush(WidgetTester tester, String name) {
  navigator(tester).pushNamed(name);
}

void main() {
  final firstMug = sampleCatalog().mugs.first;

  group('route table', () {
    testWidgets('every route opens with its title and goes back', (
      tester,
    ) async {
      final routes = {
        AppRoutes.settings: Strings.settingsTitle,
        AppRoutes.scenery: Strings.sceneryTitle,
        AppRoutes.thanks: Strings.thanksTitle,
        AppRoutes.about: Strings.aboutTitle,
        AppRoutes.mug(firstMug.id): firstMug.name,
      };
      for (final MapEntry(key: route, value: title) in routes.entries) {
        await pumpApp(tester);
        await open(tester, route);

        expect(signTitle(title), findsOneWidget, reason: route);
        expect(find.text(Strings.emptyShelfTitle), findsNothing, reason: route);

        await tester.tap(backButton);
        await tester.pumpAndSettle();

        expect(find.text(Strings.tabShelf), findsOneWidget, reason: route);
        expect(backButton, findsNothing, reason: route);
      }
    });

    testWidgets('the overview route is the Overview tab of Home', (
      tester,
    ) async {
      await pumpApp(tester);
      await open(tester, AppRoutes.overview);

      expect(find.text(Strings.overviewOwned), findsOneWidget);
      expect(find.byType(HomeScreen), findsWidgets);
      final tabs = tester.widget<BookTabs>(find.byType(BookTabs));
      expect(tabs.selected, HomeTab.overview.index);
    });

    testWidgets('both home tabs open', (tester) async {
      await pumpApp(tester, tall: true);
      expect(find.text(Strings.emptyShelfTitle), findsOneWidget);

      await tester.tap(find.text(Strings.tabMissing));
      await tester.pumpAndSettle();
      expect(find.text(firstMug.name), findsOneWidget);
      expect(find.text(Strings.emptyShelfTitle), findsNothing);

      await tester.tap(find.text(Strings.tabShelf));
      await tester.pumpAndSettle();
      expect(find.text(Strings.emptyShelfTitle), findsOneWidget);
    });

    testWidgets('an unknown name opens the home screen', (tester) async {
      await pumpApp(tester);
      await open(tester, '/nowhere/at/all');

      expect(find.text(Strings.tabShelf), findsOneWidget);
    });

    testWidgets('a mug id with odd characters survives the route name', (
      tester,
    ) async {
      await pumpApp(tester);
      await open(tester, AppRoutes.mug('a b/c'));

      expect(find.text(Strings.mugNotFound), findsOneWidget);
    });

    test('mug route names round trip through the encoder', () {
      expect(AppRoutes.mug('vd-1991-lantern'), '/mug/vd-1991-lantern');
    });

    test('the filter routes carry the series and the wishlist flag', () {
      expect(AppRoutes.missingWishlist, '/missing?wishlist=1');
      final route = AppRoutes.shelfSeries('Fish & Chips 50%');
      expect(Uri.parse(route).path, '/shelf');
      expect(Uri.parse(route).queryParameters['series'], 'Fish & Chips 50%');
    });

    testWidgets('the wishlist route opens Not yet owned with the chip on', (
      tester,
    ) async {
      await pumpApp(tester);
      await open(tester, AppRoutes.missingWishlist);

      final chip = find.widgetWithText(PencilChip, Strings.filterWishlist);
      expect(tester.widget<PencilChip>(chip).selected, isTrue);
      expect(find.text(Strings.noMatchFilters), findsOneWidget);
    });

    testWidgets('the plain missing route has the Wishlist chip off', (
      tester,
    ) async {
      await pumpApp(tester);
      await open(tester, AppRoutes.missing);

      final chip = find.widgetWithText(PencilChip, Strings.filterWishlist);
      expect(tester.widget<PencilChip>(chip).selected, isFalse);
    });

    testWidgets('the shelf route with a series shows the series chip', (
      tester,
    ) async {
      await pumpApp(tester);
      await open(tester, AppRoutes.shelfSeries('Valley Days'));

      expect(
        find.text(Strings.shelfSeriesFilter('Valley Days')),
        findsOneWidget,
      );
      // Nothing is owned: the chip stays and says so.
      expect(find.text(Strings.shelfSeriesEmpty), findsOneWidget);
    });
  });

  group('links from the prototype', () {
    testWidgets('the Overview tab and the Settings sticker open', (
      tester,
    ) async {
      await pumpApp(tester);
      // The strip is the way to Overview: no second button for it.
      expect(find.byTooltip(Strings.navOverview), findsNothing);

      await tester.tap(find.text(Strings.navOverview));
      await tester.pumpAndSettle();
      expect(find.text(Strings.overviewOwned), findsOneWidget);
      expect(backButton, findsNothing);

      await tester.tap(find.byTooltip(Strings.navSettings));
      await tester.pumpAndSettle();
      expect(find.text(Strings.groupLook), findsOneWidget);
      await tester.tap(backButton);
      await tester.pumpAndSettle();
      // Back on Home, on the tab it was left on.
      expect(find.text(Strings.overviewOwned), findsOneWidget);
    });

    testWidgets('empty shelf button goes to Not yet owned', (tester) async {
      await pumpApp(tester, tall: true);

      await tester.tap(find.text(Strings.emptyShelfButton));
      await tester.pumpAndSettle();

      expect(find.text(firstMug.name), findsOneWidget);
    });

    testWidgets('a mug in Not yet owned opens its detail, back returns', (
      tester,
    ) async {
      await pumpApp(tester, tall: true);
      await tester.tap(find.text(Strings.tabMissing));
      await tester.pumpAndSettle();

      await tester.tap(find.text(firstMug.name));
      await tester.pumpAndSettle();

      // The mug's name is on the sign.
      expect(signTitle(firstMug.name), findsOneWidget);
      expect(find.text(Strings.detailYear), findsOneWidget);

      await tester.tap(backButton);
      await tester.pumpAndSettle();

      expect(
        find.text(Strings.mugCount(sampleCatalog().mugs.length)),
        findsOneWidget,
      );
    });

    testWidgets('Settings links open Scenery, Thanks and About, back returns', (
      tester,
    ) async {
      await pumpApp(tester);
      await open(tester, AppRoutes.settings);

      for (final (row, title) in [
        (Strings.sceneryTitle, Strings.sceneryTitle),
        (Strings.thanksTitle, Strings.thanksTitle),
        (Strings.aboutTitle, Strings.aboutTitle),
      ]) {
        await tester.scrollUntilVisible(find.text(row), 200);
        await tester.ensureVisible(find.text(row));
        await tester.pumpAndSettle();
        await tester.tap(find.text(row));
        await tester.pumpAndSettle();
        expect(signTitle(title), findsOneWidget, reason: row);

        await tester.tap(backButton);
        await tester.pumpAndSettle();
        expect(find.text(Strings.settingsTitle), findsOneWidget, reason: row);
      }
    });

    testWidgets('Thanks with no store says so, without a dead button', (
      tester,
    ) async {
      await pumpApp(tester);
      await open(tester, AppRoutes.thanks);

      expect(find.text(Strings.tipsUnavailable), findsOneWidget);
      expect(find.text(Strings.tipSmall), findsNothing);
      expect(find.text(Strings.comingLater), findsNothing);
    });

    testWidgets('the scenery screen lists the scenes', (tester) async {
      await pumpApp(tester);
      await open(tester, AppRoutes.scenery);

      expect(find.text(Strings.sceneryPlateRandomTitle), findsOneWidget);
      expect(find.text(Strings.comingLater), findsNothing);
    });
  });

  group('mug detail', () {
    testWidgets('an id that is not in the catalog says so', (tester) async {
      await pumpApp(tester);
      await open(tester, AppRoutes.mug('no-such-mug'));

      expect(find.text(Strings.mugNotFound), findsOneWidget);
    });

    testWidgets('without a catalog it shows the loading line', (tester) async {
      await pumpApp(tester, withCatalog: false);
      await open(tester, AppRoutes.mug(firstMug.id));

      expect(find.text(Strings.loading), findsOneWidget);
    });

    testWidgets('without a catalog it shows the load error', (tester) async {
      await pumpApp(
        tester,
        withCatalog: false,
        error: Strings.catalogLoadFailed,
      );
      await tester.tap(find.text(Strings.tabMissing));
      await tester.pumpAndSettle();

      expect(find.text(Strings.catalogLoadFailed), findsOneWidget);
    });
  });

  testWidgets('back on a screen with nothing below goes home', (tester) async {
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: fakeCollection(),
      ),
    );
    navigator(tester).pushReplacementNamed(AppRoutes.about);
    await tester.pumpAndSettle();
    expect(navigator(tester).canPop(), isFalse);

    await tester.tap(backButton);
    await tester.pumpAndSettle();

    expect(find.text(Strings.tabShelf), findsOneWidget);
  });
}
