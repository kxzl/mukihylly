// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';
import 'package:mukihylly/ui/screens/overview/overview_tiles.dart';
import 'package:mukihylly/ui/screens/overview/overview_worth.dart';

import '../../../helpers/fake_catalog.dart';

final _day = DateTime(2026, 12, 1);

Future<CollectionStore> pumpOverview(
  WidgetTester tester, {
  Map<String, CollectionEntry> entries = const {},
  AppSettings settings = const AppSettings(),
  bool withCatalog = true,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final store = fakeCollection(entries: entries, settings: settings);
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: withCatalog ? sampleCatalog() : null),
      collection: store,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushNamed(AppRoutes.overview);
  await tester.pumpAndSettle();
  return store;
}

/// The number on the count line with [label].
String bigOf(WidgetTester tester, String label) {
  final line = find.ancestor(
    of: find.text(label),
    matching: find.byType(PencilPressable),
  );
  final texts = find
      .descendant(of: line.first, matching: find.byType(Text))
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .toList();
  return texts.last!;
}

/// The amount on the worth note.
String worthOf(WidgetTester tester) => tester
    .widget<Text>(
      find.descendant(
        of: find.descendant(
          of: find.byType(OverviewWorth),
          matching: find.byType(FittedBox),
        ),
        matching: find.byType(Text),
      ),
    )
    .data!;

