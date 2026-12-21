// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/about_screen.dart';
import 'package:mukihylly/ui/screens/shelf/home_gags.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_mug.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_view.dart';
import 'package:mukihylly/ui/screens/thanks/text_card.dart';
import 'package:mukihylly/ui/widgets/pet_critter.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

/// Where a critter lands must not be on printed text (art pass, finding 6):
/// for every gag spot of Shelf, Not yet owned and About, force the page to
/// pick it, then check that the critter stands on a piece of the page (a
/// step, a heart disc, the doodle) and that its paper overlaps no text.

/// The first page change at which [pageKey] picks [spot].
int turnFor(String pageKey, List<BookGagSpot> spots, BookGagSpot spot) => [
  for (var t = 1; t <= 400; t++)
    if (BookGag.pick(pageKey, t, spots) == spot) t,
].first;

/// Every text on screen that is not offstage, as a rect on the screen.
Map<String, Rect> printedText() {
  final out = <String, Rect>{};
  final root = TestWidgetsFlutterBinding.instance.rootElement!.renderObject!;
  for (final object in _allBelow(root)) {
    if (object is! RenderParagraph || !object.attached) continue;
    var hidden = false;
    for (RenderObject? p = object.parent; p != null; p = p.parent) {
      if (p is RenderOffstage && p.offstage) hidden = true;
    }
    final text = object.text.toPlainText();
    if (hidden || text.trim().isEmpty) continue;
    out['$text#${out.length}'] = MatrixUtils.transformRect(
      object.getTransformTo(null),
      Offset.zero & object.size,
    );
  }
  return out;
}

Iterable<RenderObject> _allBelow(RenderObject root) sync* {
  yield root;
  final children = <RenderObject>[];
  root.visitChildren(children.add);
  for (final c in children) {
    yield* _allBelow(c);
  }
}

/// The critter's own paper is clear of every text.
void expectClearOfText(WidgetTester tester, Finder critter) {
  final c = tester.getRect(critter).deflate(PencilPopUp.dieCutMargin + 2);
  final texts = printedText();
  expect(texts.length, greaterThan(3), reason: 'the check sees the texts');
  for (final MapEntry(:key, :value) in texts.entries) {
    expect(value.overlaps(c), isFalse, reason: 'critter over "$key"');
  }
}

