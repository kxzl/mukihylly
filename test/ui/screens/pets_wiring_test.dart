// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/overview/series_plank.dart';
import 'package:mukihylly/ui/widgets/pet_critter.dart';

import '../../helpers/fake_catalog.dart';

/// The pets on their pages: the cat and the dog on the empty shelf, the dog
/// on the Overview step, each a labelled button of at least 48 dp.
void main() {
  setUp(() {
    BookGag.enabled = true;
    BookGag.now = () => DateTime(2026, 6, 1, 12);
  });
  tearDown(() {
    BookGag.enabled = null;
    BookGag.now = DateTime.now;
    BookGag.turns = 0;
  });

  Future<void> pump(
    WidgetTester tester,
    CollectionStore store,
    String route, {
    Finder? until,
    int? turn,
  }) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(store.dispose);
    // The route that opens the page raises the turn count: try the turn that
    // picks the spot, as it is and one lower.
    for (final start in [turn ?? 0, (turn ?? 1) - 1]) {
      BookGag.turns = start;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store,
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(route);
      await tester.pumpAndSettle();
      if (until == null || until.evaluate().isNotEmpty) break;
    }
  }

  testWidgets('the empty shelf has a cat and a dog, and a tap wakes each', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester, fakeCollection(), AppRoutes.shelf);
    final cat = find.bySemanticsLabel(Strings.petCatLabel);
    final dog = find.bySemanticsLabel(Strings.petDogLabel);
    expect(cat, findsOneWidget);
    expect(dog, findsOneWidget);
    for (final pet in [cat, dog]) {
      final size = tester.getSize(pet);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
    // The two do not overlap and both stand on the one step.
    expect(tester.getRect(cat).overlaps(tester.getRect(dog)), isFalse);
    final critters = find.byType(PencilCritter);
    expect(critters, findsNWidgets(2));
    await tester.tap(cat);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      tester
          .widgetList<PencilCritter>(critters)
          .where((c) => c.kind == PencilCritterKind.catSleeping)
          .single
          .pose,
      1,
    );
    await tester.pumpAndSettle();
    handle.dispose();
  });

  testWidgets('the Overview step can have a sitting dog that moves on a tap', (
    tester,
  ) async {
    final turn = [
      for (var t = 1; t <= 400; t++)
        if (BookGag.pick('overview', t, const [
              SeriesRow.seriesStepSpot,
              SeriesRow.seriesDogSpot,
            ]) ==
            SeriesRow.seriesDogSpot)
          t,
    ].first;
    final store = fakeCollection(
      entries: {
        'vd-1991-lantern': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 1, 1),
        ),
      },
    );
    await pump(
      tester,
      store,
      AppRoutes.overview,
      until: find.byType(PetCritter),
      turn: turn,
    );
    final dog = find.byType(PetCritter);
    expect(dog, findsOneWidget);
    expect(
      tester.widget<PencilCritter>(find.byType(PencilCritter)).kind,
      PencilCritterKind.dogSitting,
    );
    // A screen reader finds the dog on its own, not in the series' words.
    final semantics = tester.ensureSemantics();
    await tester.pumpAndSettle();
    final node = find.semantics.byLabel(
      RegExp('^${RegExp.escape(Strings.petDogLabel)}\$'),
    );
    expect(node, findsOne);
    // The finder also sees nodes the platform never gets.
    expect(node.evaluate().single.isMergedIntoParent, isFalse);
    tester.semantics.tap(node);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.widget<PencilCritter>(find.byType(PencilCritter)).pose, 1);
    await tester.pumpAndSettle();
    expect(find.byType(PetCritter), findsOneWidget);
    semantics.dispose();
    await tester.tap(dog);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.widget<PencilCritter>(find.byType(PencilCritter)).pose, 1);
    // A tap on the dog does not open the series row it stands on.
    await tester.pumpAndSettle();
    expect(find.byType(PetCritter), findsOneWidget);
  });
}
