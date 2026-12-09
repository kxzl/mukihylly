import 'dart:math' as math;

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
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/missing/missing_body.dart';
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';
import 'package:mukihylly/ui/screens/missing/missing_filters.dart';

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

  testWidgets('every row is a kit card with the heart beside its content', (
    tester,
  ) async {
    await pumpMissing(tester);

    // The rows only: the hint above the list and the Home header (tabs and
    // stickers) are kit pieces too.
    final body = find.byType(MissingBody);
    final cards = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(PencilCard),
    );
    expect(cards, findsNWidgets(4));
    expect(
      find.descendant(of: body, matching: find.byType(PencilStickerButton)),
      findsNWidgets(4),
    );
    // A button inside a tappable card cannot be reached on its own.
    expect(
      find.descendant(of: cards, matching: find.byType(PencilStickerButton)),
      findsNothing,
    );
    // The filters, the search and the count are kit pieces too.
    expect(
      find.descendant(of: body, matching: find.byType(PencilChip)),
      findsNWidgets(6),
    );
    expect(find.byType(PencilTextField), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PencilTag),
        matching: find.text(Strings.mugCount(4)),
      ),
      findsOneWidget,
    );
    // No Material chip, field or flat plate is left.
    expect(
      find.descendant(
        of: find.byType(MissingBody),
        matching: find.byType(RawChip),
      ),
      findsNothing,
    );
  });

  testWidgets(
    'a row shows the cut-paper mug, a 18 dp name and the status in the meta line',
    (tester) async {
      await pumpMissing(tester);

      final rows = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(PencilCard),
      );
      final mug = find.descendant(
        of: rows.first,
        matching: find.byType(PencilMug),
      );
      expect(mug, findsOneWidget);
      expect(tester.getSize(mug).shortestSide, 64);

      final name = tester.widget<Text>(
        find.descendant(of: rows.first, matching: find.text('Alpha Mug')),
      );
      expect(name.style?.fontSize, 18);
      expect(name.style?.fontWeight, FontWeight.w700);

      // The status is quiet text in the meta line (decision L): no tag, no
      // bordered box in the card, so a row has nothing that looks like a button
      // besides the heart.
      expect(
        find.descendant(of: rows.first, matching: find.byType(PencilTag)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: rows.first,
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
          of: rows.first,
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
    final rows = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(PencilCard),
    );
    final line = tester.widget<Text>(
      find.descendant(
        of: rows.first,
        matching: find.textContaining(Strings.inShops),
      ),
    );
    expect(line.data, contains(' \u00b7 '));
    expect(line.style?.fontSize, lessThan(18));
  });

  testWidgets(
    'the count is a tag with no string and the Wishlist chip a heart',
    (tester) async {
      await pumpMissing(tester);

      final count = tester.widget<PencilTag>(
        find.widgetWithText(PencilTag, Strings.mugCount(4)),
      );
      expect(count.hanging, isFalse);

      PencilChip chip() => tester.widget<PencilChip>(
        find.widgetWithText(PencilChip, Strings.filterWishlist),
      );
      expect(chip().glyph, PencilGlyph.wishlistOutline);
      await tester.tap(find.text(Strings.filterWishlist));
      await tester.pumpAndSettle();
      expect(chip().selected, isTrue);
      expect(chip().glyph, PencilGlyph.wishlistFilled);
    },
  );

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

  testWidgets('rows have room between them', (tester) async {
    await pumpMissing(tester);

    final rows = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(PencilCard),
    );
    final a = tester.getRect(rows.at(0));
    final b = tester.getRect(rows.at(1));
    expect(b.top - a.bottom, greaterThanOrEqualTo(12));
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
    tester.view.physicalSize = const Size(360, 740);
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
    expect(find.byType(PencilCard), findsWidgets);
    // The status tags wrap inside their rows and stay on the screen.
    final screen = tester.getRect(find.byType(Scaffold).first);
    for (final tag in tester.widgetList(find.byType(PencilTag))) {
      final rect = tester.getRect(find.byWidget(tag));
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
    expect(find.byType(PencilCard), findsOneWidget);
  });

  testWidgets('rows pop up with the page', (tester) async {
    await pumpMissing(tester);

    expect(find.byType(PopUpScope), findsOneWidget);
    expect(find.byType(PopUp), findsWidgets);
  });

  group('placeholder colour by series (decision O)', () {
    Catalog sameSeries() => Catalog.fromJson({
      'version': 1,
      'mugs': [
        for (final n in ['a', 'b', 'c', 'd'])
          {'id': n, 'name': 'Mug $n', 'series': 'Brook'},
        {'id': 'e', 'name': 'Mug e', 'series': 'Acorn'},
      ],
    });

    List<Color> drawn(WidgetTester tester) => [
      for (final m in tester.widgetList<PencilMug>(find.byType(PencilMug)))
        m.color,
    ];

    testWidgets('rows of one series step along the whole sorted list', (
      tester,
    ) async {
      final catalog = sameSeries();
      await pumpMissing(tester, catalog: catalog);
      final slots = MugPicture.placeholderSlots(
        sortedMugs(catalog.mugs, SortOrder.name),
      );
      final colors = MugPicture.placeholderColors(PencilStyle.light.colors);
      final all = drawn(tester);
      expect(all, [for (final s in slots) colors[s]]);
      for (var i = 1; i < all.length; i++) {
        expect(all[i], isNot(all[i - 1]), reason: 'row $i');
      }
    });

    testWidgets('a search keeps the colours the rows had', (tester) async {
      final catalog = sameSeries();
      await pumpMissing(tester, catalog: catalog);
      final before = {
        for (final m in tester.widgetList<MugPicture>(find.byType(MugPicture)))
          m.mug.id: m.placeholderSlot,
      };
      final search = find.byKey(const ValueKey('missing-search'));
      await tester.enterText(
        find.descendant(of: search, matching: find.byType(EditableText)),
        'Mug d',
      );
      await tester.pumpAndSettle();
      final pictures = tester
          .widgetList<MugPicture>(find.byType(MugPicture))
          .toList();
      expect(pictures, hasLength(1));
      expect(pictures.single.placeholderSlot, before['d']);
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

  testWidgets('a row opens the detail with the colour it has in the list '
      '(decision O)', (tester) async {
    final catalog = Catalog.fromJson({
      'version': 1,
      'mugs': [
        for (final n in ['a', 'b', 'c'])
          {'id': n, 'name': 'Mug $n', 'series': 'Brook'},
      ],
    });
    await pumpMissing(tester, catalog: catalog);
    final row = tester
        .widgetList<MugPicture>(find.byType(MugPicture))
        .firstWhere((p) => p.mug.id == 'b');
    expect(row.placeholderSlot, isNot(MugPicture.seriesSlot(row.mug)));

    await tester.tap(find.text('Mug b'));
    await tester.pumpAndSettle();

    final detail = find.byType(MugDetailScreen);
    final colors = MugPicture.placeholderColors(PencilStyle.light.colors);
    final mug = tester.widget<PencilMug>(
      find.descendant(of: detail, matching: find.byType(PencilMug)),
    );
    expect(mug.color, colors[row.placeholderSlot!]);
  });

  group('the rows are loose cut-outs, not a uniform list', () {
    final rows = [
      for (final n in ['a', 'b', 'c', 'd']) n,
    ];
    Catalog catalog() => Catalog.fromJson({
      'version': 1,
      'mugs': [
        for (final n in rows) {'id': n, 'name': 'Mug $n', 'series': 'Brook'},
      ],
    });

    /// The card of the row of 'Mug <n>'.
    Finder card(String n) => find.ancestor(
      of: find.text('Mug $n'),
      matching: find.byType(PencilCard),
    );

    testWidgets('cards take about 92 percent of the width, pushed left and '
        'right in turn', (tester) async {
      await pumpMissing(tester, catalog: catalog());
      final page = tester.getRect(find.byType(ListView));
      final rects = [for (final n in rows) tester.getRect(card(n))];
      for (final r in rects) {
        // A tilt of the paper widens its bounds by a hair.
        expect(r.width / page.width, closeTo(0.92, 0.04));
      }
      final centres = [for (final r in rects) r.center.dx];
      expect(centres[0], lessThan(centres[1]));
      expect(centres[2], lessThan(centres[3]));
      expect(centres[1] - centres[0], greaterThan(8));
      expect(centres[0], closeTo(centres[2], 1));
    });

    testWidgets('the paper tilts and the text stays straight', (tester) async {
      await pumpMissing(tester, catalog: catalog());
      for (final n in rows) {
        final turns = tester
            .widgetList<Transform>(
              find.ancestor(
                of: find.text('Mug $n'),
                matching: find.byType(Transform),
              ),
            )
            .toList();
        // The text sits under the card's tilt and its own turn back: the
        // two cancel, so the words are level.
        final total = turns.fold<double>(
          0,
          (sum, t) =>
              sum +
              math.atan2(t.transform.entry(1, 0), t.transform.entry(0, 0)),
        );
        expect(total, closeTo(0, 1e-9), reason: n);
        final tilt = math.atan2(
          turns
              .firstWhere((t) => t.transform.entry(1, 0).abs() > 0)
              .transform
              .entry(1, 0),
          1,
        );
        expect(tilt.abs() * 180 / math.pi, inInclusiveRange(0.29, 0.61));
      }
    });

    testWidgets('the mug stands above the top edge of its card', (
      tester,
    ) async {
      await pumpMissing(tester, catalog: catalog());
      for (final n in rows) {
        final mug = find.descendant(
          of: card(n),
          matching: find.byType(MugPicture),
        );
        final mugRect = tester.getRect(mug);
        final cardRect = tester.getRect(card(n));
        expect(cardRect.top - mugRect.top, closeTo(8, 2), reason: n);
        // Its foot stands in the card.
        expect(mugRect.bottom, lessThan(cardRect.bottom), reason: n);
      }
    });

    testWidgets('at text scale 2.0 the mug still stands above, nothing '
        'overflows', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await pumpMissing(tester, tall: false, catalog: catalog());
      expect(tester.takeException(), isNull);
      final mugRect = tester.getRect(
        find.descendant(of: card('a'), matching: find.byType(MugPicture)),
      );
      final cardRect = tester.getRect(card('a'));
      expect(cardRect.top - mugRect.top, closeTo(8, 2));
      expect(
        tester.getRect(find.text('Mug a')).right,
        lessThanOrEqualTo(cardRect.right),
      );
      // The heart is still a whole tap target.
      expect(
        tester.getSize(find.byKey(const ValueKey('wish-a'))).width,
        greaterThanOrEqualTo(AppSizes.tap),
      );
    });
  });
}