void main() {
  setUp(() {
    BookGag.enabled = true;
    // By day: late at night the cat is picked every time.
    BookGag.now = () => DateTime(2026, 6, 1, 12);
  });
  tearDown(() {
    BookGag.enabled = null;
    BookGag.now = DateTime.now;
    BookGag.turns = 0;
  });

  CollectionStore fourOwned() => fakeCollection(
    entries: {
      for (final id in [
        'vd-1998-kettle',
        'sb-2005-lighthouse',
        'vd-1991-lantern',
        'sb-2009-sailboat',
      ])
        id: CollectionEntry(mark: Mark.owned, added: DateTime(2026, 1, 1)),
    },
  );

  Future<void> pumpHome(WidgetTester tester, CollectionStore store) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
      ),
    );
    await tester.pumpAndSettle();
  }

  const shelfSpots = [
    HomeGags.shelfBird,
    HomeGags.shelfCat,
    HomeGags.shelfDog,
    HomeGags.shelfHedgehog,
  ];
  const missingSpots = [HomeGags.missingHeart, HomeGags.missingFox];

  testWidgets('Shelf: the bird perches on a step of its own, over no mug', (
    tester,
  ) async {
    BookGag.turns = turnFor('shelf', shelfSpots, HomeGags.shelfBird);
    await pumpHome(tester, fourOwned());

    final bird = find.byType(PencilCritter);
    expect(bird, findsOneWidget);
    expect(tester.widget<PencilCritter>(bird).kind, PencilCritterKind.bird);
    // Standing on the last step, below the mugs' two.
    final steps = find.byType(PencilPlank);
    expect(steps, findsNWidgets(3));
    final perch = tester.getRect(steps.last);
    final rect = tester.getRect(bird);
    expect(perch.top, greaterThan(tester.getRect(steps.at(1)).bottom));
    expect(rect.bottom, lessThanOrEqualTo(perch.bottom));
    expect(rect.bottom, greaterThan(perch.top));
    expect(rect.size, const Size(62, 62), reason: '1.3 times the 48 dp bird');
    // It hides no mug the user owns.
    for (final mug in find.byType(ShelfMug).evaluate()) {
      final box = tester.getRect(find.byWidget(mug.widget));
      expect(box.overlaps(rect), isFalse, reason: 'bird over a mug');
    }
    expectClearOfText(tester, bird);
  });

  testWidgets('Shelf: the cat sleeps on a step of its own, not on bare paper', (
    tester,
  ) async {
    BookGag.turns = turnFor('shelf', shelfSpots, HomeGags.shelfCat);
    await pumpHome(tester, fourOwned());

    final cat = find.byType(PencilCritter);
    expect(cat, findsOneWidget);
    expect(
      tester.widget<PencilCritter>(cat).kind,
      PencilCritterKind.catSleeping,
    );
    // The last of the three steps is the cat's, below the mugs' two, and the
    // cat's feet are inside it.
    final steps = find.byType(PencilPlank);
    expect(steps, findsNWidgets(3));
    final perch = tester.getRect(steps.last);
    final rect = tester.getRect(cat);
    expect(perch.top, greaterThan(tester.getRect(steps.at(1)).bottom));
    expect(rect.bottom, lessThanOrEqualTo(perch.bottom));
    expect(rect.bottom, greaterThan(perch.top));
    expect(rect.left, greaterThanOrEqualTo(perch.left));
    expect(rect.right, lessThanOrEqualTo(perch.right));
    expectClearOfText(tester, cat);
    // The step casts its own shadow (not the cat's), and has its floor
    // shadow like the others: two rows and the perch.
    expect(find.byType(StepContactShadow), findsNWidgets(3));
    expect(
      find.descendant(
        of: find.ancestor(of: steps.last, matching: find.byType(StandUp)).first,
        matching: find.byType(PencilCritter),
      ),
      findsNothing,
      reason: 'the step stands in a piece of its own',
    );
  });

  testWidgets('Shelf: the dog sleeps on its own step and wakes on a tap', (
    tester,
  ) async {
    BookGag.turns = turnFor('shelf', shelfSpots, HomeGags.shelfDog);
    await pumpHome(tester, fourOwned());

    final dog = find.byType(PencilCritter);
    expect(dog, findsOneWidget);
    expect(
      tester.widget<PencilCritter>(dog).kind,
      PencilCritterKind.dogSleeping,
    );
    final steps = find.byType(PencilPlank);
    final perch = tester.getRect(steps.last);
    final rect = tester.getRect(dog);
    expect(perch.top, greaterThan(tester.getRect(steps.at(1)).bottom));
    expect(rect.bottom, lessThanOrEqualTo(perch.bottom));
    expect(rect.left, greaterThanOrEqualTo(perch.left));
    expect(rect.right, lessThanOrEqualTo(perch.right));
    expectClearOfText(tester, dog);
    // The gag takes taps: the dog twitches an ear.
    await tester.tap(dog);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.widget<PencilCritter>(dog).pose, 1);
    await tester.pumpAndSettle();
    expect(tester.widget<PencilCritter>(dog).pose, 0);
  });

  testWidgets('Shelf: the hedgehog stands on its own step and curls on a tap', (
    tester,
  ) async {
    BookGag.turns = turnFor('shelf', shelfSpots, HomeGags.shelfHedgehog);
    await pumpHome(tester, fourOwned());

    final pet = find.byType(PencilCritter);
    expect(pet, findsOneWidget);
    expect(tester.widget<PencilCritter>(pet).kind, PencilCritterKind.hedgehog);
    final steps = find.byType(PencilPlank);
    expect(steps, findsNWidgets(3));
    final perch = tester.getRect(steps.last);
    final rect = tester.getRect(pet);
    expect(perch.top, greaterThan(tester.getRect(steps.at(1)).bottom));
    expect(rect.bottom, lessThanOrEqualTo(perch.bottom));
    expect(rect.bottom, greaterThan(perch.top));
    expect(rect.left, greaterThanOrEqualTo(perch.left));
    expect(rect.right, lessThanOrEqualTo(perch.right));
    for (final mug in find.byType(ShelfMug).evaluate()) {
      expect(tester.getRect(find.byWidget(mug.widget)).overlaps(rect), isFalse);
    }
    expectClearOfText(tester, pet);
    // A tap curls it into a ball, once; it walks again and does not loop.
    final start = tester.getTopLeft(pet);
    await tester.tap(pet);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.widget<PencilCritter>(pet).pose, 1, reason: 'a ball');
    await tester.pump(const Duration(milliseconds: 350));
    expect((tester.getTopLeft(pet) - start).dx.abs(), closeTo(4, 0.5));
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.widget<PencilCritter>(pet).pose, 2, reason: 'sniffs');
    await tester.pumpAndSettle();
    expect(tester.widget<PencilCritter>(pet).pose, 0);
    expect(tester.getTopLeft(pet), start);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('Shelf: a tap on the bird perch opens no mug', (tester) async {
    BookGag.turns = turnFor('shelf', shelfSpots, HomeGags.shelfBird);
    await pumpHome(tester, fourOwned());
    await tester.tap(find.byType(PencilCritter));
    await tester.pumpAndSettle();
    expect(find.byType(PencilCritter), findsOneWidget);
    expect(find.text(Strings.tabShelf), findsWidgets, reason: 'still Home');
  });

  for (final (width, scale) in [
    (800.0, 1.0),
    (411.0, 1.0),
    (411.0, 1.3),
    (360.0, 1.0),
    (360.0, 1.3),
  ]) {
    testWidgets(
      'Not yet owned: the bird perches on the first heart disc, over no text '
      '(${width.round()} dp wide, text x$scale)',
      (tester) async {
        tester.view.physicalSize = Size(width, 1100);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final store = fakeCollection();
        addTearDown(store.dispose);
        // The page change count rises by the route that opens the tab: try
        // the turn that picks the spot, as it is and one lower.
        final turn = turnFor('missing', missingSpots, HomeGags.missingHeart);
        for (final start in [turn, turn - 1]) {
          BookGag.turns = start;
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            MukihyllyApp(
              repository: fakeRepository(catalog: fixtureCatalog()),
              collection: store,
            ),
          );
          tester
              .state<NavigatorState>(find.byType(Navigator))
              .pushReplacementNamed(AppRoutes.missing);
          await tester.pumpAndSettle();
          if (find.byType(PencilCritter).evaluate().isNotEmpty) break;
        }

        final bird = find.byType(PencilCritter);
        expect(bird, findsOneWidget);
        expect(tester.widget<PencilCritter>(bird).kind, PencilCritterKind.bird);
        // On the heart disc of the first row, not on its mug or its name.
        final heart = tester.getRect(find.byKey(const ValueKey('wish-alpha')));
        final rect = tester.getRect(bird);
        expect(rect.bottom, closeTo(heart.top + 6, 2));
        expect(rect.center.dx, closeTo(heart.center.dx, 2));
        expect(find.text(Strings.mugCount(4)), findsOneWidget);
        expectClearOfText(tester, bird);
      },
    );
  }

  Future<void> pumpMissing(
    WidgetTester tester, {
    double width = 360,
    double scale = 1,
    BookGagSpot? spot,
    bool reduced = false,
  }) async {
    tester.view.physicalSize = Size(width, 740);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    if (reduced) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
    }
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final store = fakeCollection();
    addTearDown(store.dispose);
    final turn = turnFor('missing', missingSpots, spot ?? HomeGags.missingFox);
    for (final start in [turn, turn - 1]) {
      BookGag.turns = start;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: fixtureCatalog()),
          collection: store,
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(AppRoutes.missing);
      await tester.pumpAndSettle();
      if (find.byType(PencilCritter).evaluate().isNotEmpty) break;
    }
  }

  testWidgets('Not yet owned: the fox peeks over the edge of the scene, at '
      'the right, clear of the search field', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpMissing(tester);

    final fox = find.byType(PencilCritter);
    expect(fox, findsOneWidget);
    expect(tester.widget<PencilCritter>(fox).kind, PencilCritterKind.fox);
    final rect = tester.getRect(find.byType(PetCritter));
    final search = tester.getRect(find.byKey(const ValueKey('missing-search')));
    // Its chin is hidden behind the edge: the head stands on the crease, just
    // above the search field, at the right of the page.
    expect(rect.bottom, lessThanOrEqualTo(search.top));
    expect(rect.top, greaterThan(70), reason: 'below the sign and ribbon');
    expect(rect.center.dx, greaterThan(360 / 2));
    expect(rect.right, lessThanOrEqualTo(360));
    expectClearOfText(tester, fox);
    // A labelled button of at least 48 dp.
    final label = find.bySemanticsLabel(Strings.petFoxLabel);
    expect(label, findsOneWidget);
    final box = tester.getSemantics(label).rect;
    expect(box.width, greaterThanOrEqualTo(48));
    expect(box.height, greaterThanOrEqualTo(48));
    handle.dispose();
  });

  testWidgets('Not yet owned: a tap makes the fox smile and duck, for good', (
    tester,
  ) async {
    await pumpMissing(tester);
    final fox = find.byType(PencilCritter);
    expect(find.byType(PencilCritter), findsOneWidget);
    await tester.tap(fox);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<PencilCritter>(fox).pose, 1, reason: 'a smile');
    await tester.pumpAndSettle();
    expect(find.byType(PencilCritter), findsNothing, reason: 'ducked');
    expect(find.bySemanticsLabel(Strings.petFoxLabel), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('Not yet owned: reduced motion shows the fox still and a tap '
      'fades it out', (tester) async {
    await pumpMissing(tester, reduced: true);
    final fox = find.byType(PencilCritter);
    expect(fox, findsOneWidget);
    expect(tester.widget<PencilCritter>(fox).pose, 0);
    final before = tester.getRect(fox);
    await tester.tap(fox);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(tester.getRect(fox), before, reason: 'it does not move');
    expect(tester.widget<PencilCritter>(fox).pose, 0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(PencilCritter), findsNothing);
  });

  testWidgets('Not yet owned: the other pick still shows the heart bird and '
      'no fox', (tester) async {
    await pumpMissing(tester, spot: HomeGags.missingHeart);
    final critters = find.byType(PencilCritter);
    expect(critters, findsOneWidget);
    expect(tester.widget<PencilCritter>(critters).kind, PencilCritterKind.bird);
  });

  testWidgets('Not yet owned: with large text the scene is too short for the '
      'fox and it stays away', (tester) async {
    await pumpMissing(tester, scale: 1.6);
    expect(find.byType(PetCritter), findsNothing);
  });

  testWidgets('About: the bird perches on the doodle', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    BookGag.turns = turnFor('sub:${Strings.aboutTitle}', const [
      TextGags.doodle,
    ], TextGags.doodle);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const AboutScreen()),
    );
    await tester.pumpAndSettle();

    final bird = find.byType(PencilCritter);
    expect(bird, findsOneWidget);
    final doodle = tester.getRect(find.byType(PencilDoodleSticker));
    final rect = tester.getRect(bird);
    expect(rect.bottom, closeTo(doodle.top + 6, 2));
    expect(rect.left, greaterThanOrEqualTo(doodle.left));
    expect(rect.right, lessThanOrEqualTo(doodle.right));
    expectClearOfText(tester, bird);
  });
}
