// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_empty.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_mug.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_order.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_view.dart';
import 'package:mukihylly/ui/widgets/mug_image.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';

import '../../../helpers/fake_catalog.dart';

/// A phone-sized screen, so a plank holds three mugs.
void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

CollectionEntry owned({int duplicates = 0}) => CollectionEntry(
  mark: Mark.owned,
  added: DateTime(2026, 1, 1),
  duplicates: duplicates,
);

CollectionStore store({
  required List<String> ownedIds,
  SortOrder sort = SortOrder.name,
  Map<String, CollectionEntry> extra = const {},
}) => fakeCollection(
  entries: {for (final id in ownedIds) id: owned(), ...extra},
  settings: AppSettings(sort: sort),
);

Future<void> pumpShelf(WidgetTester tester, CollectionStore collection) async {
  phone(tester);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: collection,
    ),
  );
  await tester.pumpAndSettle();
}

/// The mug names on the shelf, in the order the planks hold them.
List<String> shelfOrder(WidgetTester tester) => [
  for (final m in tester.widgetList<ShelfMug>(find.byType(ShelfMug)))
    m.mug.name,
];

void main() {
  final mugs = sampleCatalog().mugs;
  Mug byId(String id) => mugs.firstWhere((m) => m.id == id);

  // Four owned mugs: two planks at three to a plank.
  final ids = [
    'vd-1998-kettle', // Kettle on the Stove, 1998, Valley Days
    'sb-2005-lighthouse', // Little Lighthouse, 2005, Sea Breeze
    'vd-1991-lantern', // Lantern Valley, 1991, Valley Days
    'sb-2009-sailboat', // Paper Sailboat, 2009, Sea Breeze
  ];

  group('sortedOwnedMugs', () {
    List<String> order(SortOrder sort, Iterable<Mug> from) => [
      for (final m in sortedOwnedMugs(from, (_) => true, sort)) m.name,
    ];

    test('name is A to Z, ignoring case', () {
      final list = [
        const Mug(id: 'b', name: 'beta'),
        const Mug(id: 'a', name: 'Alpha'),
        const Mug(id: 'c', name: 'Charlie'),
      ];
      expect(order(SortOrder.name, list), ['Alpha', 'beta', 'Charlie']);
    });

    test('year is newest first, undated last, ties by name', () {
      final list = [
        const Mug(id: 'a', name: 'A'),
        const Mug(id: 'b', name: 'B', year: 2001),
        const Mug(id: 'c', name: 'C', year: 2020),
        const Mug(id: 'd', name: 'A2', year: 2001),
      ];
      expect(order(SortOrder.year, list), ['C', 'A2', 'B', 'A']);
    });

    test('series is A to Z, no series last, ties by name', () {
      final list = [
        const Mug(id: 'a', name: 'Plain'),
        const Mug(id: 'b', name: 'Y', series: 'Zed'),
        const Mug(id: 'c', name: 'X', series: 'Zed'),
        const Mug(id: 'd', name: 'W', series: 'alpha'),
      ];
      expect(order(SortOrder.series, list), ['W', 'X', 'Y', 'Plain']);
    });

    test('keeps owned mugs only', () {
      final list = [
        const Mug(id: 'a', name: 'A'),
        const Mug(id: 'b', name: 'B'),
      ];
      expect(
        sortedOwnedMugs(list, (id) => id == 'b', SortOrder.name).single.id,
        'b',
      );
    });
  });

  group('Shelf view', () {
    testWidgets('shows owned mugs only, sorted by name', (tester) async {
      await pumpShelf(tester, store(ownedIds: ids));
      expect(shelfOrder(tester), [
        'Kettle on the Stove',
        'Lantern Valley',
        'Little Lighthouse',
        'Paper Sailboat',
      ]);
      expect(find.byType(ShelfMug), findsNWidgets(4));
      expect(find.text(byId('sb-2003-tidepool').name), findsNothing);
      expect(find.text(Strings.emptyShelfTitle), findsNothing);
    });

    testWidgets('sorts by year, newest first', (tester) async {
      await pumpShelf(tester, store(ownedIds: ids, sort: SortOrder.year));
      expect(shelfOrder(tester), [
        'Paper Sailboat',
        'Little Lighthouse',
        'Kettle on the Stove',
        'Lantern Valley',
      ]);
    });

    testWidgets('sorts by series, then name', (tester) async {
      await pumpShelf(tester, store(ownedIds: ids, sort: SortOrder.series));
      expect(shelfOrder(tester), [
        'Little Lighthouse',
        'Paper Sailboat',
        'Kettle on the Stove',
        'Lantern Valley',
      ]);
    });

    testWidgets('three mugs to a plank', (tester) async {
      await pumpShelf(tester, store(ownedIds: ids));
      expect(find.byType(PencilPlank), findsNWidgets(2));
      final y = [
        for (final m in tester.widgetList<ShelfMug>(find.byType(ShelfMug)))
          tester.getTopLeft(find.byWidget(m)).dy,
      ];
      expect(y[0], y[1]);
      expect(y[1], y[2]);
      expect(y[3], greaterThan(y[2]));
    });

    testWidgets('a name tag hangs under its card and never overlaps the mug', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(
            catalog: const Catalog(
              version: 1,
              mugs: [
                Mug(id: 'a', name: 'Hi'),
                Mug(id: 'b', name: 'A very long mug name that wraps'),
                Mug(id: 'c', name: 'Kettle on the Stove'),
              ],
            ),
          ),
          collection: fakeCollection(
            entries: {'a': owned(), 'b': owned(), 'c': owned()},
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final id in ['a', 'b', 'c']) {
        final mug = find.byKey(ValueKey(id));
        final picture = tester.getRect(
          find.descendant(of: mug, matching: find.byType(MugPicture)),
        );
        final card = tester.getRect(
          find.descendant(of: mug, matching: find.byType(PencilCard)),
        );
        final tag = tester.getRect(
          find.descendant(of: mug, matching: find.byType(PencilTag)),
        );
        expect(picture.bottom, lessThanOrEqualTo(card.bottom), reason: id);
        // The tag is tilted: its bounding box is the widest it gets.
        expect(tag.top, greaterThanOrEqualTo(picture.bottom), reason: id);
        expect(tag.left, greaterThanOrEqualTo(card.left - 8), reason: id);
        expect(tag.right, lessThanOrEqualTo(card.right + 8), reason: id);
      }
    });

    testWidgets('a long name wraps on a two-line tag at the one size', (
      tester,
    ) async {
      phone(tester);
      const name = 'A very long mug name that cannot fit on one small tag';
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(
            catalog: const Catalog(
              version: 1,
              mugs: [Mug(id: 'b', name: name)],
            ),
          ),
          collection: fakeCollection(entries: {'b': owned()}),
        ),
      );
      await tester.pumpAndSettle();
      final tag = tester.widget<PencilTag>(find.byType(PencilTag));
      // The name is handed to the kit whole: it wraps to two lines and
      // only then ends in an ellipsis. It is never shrunk.
      expect(tag.label, name);
      expect(tag.maxLines, 2);
      expect(
        find.ancestor(
          of: find.byType(PencilTag),
          matching: find.byType(FittedBox),
        ),
        findsNothing,
      );
      // The full name stays the label of the card for a screen reader.
      expect(find.bySemanticsLabel(name), findsOneWidget);
    });

    testWidgets('a short and a long name on one plank share one plank', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(
            catalog: const Catalog(
              version: 1,
              mugs: [
                Mug(id: 'a', name: 'Lamp'),
                Mug(id: 'b', name: 'Kettle on the Stove by the Window'),
                Mug(id: 'c', name: 'Little Lighthouse'),
              ],
            ),
          ),
          collection: fakeCollection(
            entries: {'a': owned(), 'b': owned(), 'c': owned()},
          ),
        ),
      );
      await tester.pumpAndSettle();
      // One plank, as tall as the tallest tag needs.
      expect(find.byType(PencilPlank), findsOneWidget);
      final plank = tester.getRect(find.byType(PencilPlank));
      for (final tag in tester.widgetList<PencilTag>(find.byType(PencilTag))) {
        expect(tag.maxLines, 2);
      }
      final tags = tester.getRect(find.byType(PencilTag).at(1));
      expect(plank.bottom, greaterThanOrEqualTo(tags.bottom - 4));
    });

    testWidgets('the rows leave no empty band between planks', (tester) async {
      await pumpShelf(tester, store(ownedIds: ids));
      final planks = [
        for (var i = 0; i < 2; i++)
          tester.getRect(find.byType(PencilPlank).at(i)),
      ];
      expect(planks, hasLength(2));
      final cards = tester.getRect(
        find.descendant(
          of: find.byType(ShelfMug).at(3),
          matching: find.byType(PencilCard),
        ),
      );
      // The first plank ends, then the next row of cards starts: a natural
      // gap, well under one card.
      final gap = cards.top - planks[0].bottom;
      expect(gap, greaterThan(0));
      expect(gap, lessThan(ShelfView.rowGap + 8));
      // A plank is about as tall as its tags, not a deep band.
      expect(
        planks[0].height,
        lessThan(PencilTokens.plankHeight + 12 + AppTextSizes.tag * 1.4),
      );
    });

    testWidgets('lays out at text scale 2.0 and 360 dp without an overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store(ownedIds: ids),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ShelfMug), findsWidgets);
      final screen = tester.getRect(find.byType(Scaffold).first);
      for (final tag in tester.widgetList(find.byType(PencilTag))) {
        final r = tester.getRect(find.byWidget(tag));
        expect(r.left, greaterThanOrEqualTo(screen.left));
        expect(r.right, lessThanOrEqualTo(screen.right));
      }
    });

    testWidgets('a mug with no picture stands as a cut-paper mug', (
      tester,
    ) async {
      await pumpShelf(tester, store(ownedIds: ids));
      expect(
        find.descendant(
          of: find.byType(ShelfMug),
          matching: find.byType(PencilMug),
        ),
        findsNWidgets(4),
      );
      expect(find.byType(MugImage), findsNothing);
    });

    testWidgets('a mug with extra copies shows the badge', (tester) async {
      await pumpShelf(
        tester,
        fakeCollection(
          entries: {
            'vd-1991-lantern': owned(duplicates: 1),
            'vd-1998-kettle': owned(),
          },
        ),
      );
      expect(find.text(Strings.copiesBadge(2)), findsOneWidget);
      expect(find.byType(PencilBadge), findsOneWidget);
    });

    testWidgets('tapping a mug opens its detail', (tester) async {
      await pumpShelf(tester, store(ownedIds: ids));
      await tester.tap(find.byKey(const ValueKey('vd-1991-lantern')));
      await tester.pumpAndSettle();
      expect(find.byType(MugDetailScreen), findsOneWidget);
      final screen = tester.widget<MugDetailScreen>(
        find.byType(MugDetailScreen),
      );
      expect(screen.mugId, 'vd-1991-lantern');
    });

    testWidgets('a new mark shows up at once', (tester) async {
      final collection = store(ownedIds: ids);
      await pumpShelf(tester, collection);
      expect(find.text('Tide Pool'), findsNothing);
      collection.value = CollectionState(
        entries: {...collection.value.entries, 'sb-2003-tidepool': owned()},
        loaded: true,
      );
      await tester.pump();
      expect(find.text('Tide Pool'), findsOneWidget);
    });

    testWidgets('no owned mug shows the empty shelf', (tester) async {
      await pumpShelf(tester, fakeCollection());
      expect(find.text(Strings.emptyShelfTitle), findsOneWidget);
      expect(find.byType(PencilPlank), findsOneWidget);
      expect(find.byType(ShelfMug), findsNothing);
      await tester.tap(find.text(Strings.emptyShelfButton));
      await tester.pumpAndSettle();
      expect(find.text(Strings.mugCount(mugs.length)), findsOneWidget);
    });

    testWidgets('the empty message is a roomy card, not a button-sized pill', (
      tester,
    ) async {
      await pumpShelf(tester, fakeCollection());

      final card = find.ancestor(
        of: find.text(Strings.emptyShelfTitle),
        matching: find.byType(PencilCard),
      );
      final button = find.ancestor(
        of: find.text(Strings.emptyShelfButton),
        matching: find.byType(PencilButton),
      );
      expect(card, findsOneWidget);
      expect(tester.getSize(card).width, lessThanOrEqualTo(260));
      expect(
        tester.getSize(card).height,
        greaterThan(tester.getSize(button).height),
      );
    });

    testWidgets('the empty shelf has one sleepy mug doodle on its card', (
      tester,
    ) async {
      await pumpShelf(tester, fakeCollection());
      final sleepy = find.byType(PencilDoodle);
      expect(sleepy, findsOneWidget);
      expect(
        tester.widget<PencilDoodle>(sleepy).kind,
        PencilDoodleKind.sleepyFace,
      );
      final card = find.descendant(
        of: find.byType(ShelfEmpty),
        matching: find.byType(PencilCard),
      );
      // Inside the mug card (the first card), clear of every text.
      final box = tester.getRect(card.first);
      expect(tester.getRect(sleepy).top, greaterThanOrEqualTo(box.top));
      expect(tester.getRect(sleepy).bottom, lessThanOrEqualTo(box.bottom));
      expect(
        tester.getRect(sleepy).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.text(Strings.emptyShelfTitle)).top,
        ),
      );
      expect(find.byType(PencilMug), findsOneWidget, reason: 'the sleepy one');
    });

    testWidgets('the newest mug has steam over it, and nothing else does', (
      tester,
    ) async {
      await pumpShelf(
        tester,
        fakeCollection(
          entries: {
            ids[0]: CollectionEntry(
              mark: Mark.owned,
              added: DateTime(2026, 3, 1),
            ),
            ids[1]: CollectionEntry(
              mark: Mark.owned,
              added: DateTime(2026, 5, 9),
            ),
            ids[2]: CollectionEntry(
              mark: Mark.owned,
              added: DateTime(2026, 4, 2),
            ),
          },
        ),
      );
      final steam = find.byType(PencilDoodle);
      expect(steam, findsOneWidget);
      expect(tester.widget<PencilDoodle>(steam).kind, PencilDoodleKind.steam);
      final newest = find.byWidgetPredicate(
        (w) => w is ShelfMug && w.mug.id == ids[1],
      );
      expect(newest, findsOneWidget);
      expect(
        find.descendant(of: newest, matching: find.byType(PencilDoodle)),
        findsOneWidget,
      );
      // Over the mouth of the mug, inside the width of its card.
      final card = tester.getRect(
        find.descendant(of: newest, matching: find.byType(PencilCard)),
      );
      final rect = tester.getRect(steam);
      expect(rect.left, greaterThanOrEqualTo(card.left));
      expect(rect.right, lessThanOrEqualTo(card.right));
      expect(rect.top, lessThan(card.top));
    });

    testWidgets('mugs added the same day get one steam doodle in all', (
      tester,
    ) async {
      await pumpShelf(tester, store(ownedIds: ids));
      expect(find.byType(PencilDoodle), findsOneWidget);
    });

    testWidgets('owned ids that are not in the catalog show the empty shelf', (
      tester,
    ) async {
      await pumpShelf(tester, store(ownedIds: ['gone-from-catalog']));
      expect(find.text(Strings.emptyShelfTitle), findsOneWidget);
    });

    testWidgets('mugs pop up inside one scope, after the page turn', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store(ownedIds: ids),
        ),
      );
      expect(find.byType(PopUpScope), findsOneWidget);
      expect(find.byType(PopUp), findsNWidgets(4));
      expect(
        find.descendant(
          of: find.byType(PopUpScope),
          matching: find.byType(MotionPoseBox),
        ),
        findsNWidgets(4),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ShelfMug), findsNWidgets(4));
    });

    testWidgets('long collections build only the planks on screen', (
      tester,
    ) async {
      final many = [
        for (var i = 0; i < 300; i++) Mug(id: 'm$i', name: 'Mug $i'),
      ];
      final repository = fakeRepository(
        catalog: Catalog(version: 1, mugs: many),
      );
      phone(tester);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: repository,
          collection: fakeCollection(
            entries: {for (final m in many) m.id: owned()},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ShelfMug).evaluate().length, lessThan(40));
      expect(find.byType(ShelfMug), findsWidgets);
    });

    group('series filter', () {
      Future<void> openSeries(
        WidgetTester tester,
        CollectionStore collection,
        String series,
      ) async {
        await pumpShelf(tester, collection);
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pushReplacementNamed(AppRoutes.shelfSeries(series));
        await tester.pumpAndSettle();
      }

      testWidgets('shows only that series, with a chip that clears it', (
        tester,
      ) async {
        await openSeries(tester, store(ownedIds: ids), 'Valley Days');
        expect(shelfOrder(tester), ['Kettle on the Stove', 'Lantern Valley']);
        expect(
          find.text(Strings.shelfSeriesFilter('Valley Days')),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip(Strings.shelfSeriesClear));
        await tester.pumpAndSettle();
        expect(shelfOrder(tester), hasLength(4));
        expect(find.byKey(const ValueKey('series-filter')), findsNothing);
      });

      testWidgets('tapping the chip text clears it too', (tester) async {
        await openSeries(tester, store(ownedIds: ids), 'Sea Breeze');
        expect(shelfOrder(tester), ['Little Lighthouse', 'Paper Sailboat']);
        await tester.tap(find.byKey(const ValueKey('series-filter')));
        await tester.pumpAndSettle();
        expect(shelfOrder(tester), hasLength(4));
      });

      testWidgets('a series with no owned mug says so and keeps the chip', (
        tester,
      ) async {
        await openSeries(tester, store(ownedIds: ids), 'Winter Lights');
        expect(find.byType(ShelfMug), findsNothing);
        expect(find.text(Strings.shelfSeriesEmpty), findsOneWidget);
        expect(find.byKey(const ValueKey('series-filter')), findsOneWidget);
        expect(find.text(Strings.emptyShelfTitle), findsNothing);

        await tester.tap(find.byKey(const ValueKey('series-filter')));
        await tester.pumpAndSettle();
        expect(shelfOrder(tester), hasLength(4));
      });

      testWidgets('the filter follows the sort setting', (tester) async {
        await openSeries(
          tester,
          store(ownedIds: ids, sort: SortOrder.year),
          'Sea Breeze',
        );
        expect(shelfOrder(tester), ['Paper Sailboat', 'Little Lighthouse']);
      });
    });
  });

  testWidgets('a plank of one series shares a colour and its mugs differ '
      'by pattern (decision P)', (tester) async {
    // Three Valley Days mugs: one plank, one series.
    await pumpShelf(
      tester,
      store(
        ownedIds: ['vd-1991-lantern', 'vd-1996-footbridge', 'vd-1998-kettle'],
      ),
    );
    final drawn = tester.widgetList<PencilMug>(find.byType(PencilMug)).toList();
    expect(drawn, hasLength(3));
    final colors = MugPicture.placeholderColors(PencilStyle.light.colors);
    for (final m in drawn) {
      expect(m.color, colors[MugPicture.seriesSlot(byId('vd-1991-lantern'))]);
    }
    for (var i = 1; i < drawn.length; i++) {
      expect(drawn[i].pattern, isNot(drawn[i - 1].pattern), reason: 'mug $i');
    }
  });

  testWidgets('a shelf mug opens its detail with the same colour, pattern '
      'and shape (decision P)', (tester) async {
    await pumpShelf(
      tester,
      store(
        ownedIds: ['vd-1991-lantern', 'vd-1996-footbridge', 'vd-1998-kettle'],
      ),
    );
    final id = 'vd-1996-footbridge';
    final onShelf = tester.widget<PencilMug>(
      find.descendant(
        of: find.byKey(ValueKey(id)),
        matching: find.byType(PencilMug),
      ),
    );

    await tester.tap(find.byKey(ValueKey(id)));
    await tester.pumpAndSettle();

    final onDetail = tester.widget<PencilMug>(
      find.descendant(
        of: find.byType(MugDetailScreen),
        matching: find.byType(PencilMug),
      ),
    );
    expect(onDetail.color, onShelf.color);
    expect(onDetail.pattern, onShelf.pattern);
    expect(onDetail.shape, onShelf.shape);
  });

  testWidgets('a mug opened by a deep link keeps its series colour', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store(ownedIds: ids),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(AppRoutes.mug('vd-1996-footbridge'));
    await tester.pumpAndSettle();
    final detail = find.byType(MugDetailScreen);
    final colors = MugPicture.placeholderColors(PencilStyle.light.colors);
    final mug = tester.widget<PencilMug>(
      find.descendant(of: detail, matching: find.byType(PencilMug)),
    );
    expect(
      mug.color,
      colors[MugPicture.seriesSlot(byId('vd-1996-footbridge'))],
    );
  });

  group('planks stand on the ground when they fit (decision R)', () {
    Finder planks() => find.byType(PencilPlank);
    Finder grounded() => find.ancestor(
      of: planks().last,
      matching: find.byType(SingleChildScrollView),
    );

    testWidgets('two planks: the last one stands just above the nav room, '
        'the sky is over the first', (tester) async {
      await pumpShelf(tester, store(ownedIds: ids));
      expect(planks(), findsNWidgets(2));
      expect(grounded(), findsOneWidget);

      final area = tester.getRect(grounded());
      final inset = HomeNavInset.of(tester.element(find.byType(ShelfView)));
      final last = tester.getRect(planks().last);
      // The row's gap under the plank is the only room below it.
      expect(last.bottom, closeTo(area.bottom - inset - ShelfView.rowGap, 1.5));
      // The first plank is well below the top: empty sky above it.
      final first = tester.getRect(planks().first);
      expect(first.top - area.top, greaterThan(100));
      // And the rows are in order, top to bottom.
      expect(first.top, lessThan(last.top));
    });

    testWidgets('one plank also stands on the ground', (tester) async {
      await pumpShelf(tester, store(ownedIds: ids.sublist(0, 2)));
      final area = tester.getRect(grounded());
      final inset = HomeNavInset.of(tester.element(find.byType(ShelfView)));
      expect(
        tester.getRect(planks().last).bottom,
        closeTo(area.bottom - inset - ShelfView.rowGap, 1.5),
      );
    });

    testWidgets('when they do not fit it is the lazy list from the top, as '
        'before', (tester) async {
      tester.view.physicalSize = const Size(400, 420);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store(ownedIds: ids),
        ),
      );
      await tester.pumpAndSettle();

      expect(grounded(), findsNothing);
      final list = find.descendant(
        of: find.byType(ShelfView),
        matching: find.byType(ListView),
      );
      expect(list, findsOneWidget);
      final top = tester.getRect(list).top;
      expect(
        tester.getRect(planks().first).top - top,
        lessThan(AppSpacing.m + 200),
      );
      expect(tester.getRect(find.byType(ShelfMug).first).top, greaterThan(top));
      await tester.drag(list, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(planks().evaluate(), isNotEmpty);
    });

    testWidgets('big text: no overflow, and it scrolls from the top if the '
        'rows grow past the page', (tester) async {
      phone(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store(ownedIds: ids),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(byId('vd-1991-lantern').name), findsOneWidget);
    });
  });
}
