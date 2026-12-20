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
import 'package:mukihylly/ui/screens/missing/dotted_rule.dart';
import 'package:mukihylly/ui/screens/missing/missing_body.dart';
import 'package:mukihylly/ui/screens/missing/missing_chips.dart';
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
    expect(find.bySemanticsLabel(Strings.wishRemove), findsOneWidget);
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

    await tester.tap(find.widgetWithText(PencilChip, Strings.filterRetired));
    await tester.pump();
    expect(find.text('Beta Mug'), findsOneWidget);
    expect(find.text('Delta Mug'), findsOneWidget);
    expect(find.text('Alpha Mug'), findsNothing);

    await tester.tap(find.widgetWithText(PencilChip, Strings.filterSeasonal));
    await tester.pump();
    expect(find.text('Beta Mug'), findsOneWidget);
    expect(find.text('Delta Mug'), findsNothing);

    await tester.tap(find.widgetWithText(PencilChip, Strings.filterLimited));
    await tester.pump();
    // Retired AND (seasonal OR limited): the limited mug is in shops.
    expect(find.text(Strings.mugCount(1)), findsOneWidget);

    // All is lit only while the availability is All. It leaves the editions on.
    bool lit(String label) => tester
        .widget<PencilChip>(find.widgetWithText(PencilChip, label))
        .selected;
    expect(lit(Strings.filterAll), isFalse);
    expect(lit(Strings.filterRetired), isTrue);

    await tester.tap(find.widgetWithText(PencilChip, Strings.filterAll));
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
    await tester.tap(find.widgetWithText(PencilChip, Strings.filterLimited));
    await tester.pump();
    await tester.tap(find.widgetWithText(PencilChip, Strings.filterRetired));
    await tester.pump();
    expect(find.text(Strings.mugCount(0)), findsOneWidget);
    expect(find.text(Strings.noMatchFilters), findsOneWidget);
    expect(find.text(Strings.noMatch), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('missing-search')), 'zzz');
    await tester.pump();
    expect(find.text(Strings.noMatch), findsOneWidget);
  });

  testWidgets('the chip groups wrap and never scroll sideways', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    // The test font (Ahem) is much wider than a phone font, so shrink it to
    // about the width a real font has at the default size.
    tester.platformDispatcher.textScaleFactorTestValue = 0.7;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pumpMissing(tester, tall: false);
    expect(tester.takeException(), isNull);

    Finder chip(String label) => find.widgetWithText(PencilChip, label);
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
    // The edition group starts below the availability group.
    double topOf(String label) => tester.getTopLeft(chip(label)).dy;
    expect(
      topOf(Strings.filterSeasonal),
      greaterThan(topOf(Strings.filterAll)),
    );
    // No chip row scrolls sideways.
    expect(
      find.descendant(
        of: find.byType(MissingFilterChips),
        matching: find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.horizontal,
        ),
      ),
      findsNothing,
    );

    // Every chip is whole on the screen, with no scrolling.
    for (final label in [
      Strings.filterAll,
      Strings.filterShops,
      Strings.filterRetired,
      Strings.filterSeasonal,
      Strings.filterLimited,
      Strings.filterWishlist,
    ]) {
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
        find.widgetWithText(PencilChip, Strings.filterWishlist);
    expect(tester.widget<PencilChip>(wishChip()).selected, isFalse);

    await tester.tap(wishChip());
    await tester.pump();
    expect(tester.widget<PencilChip>(wishChip()).selected, isTrue);
    expect(find.text(Strings.mugCount(2)), findsOneWidget);
    expect(find.text('Alpha Mug'), findsOneWidget);
    expect(find.text('Beta Mug'), findsOneWidget);

    // AND with availability: only the retired wishlist mug is left.
    await tester.tap(find.widgetWithText(PencilChip, Strings.filterRetired));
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
    await tester.tap(find.widgetWithText(PencilChip, Strings.filterWishlist));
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
    expect(find.bySemanticsLabel(Strings.wishRemove), findsOneWidget);

    await tester.tap(heart('alpha'));
    await tester.pumpAndSettle();
    expect(store.value.markOf('alpha'), isNull);
    expect(find.bySemanticsLabel(Strings.wishRemove), findsNothing);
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
    // The filters and the search are kit pieces; the count is text.
    expect(
      find.descendant(of: body, matching: find.byType(PencilChip)),
      findsNWidgets(6),
    );
    expect(find.byType(PencilTextField), findsOneWidget);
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

  testWidgets(
    'a row shows the die-cut mug, an 18 dp name and the status in the meta line',
    (tester) async {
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

      // The status is quiet text in the meta line (decision L): no tag, no
      // bordered box in the row, so a row has nothing that looks like a
      // button besides the heart.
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
      expect(
        find.descendant(
          of: row,
          matching: find.textContaining(Strings.inShops),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('the meta line holds year, series, status and edition', (
    tester,
  ) async {
    await pumpMissing(tester);
    final line = tester.widget<Text>(
      find.descendant(
        of: rowOf('Alpha Mug'),
        matching: find.textContaining(Strings.inShops),
      ),
    );
    expect(line.data, contains(' \u00b7 '));
    expect(line.style?.fontSize, lessThan(18));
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

  testWidgets('the filter chips start at the left edge, like the tabs', (
    tester,
  ) async {
    await pumpMissing(tester);

    for (final label in [Strings.filterAll, Strings.filterSeasonal]) {
      final left = tester.getTopLeft(find.widgetWithText(PencilChip, label)).dx;
      expect(left, lessThan(24), reason: label);
    }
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

    testWidgets('a search keeps the look the rows had', (tester) async {
      await pumpMissing(tester, catalog: sameSeries());
      final before = drawn(tester)[3];
      final search = find.byKey(const ValueKey('missing-search'));
      await tester.enterText(
        find.descendant(of: search, matching: find.byType(EditableText)),
        'Mug d',
      );
      await tester.pumpAndSettle();
      final now = drawn(tester);
      expect(now, hasLength(1));
      expect(now.single.color, before.color);
      expect(now.single.pattern, before.pattern);
      expect(now.single.shape, before.shape);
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