void main() {
  testWidgets('the series heading is a PencilSectionTitle on a non-hanging '
      'tag, not straight on the scene', (tester) async {
    await pumpOverview(tester);
    expect(
      tester
          .widget<PencilSectionTitle>(find.byType(PencilSectionTitle).first)
          .onScene,
      isTrue,
    );
    final tag = find.ancestor(
      of: find.text(Strings.overviewSeries),
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is TagPainter,
      ),
    );
    expect(tag, findsOneWidget);
    expect(
      (tester.widget<CustomPaint>(tag).painter! as TagPainter).hanging,
      isFalse,
    );
    expect(
      find.ancestor(
        of: find.text(Strings.overviewSeries),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.header == true,
        ),
      ),
      findsWidgets,
    );
  });

  testWidgets('the worth and its fine print share one lamp note', (
    tester,
  ) async {
    await pumpOverview(
      tester,
      entries: {
        'vd-1991-lantern': CollectionEntry(
          mark: Mark.owned,
          added: _day,
          value: 50,
        ),
        'vd-1996-footbridge': CollectionEntry(mark: Mark.owned, added: _day),
      },
    );
    final note = find.ancestor(
      of: find.text(Strings.overviewNote),
      matching: find.byType(PencilNote),
    );
    expect(tester.widget<PencilNote>(note).tint, PencilTint.lamp);
    expect(
      find.descendant(of: note, matching: find.text(Strings.overviewWorth)),
      findsOneWidget,
    );
    expect(find.byType(PencilNote), findsOneWidget);
  });

  testWidgets('the fine print is hidden while no owned mug has a value', (
    tester,
  ) async {
    await pumpOverview(tester);
    expect(find.text(Strings.overviewNote), findsNothing);
    expect(find.textContaining('from the rough guide'), findsNothing);
    expect(find.textContaining('with no value'), findsNothing);
  });

  testWidgets('owned mugs with no value at all say nothing either', (
    tester,
  ) async {
    await pumpOverview(
      tester,
      entries: {
        'vd-1991-lantern': CollectionEntry(mark: Mark.owned, added: _day),
      },
    );
    expect(bigOf(tester, Strings.overviewOwned), '1');
    expect(find.text(Strings.overviewNote), findsNothing);
  });

  testWidgets('empty collection: zeros, catalog count, series at 0', (
    tester,
  ) async {
    await pumpOverview(tester);
    final all = sampleCatalog().mugs.length;
    expect(bigOf(tester, Strings.overviewOwned), '0');
    expect(bigOf(tester, Strings.overviewCopies), '0');
    expect(bigOf(tester, Strings.overviewWishlist), '0');
    expect(bigOf(tester, Strings.overviewNotOwned), '$all');
    expect(bigOf(tester, Strings.overviewCatalog), '$all');
    expect(worthOf(tester), Strings.overviewNoWorth);
    expect(find.text(Strings.overviewSeries), findsOneWidget);
    expect(find.text('Valley Days'), findsOneWidget);
    expect(find.text(Strings.overviewSeriesCount(0, 3)), findsWidgets);
  });

  testWidgets('shows real numbers and follows the currency setting', (
    tester,
  ) async {
    final store = await pumpOverview(
      tester,
      entries: {
        'vd-1991-lantern': CollectionEntry(
          mark: Mark.owned,
          added: _day,
          value: 50,
          duplicates: 1,
        ),
        'vd-1996-footbridge': CollectionEntry(mark: Mark.owned, added: _day),
        'sb-2003-tidepool': CollectionEntry(mark: Mark.wishlist, added: _day),
      },
    );
    final all = sampleCatalog().mugs.length;
    expect(bigOf(tester, Strings.overviewOwned), '2');
    expect(bigOf(tester, Strings.overviewCopies), '3');
    expect(bigOf(tester, Strings.overviewWishlist), '1');
    expect(bigOf(tester, Strings.overviewNotOwned), '${all - 2}');
    expect(
      worthOf(tester),
      Strings.overviewAbout(Strings.money(100, DisplayCurrency.eur)),
    );
    expect(find.text(Strings.overviewNoValue(1)), findsOneWidget);
    expect(find.text(Strings.overviewFromGuide(0, 2)), findsOneWidget);
    expect(find.text(Strings.overviewSeriesCount(2, 3)), findsOneWidget);

    store.updateSettings((s) => s.copyWith(currency: DisplayCurrency.nok));
    await tester.pumpAndSettle();
    expect(
      worthOf(tester),
      Strings.overviewAbout(Strings.money(1160, DisplayCurrency.nok)),
    );
  });

  testWidgets(
    'the Wishlist tile counts wishlist mugs apart from Not yet owned',
    (tester) async {
      final store = await pumpOverview(
        tester,
        entries: {
          'sb-2003-tidepool': CollectionEntry(mark: Mark.wishlist, added: _day),
          'sb-2005-lighthouse': CollectionEntry(
            mark: Mark.wishlist,
            added: _day,
          ),
        },
      );
      final all = sampleCatalog().mugs.length;
      expect(bigOf(tester, Strings.overviewWishlist), '2');
      // Wishlist mugs are not owned, so Not yet owned still counts them.
      expect(bigOf(tester, Strings.overviewNotOwned), '$all');

      store.mark('sb-2003-tidepool', Mark.owned);
      await tester.pumpAndSettle();
      expect(bigOf(tester, Strings.overviewWishlist), '1');
      expect(bigOf(tester, Strings.overviewNotOwned), '${all - 1}');
    },
  );

  testWidgets(
    'the total converts each value from the currency it was typed in',
    (tester) async {
      await pumpOverview(
        tester,
        entries: {
          'vd-1991-lantern': CollectionEntry(
            mark: Mark.owned,
            added: _day,
            value: 1160,
            currency: 'NOK',
          ),
          'vd-1996-footbridge': CollectionEntry(
            mark: Mark.owned,
            added: _day,
            value: 50,
          ),
        },
      );
      // 1160 NOK is 100 EUR, plus 50 EUR.
      expect(
        worthOf(tester),
        Strings.overviewAbout(Strings.money(150, DisplayCurrency.eur)),
      );
    },
  );

  testWidgets('updates when a mug is marked', (tester) async {
    final store = await pumpOverview(tester);
    store.mark('sb-2005-lighthouse', Mark.owned);
    await tester.pumpAndSettle();
    expect(bigOf(tester, Strings.overviewOwned), '1');
  });

  testWidgets('without a catalog the numbers still show', (tester) async {
    await pumpOverview(tester, withCatalog: false);
    expect(bigOf(tester, Strings.overviewCatalog), '0');
    expect(find.text(Strings.overviewSeries), findsNothing);
  });

  testWidgets('owned tile opens the shelf', (tester) async {
    await pumpOverview(tester);
    await tester.tap(find.text(Strings.overviewOwned));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text(Strings.emptyShelfTitle), findsOneWidget);
  });

  testWidgets('not yet owned tile opens the Not yet owned tab', (tester) async {
    await pumpOverview(tester);
    // The nav strip has the same words: tap the tile.
    await tester.tap(
      find.descendant(
        of: find.byType(OverviewTiles),
        matching: find.text(Strings.overviewNotOwned),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(
      find.text(Strings.mugCount(sampleCatalog().mugs.length)),
      findsOneWidget,
    );
  });

  testWidgets('the wishlist tile opens Not yet owned with Wishlist on', (
    tester,
  ) async {
    await pumpOverview(
      tester,
      entries: {
        'vd-1991-lantern': CollectionEntry(mark: Mark.wishlist, added: _day),
        'sb-2005-lighthouse': CollectionEntry(mark: Mark.owned, added: _day),
      },
    );
    await tester.tap(find.text(Strings.overviewWishlist));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text(Strings.comingLater), findsNothing);
    expect(
      tester
          .widget<PencilChip>(
            find.widgetWithText(PencilChip, Strings.filterWishlist),
          )
          .selected,
      isTrue,
    );
    expect(find.text('Lantern Valley'), findsOneWidget);
    expect(find.text(Strings.mugCount(1)), findsOneWidget);
  });

  testWidgets('a series plank opens the shelf filtered to that series', (
    tester,
  ) async {
    await pumpOverview(
      tester,
      entries: {
        'vd-1991-lantern': CollectionEntry(mark: Mark.owned, added: _day),
        'sb-2005-lighthouse': CollectionEntry(mark: Mark.owned, added: _day),
      },
    );
    await tester.tap(find.text('Valley Days'));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text(Strings.comingLater), findsNothing);
    expect(find.text(Strings.shelfSeriesFilter('Valley Days')), findsOneWidget);
    expect(find.byKey(const ValueKey('vd-1991-lantern')), findsOneWidget);
    expect(find.byKey(const ValueKey('sb-2005-lighthouse')), findsNothing);

    // The chip clears the filter.
    await tester.tap(find.byKey(const ValueKey('series-filter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('series-filter')), findsNothing);
    expect(find.byKey(const ValueKey('sb-2005-lighthouse')), findsOneWidget);
    expect(find.byKey(const ValueKey('vd-1991-lantern')), findsOneWidget);
  });
}
