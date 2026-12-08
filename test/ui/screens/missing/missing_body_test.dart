// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../../helpers/fake_catalog.dart';
import '../../../helpers/fixture_catalog.dart';

CollectionEntry entry(Mark mark) =>
    CollectionEntry(mark: mark, added: DateTime(2026, 12, 1));

Future<CollectionStore> pumpMissing(
  WidgetTester tester, {
  Catalog? catalog,
  CollectionStore? store,
}) async {
  store ??= fakeCollection();
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: catalog ?? fixtureCatalog()),
      collection: store,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(AppRoutes.missing);
  await tester.pumpAndSettle();
  return store;
}

/// The vertical position of a mug name, to check the order of the list.
double top(WidgetTester tester, String name) =>
    tester.getTopLeft(find.text(name)).dy;

Finder heart(String id) => find.byKey(ValueKey('wish-$id'));

void main() {
  testWidgets('shows every mug that is not owned, and the count', (
    tester,
  ) async {
    await pumpMissing(tester);

    for (final name in ['Alpha Mug', 'Beta Mug', 'Gamma Mug', 'Delta Mug']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text(Strings.mugCount(4)), findsOneWidget);
  });

  testWidgets('owned mugs drop out of the list, and come back unmarked', (
    tester,
  ) async {
    final store = await pumpMissing(
      tester,
      store: fakeCollection(entries: {'alpha': entry(Mark.owned)}),
    );
    expect(find.text('Alpha Mug'), findsNothing);
    expect(find.text(Strings.mugCount(3)), findsOneWidget);

    store.mark('beta', Mark.owned);
    await tester.pump();
    expect(find.text('Beta Mug'), findsNothing);
    expect(find.text(Strings.mugCount(2)), findsOneWidget);

    store.unmark('alpha');
    await tester.pump();
    expect(find.text('Alpha Mug'), findsOneWidget);
  });

  testWidgets('a wishlist mug stays in the list', (tester) async {
    await pumpMissing(
      tester,
      store: fakeCollection(entries: {'alpha': entry(Mark.wishlist)}),
    );

    expect(find.text('Alpha Mug'), findsOneWidget);
    expect(find.byTooltip(Strings.wishRemove), findsOneWidget);
  });

  testWidgets('says so when every mug is owned', (tester) async {
    await pumpMissing(
      tester,
      store: fakeCollection(
        entries: {
          for (final m in fixtureCatalog().mugs) m.id: entry(Mark.owned),
        },
      ),
    );

    expect(find.text(Strings.allOwned), findsOneWidget);
  });

  testWidgets('follows the sort setting', (tester) async {
    final store = await pumpMissing(tester);
    expect(top(tester, 'Alpha Mug'), lessThan(top(tester, 'Beta Mug')));
    expect(top(tester, 'Delta Mug'), lessThan(top(tester, 'Gamma Mug')));

    store.updateSettings((s) => s.copyWith(sort: SortOrder.year));
    await tester.pump();
    // Newest first, undated last.
    expect(top(tester, 'Beta Mug'), lessThan(top(tester, 'Delta Mug')));
    expect(top(tester, 'Delta Mug'), lessThan(top(tester, 'Alpha Mug')));
    expect(top(tester, 'Alpha Mug'), lessThan(top(tester, 'Gamma Mug')));
  });

  testWidgets('search filters the list by name', (tester) async {
    await pumpMissing(tester);

    await tester.enterText(find.byKey(const ValueKey('missing-search')), 'ET');
    await tester.pump();
    expect(find.text('Beta Mug'), findsOneWidget);
    expect(find.text('Alpha Mug'), findsNothing);
    expect(find.text(Strings.mugCount(1)), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('missing-search')), 'zzz');
    await tester.pump();
    expect(find.text(Strings.noMatch), findsOneWidget);
    expect(find.text(Strings.mugCount(0)), findsOneWidget);
  });

  testWidgets('filters combine: availability picks one, editions add up', (
    tester,
  ) async {
    await pumpMissing(tester);

    await tester.tap(find.widgetWithText(ChoiceChip, Strings.filterRetired));
    await tester.pump();
    expect(find.text('Beta Mug'), findsOneWidget);
    expect(find.text('Delta Mug'), findsOneWidget);
    expect(find.text('Alpha Mug'), findsNothing);

    await tester.tap(find.widgetWithText(FilterChip, Strings.filterSeasonal));
    await tester.pump();
    expect(find.text('Beta Mug'), findsOneWidget);
    expect(find.text('Delta Mug'), findsNothing);

    await tester.tap(find.widgetWithText(FilterChip, Strings.filterLimited));
    await tester.pump();
    // Retired AND (seasonal OR limited): the limited mug is in shops.
    expect(find.text(Strings.mugCount(1)), findsOneWidget);

    // All is lit only while the availability is All. It leaves the editions on.
    bool lit(String label) => tester
        .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
        .selected;
    expect(lit(Strings.filterAll), isFalse);
    expect(lit(Strings.filterRetired), isTrue);

    await tester.tap(find.widgetWithText(ChoiceChip, Strings.filterAll));
    await tester.pump();
    expect(lit(Strings.filterAll), isTrue);
    expect(lit(Strings.filterRetired), isFalse);
    expect(lit(Strings.filterShops), isFalse);
    // Seasonal OR limited, now in shops too: Beta and Gamma.
    expect(find.text('Beta Mug'), findsOneWidget);
    expect(find.text('Gamma Mug'), findsOneWidget);
    expect(find.text('Alpha Mug'), findsNothing);
    expect(find.text('Delta Mug'), findsNothing);
  });

  testWidgets('an empty filter result names the filters, not the search', (
    tester,
  ) async {
    await pumpMissing(tester);
    await tester.tap(find.widgetWithText(FilterChip, Strings.filterLimited));
    await tester.pump();
    await tester.tap(find.widgetWithText(ChoiceChip, Strings.filterRetired));
    await tester.pump();
    expect(find.text(Strings.mugCount(0)), findsOneWidget);
    expect(find.text(Strings.noMatchFilters), findsOneWidget);
    expect(find.text(Strings.noMatch), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('missing-search')), 'zzz');
    await tester.pump();
    expect(find.text(Strings.noMatch), findsOneWidget);
  });

  testWidgets('the chips sit in two rows that fit 360 dp or scroll alone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    // The test font (Ahem) is much wider than a phone font, so shrink it to
    // about the width a real font has at the default size.
    tester.platformDispatcher.textScaleFactorTestValue = 0.7;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pumpMissing(tester);
    expect(tester.takeException(), isNull);

    Finder chip(String label) => find.widgetWithText(RawChip, label);
    Finder row(String key) => find.byKey(ValueKey(key));
    for (final label in [
      Strings.filterAll,
      Strings.filterShops,
      Strings.filterRetired,
    ]) {
      expect(
        find.descendant(of: row('chips-availability'), matching: chip(label)),
        findsOneWidget,
        reason: label,
      );
    }
    for (final label in [
      Strings.filterSeasonal,
      Strings.filterLimited,
      Strings.filterWishlist,
    ]) {
      expect(
        find.descendant(of: row('chips-edition'), matching: chip(label)),
        findsOneWidget,
        reason: label,
      );
    }
    // Each row is one line: its chips share a top, and row two is below row one.
    double topOf(String label) => tester.getTopLeft(chip(label)).dy;
    expect(topOf(Strings.filterAll), topOf(Strings.filterRetired));
    expect(topOf(Strings.filterSeasonal), topOf(Strings.filterWishlist));
    expect(
      topOf(Strings.filterSeasonal),
      greaterThan(topOf(Strings.filterAll)),
    );

    // Every chip can be reached, by scrolling its own row if need be.
    for (final label in [
      Strings.filterAll,
      Strings.filterShops,
      Strings.filterRetired,
      Strings.filterSeasonal,
      Strings.filterLimited,
      Strings.filterWishlist,
    ]) {
      await tester.ensureVisible(chip(label));
      await tester.pump();
      final rect = tester.getRect(chip(label));
      expect(rect.left, greaterThanOrEqualTo(0), reason: label);
      expect(rect.right, lessThanOrEqualTo(360), reason: label);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Wishlist chip shows only wishlist mugs and ANDs the rest', (
    tester,
  ) async {
    await pumpMissing(
      tester,
      store: fakeCollection(
        entries: {'alpha': entry(Mark.wishlist), 'beta': entry(Mark.wishlist)},
      ),
    );
    Finder wishChip() =>
        find.widgetWithText(FilterChip, Strings.filterWishlist);
    expect(tester.widget<FilterChip>(wishChip()).selected, isFalse);

    await tester.tap(wishChip());
    await tester.pump();
    expect(tester.widget<FilterChip>(wishChip()).selected, isTrue);
    expect(find.text(Strings.mugCount(2)), findsOneWidget);
    expect(find.text('Alpha Mug'), findsOneWidget);
    expect(find.text('Beta Mug'), findsOneWidget);

    // AND with availability: only the retired wishlist mug is left.
    await tester.tap(find.widgetWithText(ChoiceChip, Strings.filterRetired));
    await tester.pump();
    expect(find.text('Beta Mug'), findsOneWidget);
    expect(find.text('Alpha Mug'), findsNothing);

    // Off again: every availability match is back.
    await tester.tap(wishChip());
    await tester.pump();
    expect(find.text('Delta Mug'), findsOneWidget);
  });

  testWidgets('an empty list under the Wishlist chip names the filters', (
    tester,
  ) async {
    await pumpMissing(tester);
    await tester.tap(find.widgetWithText(FilterChip, Strings.filterWishlist));
    await tester.pump();
    expect(find.text(Strings.mugCount(0)), findsOneWidget);
    expect(find.text(Strings.noMatchFilters), findsOneWidget);
    expect(find.text(Strings.noMatch), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('missing-search')), 'zzz');
    await tester.pump();
    expect(find.text(Strings.noMatch), findsOneWidget);
    expect(find.text(Strings.noMatchFilters), findsNothing);
  });

  testWidgets('the heart marks the mug, hops, shows a note, and unmarks', (
    tester,
  ) async {
    final store = await pumpMissing(tester);

    await tester.tap(heart('alpha'));
    await tester.pump();

    expect(store.value.markOf('alpha'), Mark.wishlist);
    expect(find.text(Strings.toastWishlist), findsOneWidget);
    expect(
      tester
          .widget<MarkHop>(
            find.descendant(of: heart('alpha'), matching: find.byType(MarkHop)),
          )
          .active,
      isTrue,
    );
    await tester.pumpAndSettle();
    // The mug is still listed, now with the remove tooltip.
    expect(find.text('Alpha Mug'), findsOneWidget);
    expect(find.byTooltip(Strings.wishRemove), findsOneWidget);

    await tester.tap(heart('alpha'));
    await tester.pumpAndSettle();
    expect(store.value.markOf('alpha'), isNull);
    expect(find.byTooltip(Strings.wishRemove), findsNothing);
  });

  testWidgets('a tap on a row opens the detail of that mug', (tester) async {
    await pumpMissing(tester);

    await tester.tap(find.text('Gamma Mug'));
    await tester.pumpAndSettle();

    expect(find.text(Strings.detailTitle), findsOneWidget);
    expect(find.text(Strings.markOwned), findsOneWidget);
  });

  testWidgets('a long catalog builds only the rows on screen', (tester) async {
    await pumpMissing(tester, catalog: fixtureCatalog(extra: 500));

    final built = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('wish-'),
    );
    expect(built.evaluate().length, lessThan(30));
    expect(find.text(Strings.mugCount(504)), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Extra 0499'),
      2000,
      maxScrolls: 100,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Extra 0499'), findsOneWidget);
  });

  testWidgets('without a catalog it shows the loading line', (tester) async {
    await tester.pumpWidget(
      MukihyllyApp(repository: fakeRepository(), collection: fakeCollection()),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(AppRoutes.missing);
    await tester.pumpAndSettle();

    expect(find.text(Strings.loading), findsOneWidget);
  });

  testWidgets('rows pop up with the page', (tester) async {
    await pumpMissing(tester);

    expect(find.byType(PopUpScope), findsOneWidget);
    expect(find.byType(PopUp), findsWidgets);
  });
}
