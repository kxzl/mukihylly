// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/find_screen.dart';
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_mug.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_order.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_view.dart';
import 'package:mukihylly/ui/widgets/ghost_mug.dart';
import 'package:mukihylly/ui/widgets/mug_image.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';
import 'package:mukihylly/ui/widgets/pet_critter.dart';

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

  testWidgets('empty shelf: the ghost mug stands on the line of the pets', (
    tester,
  ) async {
    await pumpShelf(tester, store(ownedIds: []));
    final mug = tester.getRect(find.byType(GhostMugDrawing));
    final pets = find.byType(PetCritter);
    expect(pets, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      expect(mug.bottom, closeTo(tester.getRect(pets.at(i)).bottom, 0.01));
    }
  });

  // Four owned mugs: two planks at three to a plank.
  final ids = [
    'vd-1998-kettle', // Kettle on the Stove, 1998, Valley Days
    'sb-2005-lighthouse', // Little Lighthouse, 2005, Sea Breeze
    'vd-1991-lantern', // Lantern Valley, 1991, Valley Days
    'sb-2009-sailboat', // Paper Sailboat, 2009, Sea Breeze
  ];

  group('StepContactShadow', () {
    for (final dark in [false, true]) {
      testWidgets('is a dark floor shadow, ${dark ? 'dark' : 'light'}', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.dark : AppTheme.light,
            home: const SizedBox(height: 4, child: StepContactShadow()),
          ),
        );
        final style = dark ? PencilStyle.dark : PencilStyle.light;
        final band = tester.widget<ColoredBox>(find.byType(ColoredBox).last);
        // The fixed ink, as the StandUp shadow: the themed ink is cream at
        // night and would make the shadow a pale strip.
        expect(
          band.color,
          PaperShadow.colorOf(style.colors.inkFixed, dark: dark),
        );
        expect(
          band.color.withValues(alpha: 1).computeLuminance(),
          lessThan(0.2),
        );
      });
    }
  });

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

    test('owned is longest owned first, unknown last, ties by name', () {
      final list = [
        const Mug(id: 'unk', name: 'Unknown'),
        const Mug(id: 'new', name: 'Recent'),
        const Mug(id: 'yr', name: 'Year only'),
        const Mug(id: 'ex', name: 'Exact'),
        const Mug(id: 'yr2', name: 'A year too'),
        const Mug(id: 'unk2', name: 'Also unknown'),
      ];
      final entries = {
        'unk': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2020),
          since: const OwnedSince.unknown(),
        ),
        'unk2': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2019),
          since: const OwnedSince.unknown(),
        ),
        // Shown as the day added in the app.
        'new': CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1)),
        'yr': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 12, 1),
          since: const OwnedSince.inYear(2005),
        ),
        'yr2': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 12, 1),
          since: const OwnedSince.inYear(2005),
        ),
        'ex': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 12, 1),
          since: OwnedSince.exact(DateTime(1999, 7, 1)),
        ),
      };
      final names = [
        for (final m in sortedOwnedMugs(
          list,
          (_) => true,
          SortOrder.owned,
          entryOf: (id) => entries[id],
        ))
          m.name,
      ];
      expect(names, [
        'Exact',
        'A year too',
        'Year only',
        'Recent',
        'Also unknown',
        'Unknown',
      ]);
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
      expect(find.text(Strings.addFirstTitle), findsNothing);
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

    testWidgets('three mugs to a step', (tester) async {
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

    testWidgets('a name is printed under its step and never over the mug', (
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
      // A full row: the ghost mug stands alone on a second step.
      final step = tester.getRect(find.byType(PencilPlank).first);
      for (final id in ['a', 'b', 'c']) {
        final mug = find.byKey(ValueKey(id));
        final picture = tester.getRect(
          find.descendant(of: mug, matching: find.byType(MugPicture)),
        );
        final name = tester.getRect(
          find.byWidgetPredicate((w) => w is ShelfName && w.mug.id == id),
        );
        // The mug stands on the step; its name is under the step.
        expect(picture.bottom, lessThanOrEqualTo(step.bottom), reason: id);
        expect(name.top, greaterThanOrEqualTo(step.bottom - 1), reason: id);
        // No card, no tag, no string: text on the page.
        expect(
          find.descendant(of: mug, matching: find.byType(PencilCard)),
          findsNothing,
        );
      }
      expect(find.byType(PencilTag), findsNothing);
    });

    testWidgets('a long name wraps on two lines at the one size and then '
        'ends in an ellipsis', (tester) async {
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
      final text = tester.widget<Text>(
        find.descendant(of: find.byType(ShelfName), matching: find.text(name)),
      );
      // The name is handed whole: it wraps to two lines and only then ends
      // in an ellipsis. It is never shrunk.
      expect(text.maxLines, 2);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(
        find.ancestor(
          of: find.byType(ShelfName),
          matching: find.byType(FittedBox),
        ),
        findsNothing,
      );
      // The full name and the owned state are the label of the mug for a
      // screen reader, once.
      expect(
        find.bySemanticsLabel(Strings.shelfMugOwned(name)),
        findsOneWidget,
      );
    });

    testWidgets('a short and a long name on one step share one step', (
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
      // A full row of three, and the ghost mug alone on the next step.
      expect(find.byType(PencilPlank), findsNWidgets(2));
      expect(find.byType(ShelfName), findsNWidgets(3));
      final step = tester.getRect(find.byType(PencilPlank).first);
      for (final name in tester.widgetList<ShelfName>(find.byType(ShelfName))) {
        expect(
          tester.getRect(find.byWidget(name)).top,
          greaterThanOrEqualTo(step.bottom - 1),
        );
      }
    });

    testWidgets('the rows leave no empty band between steps', (tester) async {
      await pumpShelf(tester, store(ownedIds: ids));
      final steps = [
        for (var i = 0; i < 2; i++)
          tester.getRect(find.byType(PencilPlank).at(i)),
      ];
      expect(steps, hasLength(2));
      final next = tester.getRect(find.byType(ShelfMug).at(3));
      // The first step ends, its names print, then the next row of mugs
      // starts: a natural gap, well under one mug.
      final gap = next.top - steps[0].bottom;
      expect(gap, greaterThan(0));
      expect(
        gap,
        lessThan(ShelfView.rowGap + 2 * AppTextSizes.bodySmall * 1.6 + 12),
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
      for (final name in tester.widgetList(find.byType(ShelfName))) {
        final r = tester.getRect(find.byWidget(name));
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

    testWidgets('the ghost mug takes the last spot, after the last mug', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpShelf(tester, store(ownedIds: ids));
      // Four mugs at three to a step: the ghost is the second mug of the
      // second step, on the same foot line.
      expect(find.byType(PencilPlank), findsNWidgets(2));
      final ghost = tester.getRect(find.byType(GhostMug));
      final last = tester.getRect(find.byType(ShelfMug).last);
      expect(ghost.left, greaterThanOrEqualTo(last.right));
      expect(ghost.bottom, closeTo(last.bottom, 14));
      // The same words as the button above the shelf.
      expect(find.text(Strings.addLabel), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.byType(GhostMug),
          matching: find.bySemanticsLabel(Strings.addLabel),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('a full last step puts the ghost mug alone on a new step', (
      tester,
    ) async {
      await pumpShelf(tester, store(ownedIds: ids.take(3).toList()));
      expect(find.byType(PencilPlank), findsNWidgets(2));
      expect(find.byType(GhostMug), findsOneWidget);
      expect(
        tester.getRect(find.byType(GhostMug)).top,
        greaterThan(tester.getRect(find.byType(ShelfMug).first).bottom),
      );
    });

    testWidgets('the ghost mug draws no layer that needs an offscreen pass', (
      tester,
    ) async {
      await pumpShelf(tester, store(ownedIds: ids));
      expect(find.byType(Opacity), findsNothing);
      expect(find.byType(ColorFiltered), findsNothing);
    });

    testWidgets('no owned mug shows the empty shelf', (tester) async {
      await pumpShelf(tester, fakeCollection());
      expect(find.text(Strings.addFirstTitle), findsOneWidget);
      expect(find.byType(PencilPlank), findsOneWidget);
      expect(find.byType(ShelfMug), findsNothing);
      expect(find.byKey(const ValueKey('shelf-add')), findsNothing);
      expect(find.byKey(const ValueKey('shelf-find')), findsNothing);
      await tester.tap(find.text(Strings.addListTitle));
      await tester.pumpAndSettle();
      expect(find.byType(FindScreen), findsOneWidget);
      expect(find.text(Strings.mugCount(mugs.length)), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(Strings.addFirstTitle), findsOneWidget);
    });

    testWidgets('the empty shelf offers the camera and the name in words', (
      tester,
    ) async {
      await pumpShelf(tester, fakeCollection());

      final title = tester.getRect(find.text(Strings.addFirstTitle));
      final camera = tester.getRect(find.byKey(const ValueKey('empty-camera')));
      final name = tester.getRect(find.byKey(const ValueKey('empty-name')));
      expect(find.text(Strings.addCameraTitle), findsOneWidget);
      expect(find.text(Strings.addListTitle), findsOneWidget);
      expect(title.bottom, lessThanOrEqualTo(camera.top));
      expect(camera.bottom, lessThanOrEqualTo(name.top));
      expect(camera.height, greaterThanOrEqualTo(56));
      expect(name.height, greaterThanOrEqualTo(56));
      expect(find.byType(PencilCard), findsNothing);
      expect(find.byType(GhostMug), findsOneWidget);
    });

    testWidgets('the add buttons wrap their words instead of cutting them', (
      tester,
    ) async {
      await pumpShelf(tester, fakeCollection());
      for (final label in [Strings.addCameraTitle, Strings.addListTitle]) {
        final text = tester.renderObject<RenderParagraph>(find.text(label));
        expect(text.didExceedMaxLines, isFalse, reason: label);
      }
    });

    testWidgets('the empty shelf has one step with a sleeping cat and dog', (
      tester,
    ) async {
      await pumpShelf(tester, fakeCollection());
      final critters = find.byType(PencilCritter);
      expect(critters, findsNWidgets(2));
      expect(
        [for (final c in tester.widgetList<PencilCritter>(critters)) c.kind],
        [PencilCritterKind.catSleeping, PencilCritterKind.dogSleeping],
      );
      expect(find.byType(PencilPlank), findsOneWidget);
      expect(tester.widget<PencilPlank>(find.byType(PencilPlank)).step, isTrue);
      // On the step, side by side, clear of every text.
      final step = tester.getRect(find.byType(PencilPlank));
      final buttons = tester.getRect(find.byKey(const ValueKey('empty-name')));
      for (final c in critters.evaluate()) {
        final box = tester.getRect(find.byWidget(c.widget));
        expect(box.bottom, lessThanOrEqualTo(step.bottom));
        expect(box.top, greaterThanOrEqualTo(buttons.bottom));
        expect(box.left, greaterThanOrEqualTo(step.left));
        expect(box.right, lessThanOrEqualTo(step.right));
      }
      expect(
        tester.getRect(critters.first).overlaps(tester.getRect(critters.last)),
        isFalse,
      );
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
      // Over the mouth of the mug, inside the width of its picture.
      final picture = tester.getRect(
        find.descendant(of: newest, matching: find.byType(MugPicture)),
      );
      final rect = tester.getRect(steam);
      expect(rect.left, greaterThanOrEqualTo(picture.left));
      expect(rect.right, lessThanOrEqualTo(picture.right));
      expect(rect.top, lessThan(picture.top));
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
      expect(find.text(Strings.addFirstTitle), findsOneWidget);
    });

    testWidgets('each step is one piece that stands up with the page', (
      tester,
    ) async {
      await pumpShelf(tester, store(ownedIds: ids));
      for (var row = 0; row < 2; row++) {
        final stand = find.descendant(
          of: find.byType(ShelfRow).at(row),
          matching: find.byType(StandUp),
        );
        expect(tester.widget<StandUp>(stand).depth, BookDepth.floor);
        expect(tester.widget<StandUp>(stand).order, row);
      }
      // The names are text: they never stand up.
      expect(
        find.descendant(
          of: find.byType(StandUp),
          matching: find.byType(ShelfName),
        ),
        findsNothing,
      );
    });

    testWidgets('a mark rebuilds only the row it is in, with 500 mugs', (
      tester,
    ) async {
      final many = [
        for (var i = 0; i < 500; i++) Mug(id: 'm$i', name: 'Mug $i'),
      ];
      final collection = fakeCollection(
        entries: {for (final m in many) m.id: owned()},
      );
      phone(tester);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: Catalog(version: 1, mugs: many)),
          collection: collection,
        ),
      );
      await tester.pumpAndSettle();
      final shown = tester.widgetList<ShelfRow>(find.byType(ShelfRow)).length;
      expect(shown, greaterThan(1));

      var rebuilt = 0;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        if (element.widget is ShelfRow) rebuilt++;
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      // One more copy of the first mug on the page.
      collection.value = CollectionState(
        entries: {...collection.value.entries, 'm0': owned(duplicates: 1)},
        loaded: true,
      );
      await tester.pump();
      expect(rebuilt, 1, reason: 'of $shown rows on screen');
      expect(find.text(Strings.copiesBadge(2)), findsOneWidget);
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
        expect(find.text(Strings.addFirstTitle), findsNothing);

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

      testWidgets('a filtered shelf has no ghost mug, the full one has', (
        tester,
      ) async {
        await openSeries(tester, store(ownedIds: ids), 'Sea Breeze');
        expect(find.byType(GhostMug), findsNothing);
        await tester.tap(find.byKey(const ValueKey('series-filter')));
        await tester.pumpAndSettle();
        expect(find.byType(GhostMug), findsOneWidget);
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

  testWidgets('with big text the steps and names still fit: no overflow, '
      'and the page scrolls from the top', (tester) async {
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
}
