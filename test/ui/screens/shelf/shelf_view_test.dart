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
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';
import 'package:mukihylly/ui/screens/shelf/plank.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_mug.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_order.dart';
import 'package:mukihylly/ui/widgets/mug_image.dart';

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
      expect(find.byType(Plank), findsNWidgets(2));
      final y = [
        for (final m in tester.widgetList<ShelfMug>(find.byType(ShelfMug)))
          tester.getTopLeft(find.byWidget(m)).dy,
      ];
      expect(y[0], y[1]);
      expect(y[1], y[2]);
      expect(y[3], greaterThan(y[2]));
    });

    testWidgets('a one-line name tag is as tall as its text', (tester) async {
      phone(tester);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(
            catalog: const Catalog(
              version: 1,
              mugs: [Mug(id: 'short', name: 'Hi')],
            ),
          ),
          collection: fakeCollection(entries: {'short': owned()}),
        ),
      );
      await tester.pumpAndSettle();
      final tag = find.ancestor(
        of: find.text('Hi'),
        matching: find.byType(DecoratedBox),
      );
      // Text line, padding and border: well under the area kept for two lines.
      expect(
        tester.getSize(tag.first).height,
        lessThan(ShelfMug.tagHeight - 12),
      );
      // The tag area keeps its height, so the plank stays under the tags.
      expect(
        tester.getSize(find.byType(ShelfMug)).height,
        greaterThanOrEqualTo(ShelfMug.tagHeight),
      );
    });

    testWidgets('a name tag never overlaps the foot of its mug', (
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
        final image = tester.getRect(
          find.descendant(of: mug, matching: find.byType(MugImage)),
        );
        // The tag is tilted: its bounding box is the widest it gets.
        final tag = tester.getRect(
          find.descendant(of: mug, matching: find.byType(DecoratedBox)).last,
        );
        expect(tag.top, greaterThanOrEqualTo(image.bottom), reason: id);
      }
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
    });

    testWidgets('tapping a mug opens its detail', (tester) async {
      await pumpShelf(tester, store(ownedIds: ids));
      await tester.tap(find.text('Lantern Valley'));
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
      expect(find.byType(ShelfMug), findsNothing);
      await tester.tap(find.text(Strings.emptyShelfButton));
      await tester.pumpAndSettle();
      expect(find.text(Strings.mugCount(mugs.length)), findsOneWidget);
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
}
