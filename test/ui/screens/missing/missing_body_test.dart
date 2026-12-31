// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/find_screen.dart';
import 'package:mukihylly/ui/screens/missing/dotted_rule.dart';
import 'package:mukihylly/ui/screens/missing/missing_body.dart';
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';

import '../../../helpers/fake_catalog.dart';
import '../../../helpers/fixture_catalog.dart';

CollectionEntry entry(Mark mark) =>
    CollectionEntry(mark: mark, added: DateTime(2026, 12, 1));

Future<CollectionStore> pumpMissing(
  WidgetTester tester, {
  Catalog? catalog,
  CollectionStore? store,
  bool tall = true,
}) async {
  if (tall) {
    // Kit cards are taller than the old rows: room for all four of them.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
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

/// The row of the mug named [name]: the one button that holds its words.
Finder rowOf(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(PencilPressable));

Future<void> openShowOnly(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('show-only')));
  await tester.pumpAndSettle();
}

/// Taps the chip [label] of the open filter list.
Future<void> choose(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(PencilChip, label).last);
  await tester.pumpAndSettle();
}

bool lit(WidgetTester tester, String label) => tester
    .widget<PencilChip>(find.widgetWithText(PencilChip, label).last)
    .selected;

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
    expect(
      find.bySemanticsLabel(Strings.wishRemoveFor('Alpha Mug')),
      findsOneWidget,
    );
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

  testWidgets('the search of this page is Find a mug', (tester) async {
    await pumpMissing(tester);

    expect(find.byType(EditableText), findsNothing);
    await tester.tap(find.byKey(const ValueKey('missing-find')));
    await tester.pumpAndSettle();
    expect(find.byType(FindScreen), findsOneWidget);
  });

  testWidgets('filters combine: availability picks one, editions add up', (
    tester,
  ) async {
    await pumpMissing(tester);

    await openShowOnly(tester);
    await choose(tester, Strings.filterRetired);
    expect(find.text(Strings.mugCount(2)), findsOneWidget);
    await choose(tester, Strings.filterSeasonal);
    expect(find.text(Strings.mugCount(1)), findsOneWidget);
    await choose(tester, Strings.filterLimited);
    // Retired AND (seasonal OR limited): the limited mug is in shops.
    expect(find.text(Strings.mugCount(1)), findsOneWidget);
    expect(lit(tester, Strings.filterAll), isFalse);

    // All is everything again: it takes the editions off too.
    await choose(tester, Strings.filterAll);
    expect(lit(tester, Strings.filterAll), isTrue);
    expect(lit(tester, Strings.filterSeasonal), isFalse);
    expect(find.text(Strings.mugCount(4)), findsOneWidget);

    await choose(tester, Strings.filterSeasonal);
    expect(lit(tester, Strings.filterAll), isFalse);
    await tester.tap(find.text(Strings.showOnlyDone));
    await tester.pumpAndSettle();
    // The choice is readable with the list closed.
    expect(
      find.text(Strings.showOnlyChosen(Strings.filterSeasonal)),
      findsOneWidget,
    );
  });

  testWidgets('In shops now lists only the mugs in stock', (tester) async {
    await pumpMissing(
      tester,
      catalog: Catalog.fromJson({
        'version': 1,
        'mugs': [
          {'id': 'stock', 'name': 'Stock Mug', 'shop': 'in_stock'},
          {'id': 'sold', 'name': 'Sold Mug', 'shop': 'sold_out'},
          {'id': 'soon', 'name': 'Soon Mug', 'shop': 'coming_soon'},
          {'id': 'unknown', 'name': 'Unknown Mug'},
          {'id': 'old', 'name': 'Old Mug', 'retired': 2008},
        ],
      }),
    );
    expect(find.text(Strings.mugCount(5)), findsOneWidget);

    await openShowOnly(tester);
    await choose(tester, Strings.filterShops);
    await tester.tap(find.text(Strings.showOnlyDone));
    await tester.pumpAndSettle();
    expect(find.text(Strings.mugCount(1)), findsOneWidget);
    expect(find.text('Stock Mug'), findsOneWidget);
  });

  testWidgets('a catalog with no shop facts does not offer In shops now', (
    tester,
  ) async {
    await pumpMissing(
      tester,
      catalog: Catalog.fromJson({
        'version': 1,
        'mugs': [
          {'id': 'unknown', 'name': 'Unknown Mug'},
          {'id': 'old', 'name': 'Old Mug', 'retired': 2008},
        ],
      }),
    );
    await openShowOnly(tester);
    expect(find.text(Strings.filterShops), findsNothing);
    expect(find.text(Strings.filterRetired), findsOneWidget);
  });

  testWidgets('an empty filter result says so and offers all mugs', (
    tester,
  ) async {
    await pumpMissing(tester);
    await openShowOnly(tester);
    await choose(tester, Strings.filterLimited);
    await choose(tester, Strings.filterRetired);
    await tester.tap(find.text(Strings.showOnlyDone));
    await tester.pumpAndSettle();
    expect(find.text(Strings.mugCount(0)), findsOneWidget);
    expect(find.text(Strings.noMatchFilters), findsOneWidget);

    await tester.tap(find.text(Strings.showAll));
    await tester.pumpAndSettle();
    expect(find.text(Strings.mugCount(4)), findsOneWidget);
  });

  testWidgets('large text: one filter button, the wishlist behind it', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pumpMissing(tester);

    expect(find.byType(PencilChip), findsNothing);
    await openShowOnly(tester);
    await choose(tester, Strings.filterWishlist);
    await tester.tap(find.text(Strings.showOnlyDone));
    await tester.pumpAndSettle();
    expect(
      find.text(Strings.showOnlyChosen(Strings.filterWishlist)),
      findsOneWidget,
    );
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
        find.widgetWithText(PencilChip, Strings.filterWishlist);
    expect(tester.widget<PencilChip>(wishChip()).selected, isFalse);

    await tester.tap(wishChip());
    await tester.pump();
    expect(tester.widget<PencilChip>(wishChip()).selected, isTrue);
    expect(find.text(Strings.mugCount(2)), findsOneWidget);
    expect(find.text('Alpha Mug'), findsOneWidget);
    expect(find.text('Beta Mug'), findsOneWidget);

    // AND with availability: only the retired wishlist mug is left.
    await openShowOnly(tester);
    await choose(tester, Strings.filterRetired);
    await tester.tap(find.text(Strings.showOnlyDone));
    await tester.pumpAndSettle();
    expect(find.text('Beta Mug'), findsOneWidget);
    expect(find.text('Alpha Mug'), findsNothing);

    // Off again: every availability match is back.
    await tester.tap(wishChip());
    await tester.pump();
    expect(find.text('Delta Mug'), findsOneWidget);
  });

  testWidgets('the Wishlist chip with nothing wished says it is empty', (
    tester,
  ) async {
    await pumpMissing(tester);
    await tester.tap(find.widgetWithText(PencilChip, Strings.filterWishlist));
    await tester.pump();
    expect(find.text(Strings.mugCount(0)), findsOneWidget);
    expect(find.text(Strings.wishlistEmpty), findsOneWidget);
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
    expect(
      find.bySemanticsLabel(Strings.wishRemoveFor('Alpha Mug')),
      findsOneWidget,
    );

    await tester.tap(heart('alpha'));
    await tester.pumpAndSettle();
    expect(store.value.markOf('alpha'), isNull);
    expect(
      find.bySemanticsLabel(Strings.wishRemoveFor('Alpha Mug')),
      findsNothing,
    );
  });

  testWidgets('every row is printed on the page with the heart disc beside '
      'it', (tester) async {
    await pumpMissing(tester);

    final body = find.byType(MissingBody);
    // One dotted rule closes each row; no card is left on the list.
    expect(find.byType(DottedRule), findsNWidgets(4));
    expect(
      find.descendant(of: body, matching: find.byType(PencilCard)),
      findsNothing,
    );
    expect(
      find.descendant(of: body, matching: find.byType(PencilStickerButton)),
      findsNWidgets(4),
    );
    // A button inside the row button cannot be reached on its own: the
    // heart is beside it.
    expect(
      find.descendant(
        of: rowOf('Alpha Mug'),
        matching: find.byType(PencilStickerButton),
      ),
      findsNothing,
    );
    // "Find a mug" and the filters are kit pieces; the count is text.
    expect(
      find.descendant(of: body, matching: find.byType(PencilButton)),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: body, matching: find.byType(PencilChip)),
      findsOneWidget,
    );
    expect(find.text(Strings.mugCount(4)), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text(Strings.mugCount(4)),
        matching: find.byType(PencilTag),
      ),
      findsNothing,
    );
    // The mug and the heart stand up with the page; the words do not.
    // (The wall and the scene strips stand too; these are the floor's.)
    expect(
      find.byWidgetPredicate((w) => w is StandUp && w.depth == BookDepth.floor),
      findsNWidgets(8),
    );
    expect(
      find.descendant(
        of: find.byType(StandUp),
        matching: find.text('Alpha Mug'),
      ),
      findsNothing,
    );
    // No Material chip, field or flat plate is left.
    expect(
      find.descendant(of: body, matching: find.byType(RawChip)),
      findsNothing,
    );
  });

  testWidgets('a row shows the die-cut mug, an 18 dp name and no shop status', (
    tester,
  ) async {
    await pumpMissing(tester);

    final row = rowOf('Alpha Mug');
    final mug = find.descendant(of: row, matching: find.byType(PencilMug));
    expect(mug, findsOneWidget);
    expect(tester.getSize(mug).shortestSide, lessThanOrEqualTo(72));

    final name = tester.widget<Text>(
      find.descendant(of: row, matching: find.text('Alpha Mug')),
    );
    expect(name.style?.fontSize, AppTextSizes.button);
    expect(name.style?.fontWeight, FontWeight.w700);

    // The meta line is quiet text (decision L): no tag, no bordered box in
    // the row, so a row has nothing that looks like a button besides the
    // heart.
    expect(
      find.descendant(of: row, matching: find.byType(PencilTag)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: row,
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).border != null,
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('the meta line holds year, series, retired and edition', (
    tester,
  ) async {
    await pumpMissing(tester);
    final line = tester.widget<Text>(
      find.descendant(
        of: rowOf('Beta Mug'),
        matching: find.textContaining(Strings.retiredIn(2015)),
      ),
    );
    expect(line.data, contains(' \u00b7 '));
    expect(line.style?.fontSize, lessThan(18));
  });

  testWidgets('a mug of a later year says when it is coming', (tester) async {
    final semantics = tester.ensureSemantics();
    final catalog = Catalog.fromJson({
      'schema': 1,
      'series': <Object>[],
      'mugs': [
        {'id': 'next', 'name': 'Next Mug', 'year': 2031},
        {'id': 'now', 'name': 'Now Mug', 'year': 2030},
        {'id': 'old', 'name': 'Old Mug', 'year': 2029},
        {'id': 'none', 'name': 'Undated Mug'},
        {'id': 'gone', 'name': 'Gone Mug', 'year': 2032, 'retired': 2033},
      ],
    });
    await pumpMissing(
      tester,
      catalog: catalog,
      store: fakeCollection(now: () => DateTime(2030, 12, 31)),
    );

    Finder inRow(String name, String text) =>
        find.descendant(of: rowOf(name), matching: find.text(text));

    expect(inRow('Next Mug', Strings.comingIn(2031)), findsOneWidget);
    expect(
      find.bySemanticsLabel('Next Mug, ${Strings.comingIn(2031)}'),
      findsOneWidget,
    );
    expect(inRow('Now Mug', '2030'), findsOneWidget);
    expect(inRow('Old Mug', '2029'), findsOneWidget);
    expect(inRow('Undated Mug', ''), findsOneWidget);
    expect(
      inRow('Gone Mug', '2032 \u00b7 ${Strings.retiredIn(2033)}'),
      findsOneWidget,
    );
    expect(find.textContaining(Strings.comingIn(2032)), findsNothing);
    semantics.dispose();
  });

  testWidgets('the Wishlist chip shows a heart that fills when it is on', (
    tester,
  ) async {
    await pumpMissing(tester);

    PencilChip chip() => tester.widget<PencilChip>(
      find.widgetWithText(PencilChip, Strings.filterWishlist),
    );
    expect(chip().glyph, PencilGlyph.wishlistOutline);
    await tester.tap(find.text(Strings.filterWishlist));
    await tester.pumpAndSettle();
    expect(chip().selected, isTrue);
    expect(chip().glyph, PencilGlyph.wishlistFilled);
  });

  testWidgets('there is no standing doodle, by day or at night', (
    tester,
  ) async {
    await pumpMissing(tester);
    expect(find.byType(PencilDoodle), findsNothing);
    await tester.pumpWidget(const SizedBox());

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pumpMissing(
      tester,
      store: fakeCollection(
        settings: const AppSettings(theme: ThemeSetting.dark),
      ),
    );
    expect(find.byType(PencilDoodle), findsNothing);
  });

  testWidgets('the filters start at the left edge, like the tabs', (
    tester,
  ) async {
    // A phone: on a tablet the column stands in the middle.
    tester.view
      ..physicalSize = const Size(412, 915)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpMissing(tester, tall: false);

    final button = find.byKey(const ValueKey('show-only'));
    expect(tester.getTopLeft(button).dx, lessThan(24));
  });

  testWidgets('a dotted rule runs between the rows, with room round it', (
    tester,
  ) async {
    await pumpMissing(tester);

    final rule = tester.getRect(find.byType(DottedRule).first);
    final next = tester.getRect(find.text('Beta Mug'));
    final name = tester.getRect(find.text('Alpha Mug'));
    expect(rule.top, greaterThan(name.bottom));
    expect(next.top - rule.bottom, greaterThanOrEqualTo(6));
    expect(rule.width, greaterThan(300));
  });

  testWidgets('a row is one labelled button and a long press opens the menu', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpMissing(tester);

    final node = tester.getSemantics(
      find.bySemanticsLabel(RegExp('Alpha Mug')).first,
    );
    expect(node.label, contains('Alpha Mug'));
    expect(node.flagsCollection.isButton, isTrue);
    expect(
      node.getSemanticsData().customSemanticsActionIds,
      isNotEmpty,
      reason: 'the quick menu is reachable without a long press',
    );

    await tester.longPress(find.text('Alpha Mug'));
    await tester.pumpAndSettle();
    expect(find.text(Strings.menuMarkOwned), findsOneWidget);
    handle.dispose();
  });

  testWidgets('long Norwegian text at scale 2 does not overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pumpMissing(
      tester,
      tall: false,
      store: fakeCollection(settings: const AppSettings(language: 'nb')),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(DottedRule), findsWidgets);
    // The meta lines wrap inside their rows and stay on the screen.
    final screen = tester.getRect(find.byType(Scaffold).first);
    final rules = find.byType(DottedRule);
    for (var i = 0; i < rules.evaluate().length; i++) {
      final rect = tester.getRect(rules.at(i));
      expect(rect.left, greaterThanOrEqualTo(screen.left - 4));
      expect(rect.right, lessThanOrEqualTo(screen.right + 4));
    }
  });

  testWidgets('a tap on a row opens the detail of that mug', (tester) async {
    await pumpMissing(tester);

    await tester.tap(find.text('Gamma Mug'));
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (w) => w is PencilSignTitle && w.text == 'Gamma Mug',
      ),
      findsOneWidget,
    );
    expect(find.text(Strings.iHaveMug), findsOneWidget);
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
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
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
    // Printed flat on the page, not on a card.
    expect(find.byType(PencilCard), findsNothing);
  });

  testWidgets('rows stand up with the page', (tester) async {
    await pumpMissing(tester);

    // The rows' pieces stand on the floor; the wall and the strips are
    // the page's own.
    final rows = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(StandUp),
    );
    final pieces = tester.widgetList<StandUp>(rows);
    expect(pieces, isNotEmpty);
    for (final piece in pieces) {
      expect(piece.depth, BookDepth.floor);
    }
  });

  group('placeholder look by series and place (decision P)', () {
    Catalog sameSeries() => Catalog.fromJson({
      'version': 1,
      'mugs': [
        for (final n in ['a', 'b', 'c', 'd'])
          {'id': n, 'name': 'Mug $n', 'series': 'Brook'},
        {'id': 'e', 'name': 'Mug e', 'series': 'Acorn'},
      ],
    });

    List<PencilMug> drawn(WidgetTester tester) =>
        tester.widgetList<PencilMug>(find.byType(PencilMug)).toList();

    testWidgets('rows of one series share a colour and differ by pattern', (
      tester,
    ) async {
      final catalog = sameSeries();
      await pumpMissing(tester, catalog: catalog);
      final colors = MugPicture.placeholderColors(PencilStyle.light.colors);
      final brookColor = colors[MugPicture.seriesSlot(catalog.mugs.first)];
      final brook = [
        for (final m in drawn(tester))
          if (m.color == brookColor) m,
      ];
      expect(brook, hasLength(4));
      for (var i = 1; i < brook.length; i++) {
        expect(brook[i].pattern, isNot(brook[i - 1].pattern), reason: '$i');
      }
    });
  });

  group('star burst (decision N)', () {
    final stars = find.byKey(const ValueKey('pencil-star-burst'));

    testWidgets('a tap that fills the heart plays the stars; filling it '
        'from elsewhere or emptying it does not', (tester) async {
      final store = await pumpMissing(tester);
      expect(stars, findsNothing, reason: 'none at rest');

      final button = find.descendant(
        of: heart('alpha'),
        matching: find.byType(PencilStickerButton),
      );
      await tester.tap(button);
      await tester.pump();
      await tester.pump();
      expect(store.value.markOf('alpha'), Mark.wishlist);
      expect(stars, findsOneWidget);
      await tester.pumpAndSettle();
      expect(stars, findsNothing, reason: 'one-shot');

      // Emptying: no stars.
      await tester.tap(button);
      await tester.pump();
      await tester.pump();
      expect(stars, findsNothing);
      await tester.pumpAndSettle();

      // A fill that is not a tap on the heart (a menu, a sync): no stars.
      store.mark('beta', Mark.wishlist);
      await tester.pump();
      await tester.pump();
      expect(stars, findsNothing);
      await tester.pumpAndSettle();
    });
  });

  testWidgets('a row opens the detail with the same colour, pattern and '
      'shape (decision P)', (tester) async {
    final catalog = Catalog.fromJson({
      'version': 1,
      'mugs': [
        for (final n in ['a', 'b', 'c'])
          {'id': n, 'name': 'Mug $n', 'series': 'Brook'},
      ],
    });
    await pumpMissing(tester, catalog: catalog);
    final inList = tester.widget<PencilMug>(
      find.descendant(of: rowOf('Mug b'), matching: find.byType(PencilMug)),
    );

    await tester.tap(find.text('Mug b'));
    await tester.pumpAndSettle();

    final onDetail = tester.widget<PencilMug>(
      find.descendant(
        of: find.byType(MugDetailScreen),
        matching: find.byType(PencilMug),
      ),
    );
    expect(onDetail.color, inList.color);
    expect(onDetail.pattern, inList.pattern);
    expect(onDetail.shape, inList.shape);
  });

  group('the rows are printed on the page', () {
    Catalog catalog() => Catalog.fromJson({
      'version': 1,
      'mugs': [
        for (final n in ['a', 'b', 'c', 'd'])
          {'id': n, 'name': 'Mug $n', 'series': 'Brook'},
      ],
    });

    testWidgets('every row starts at the same left edge, with its mug left '
        'of its words', (tester) async {
      await pumpMissing(tester, catalog: catalog());
      final lefts = [
        for (final n in ['a', 'b', 'c', 'd'])
          tester.getTopLeft(find.text('Mug $n')).dx,
      ];
      for (final left in lefts) {
        expect(left, closeTo(lefts.first, 0.01));
      }
      final mug = tester.getRect(
        find.descendant(of: rowOf('Mug a'), matching: find.byType(MugPicture)),
      );
      expect(mug.right, lessThanOrEqualTo(lefts.first));
      // The heart stays inside the page at the right.
      expect(
        tester.getRect(find.byKey(const ValueKey('wish-a'))).right,
        lessThanOrEqualTo(360 + 440),
      );
    });

    testWidgets('at text scale 2.0 nothing overflows and the heart is a '
        'whole tap target', (tester) async {
      tester.view.physicalSize = const Size(360, 1600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await pumpMissing(tester, tall: false, catalog: catalog());
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.text('Mug a')).right, lessThanOrEqualTo(360));
      expect(
        tester.getSize(find.byKey(const ValueKey('wish-a'))).width,
        greaterThanOrEqualTo(AppSizes.tap),
      );
    });
  });
}
