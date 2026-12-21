// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/logic/shelf_whimsy.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/motion/squirrel_plan.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart' show StepPainter;
import 'package:mukihylly/ui/screens/shelf/shelf_mug.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_plant.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_squirrel.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_view.dart';

import '../../../helpers/fake_catalog.dart';

/// The shelf's whimsy: the plant that grows with the collection, the season
/// on the steps and the squirrel that welcomes a new mug.
void main() {
  setUp(() {
    BookGag.enabled = false;
    ShelfSeason.now = () => DateTime(2026, 7, 1);
  });
  tearDown(() {
    BookGag.enabled = null;
    ShelfSeason.now = DateTime.now;
  });

  Catalog catalogOf(int n) => Catalog(
    version: 1,
    mugs: [for (var i = 0; i < n; i++) Mug(id: 'g$i', name: 'Mug ${i + 1}')],
  );

  CollectionStore storeOf(
    int owned, {
    DateTime? added,
    AppSettings settings = const AppSettings(),
  }) => fakeCollection(
    entries: {
      for (var i = 0; i < owned; i++)
        'g$i': CollectionEntry(
          mark: Mark.owned,
          added: added ?? DateTime(2026, 1, 1),
        ),
    },
    settings: settings,
  );

  Future<void> open(
    WidgetTester tester,
    CollectionStore store, {
    int mugs = 12,
    bool settle = true,
    double height = 800,
  }) async {
    tester.view
      ..physicalSize = Size(400, height)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: catalogOf(mugs)),
        collection: store,
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  Finder plant() => find.byWidgetPredicate(
    (w) => w is PencilWhimsy && w.kind == WhimsyKind.plant,
  );

  int pose(WidgetTester tester) => tester.widget<PencilWhimsy>(plant()).pose;

  group('plant', () {
    testWidgets('is a sprout with the first mug', (tester) async {
      await open(tester, storeOf(1));
      expect(find.byType(ShelfPlant), findsOneWidget);
      expect(pose(tester), 0);
    });

    testWidgets('is not on an empty shelf', (tester) async {
      await open(tester, storeOf(0));
      expect(find.byType(ShelfPlant), findsNothing);
    });

    for (final (owned, leaves) in [(9, 0), (10, 1), (35, 3), (100, 10)]) {
      testWidgets('has $leaves leaves for $owned mugs', (tester) async {
        final store = storeOf(
          owned,
          settings: AppSettings(plantLeaves: leaves),
        );
        await open(tester, store, mugs: owned);
        await tester.scrollUntilVisible(
          plant(),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(pose(tester), leaves);
        // Already shown: nothing grows, the setting stays.
        expect(store.value.settings.plantLeaves, leaves);
      });
    }

    testWidgets('a new leaf unfolds once and is remembered', (tester) async {
      final store = storeOf(10);
      await open(tester, store, settle: false, height: 2000);
      await tester.pump(const Duration(milliseconds: 100));
      // Mid-unfold: the plant is on its new leaf and swells from the stem.
      expect(pose(tester), 1);
      final scale = tester
          .widgetList<Transform>(
            find.ancestor(of: plant(), matching: find.byType(Transform)),
          )
          .map((t) => t.transform.getMaxScaleOnAxis());
      expect(scale.any((s) => s != 1), isTrue);
      await tester.pumpAndSettle();
      expect(store.value.settings.plantLeaves, 1);
      // It does not unfold again: a rebuild shows it at rest.
      await tester.pump(const Duration(seconds: 1));
      final rest = tester
          .widgetList<Transform>(
            find.ancestor(of: plant(), matching: find.byType(Transform)),
          )
          .map((t) => t.transform.getMaxScaleOnAxis());
      expect(rest.every((s) => s == 1), isTrue);
    });

    testWidgets('under reduced motion the new leaf is just there', (
      tester,
    ) async {
      final store = storeOf(
        10,
        settings: const AppSettings(motion: MotionSetting.reduced),
      );
      await open(tester, store, settle: false, height: 2000);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      expect(pose(tester), 1);
      final scale = tester
          .widgetList<Transform>(
            find.ancestor(of: plant(), matching: find.byType(Transform)),
          )
          .map((t) => t.transform.getMaxScaleOnAxis());
      expect(scale.every((s) => s == 1), isTrue);
      await tester.pumpAndSettle();
      expect(store.value.settings.plantLeaves, 1);
    });

    testWidgets('is scenery: no tap, nothing for a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, storeOf(5, settings: const AppSettings()));
      expect(
        find.ancestor(of: plant(), matching: find.byType(ExcludeSemantics)),
        findsWidgets,
      );
      final node = tester.getSemantics(find.byType(ShelfPlant));
      // The plant's box carries no label, no action and no child node.
      expect(node.label, isEmpty);
      expect(node.getSemanticsData().actions, 0);
      handle.dispose();
    });
  });

  group('season', () {
    Finder dresses() => find.byType(PencilStepDress);

    for (final (name, date, kind) in [
      ('snow in winter', DateTime(2027, 1, 15), WhimsyKind.snow),
      ('anemones in spring', DateTime(2027, 5, 1), WhimsyKind.spring),
      ('leaves in autumn', DateTime(2026, 10, 5), WhimsyKind.leaves),
    ]) {
      testWidgets(name, (tester) async {
        ShelfSeason.now = () => date;
        await open(tester, storeOf(4), mugs: 4);
        // Two rows of mugs, and the plant's step.
        expect(dresses(), findsNWidgets(3));
        for (final d in tester.widgetList<PencilStepDress>(dresses())) {
          expect(d.kind, kind);
        }
      });
    }

    testWidgets('summer and March leave the steps bare', (tester) async {
      await open(tester, storeOf(4), mugs: 4);
      expect(dresses(), findsNothing);
    });

    testWidgets('lies under the mugs and never over the front lip', (
      tester,
    ) async {
      ShelfSeason.now = () => DateTime(2027, 1, 15);
      await open(tester, storeOf(3), mugs: 3);
      final row = find.byType(ShelfRow).first;
      final order = tester.allElements.toList();
      final dress = order.indexWhere((e) => e.widget is PencilStepDress);
      final mug = order.indexWhere((e) => e.widget is ShelfMug);
      // Painted before the mugs, so the mugs stand over it.
      expect(dress, lessThan(mug));
      final dressRect = tester.getRect(
        find.descendant(of: row, matching: find.byType(PencilStepDress)),
      );
      final step = tester.getRect(
        find.descendant(of: row, matching: find.byType(PencilPlank)),
      );
      expect(dressRect.left, greaterThan(step.left));
      expect(dressRect.right, lessThan(step.right));
      // The drift ends on the crease: its box reaches the pencil line's
      // margin past it, not the lip (which is StepPainter.lip tall).
      final crease = step.bottom - 1.5 - StepPainter.lip;
      expect(dressRect.bottom - 1.5, lessThanOrEqualTo(crease + 0.01));
      expect(dressRect.top, greaterThanOrEqualTo(step.top));
    });

    testWidgets('lies under the ghost mug too, on the last step', (
      tester,
    ) async {
      ShelfSeason.now = () => DateTime(2027, 1, 15);
      // Three mugs fill a step: the ghost mug stands alone on the next.
      await open(tester, storeOf(3), mugs: 3);
      final ghostRow = find.byType(ShelfRow).last;
      expect(tester.widget<ShelfRow>(ghostRow).ghost, isTrue);
      expect(
        find.descendant(of: ghostRow, matching: find.byType(PencilStepDress)),
        findsOneWidget,
      );
    });

    testWidgets('is not for a screen reader and takes no tap', (tester) async {
      ShelfSeason.now = () => DateTime(2027, 1, 15);
      await open(tester, storeOf(3), mugs: 3);
      final any = dresses().first;
      expect(
        find.ancestor(of: any, matching: find.byType(ExcludeSemantics)),
        findsWidgets,
      );
      expect(
        find.ancestor(of: any, matching: find.byType(IgnorePointer)),
        findsWidgets,
      );
    });
  });

  group('squirrel', () {
    Finder squirrel() => find.byType(ShelfSquirrel);

    testWidgets('greets a mug added today, once, and is gone', (tester) async {
      ShelfSeason.now = () => DateTime(2026, 12, 21, 18);
      final store = storeOf(4, added: DateTime(2026, 12, 21));
      await open(tester, store, mugs: 4, settle: false);
      await tester.pump();
      expect(squirrel(), findsOneWidget);
      // The visit is written down at once.
      expect(store.value.settings.squirrelVisit, DateTime(2026, 12, 21, 18));
      await tester.pump(const Duration(milliseconds: 100));
      final slide = tester
          .widgetList<Transform>(
            find.descendant(of: squirrel(), matching: find.byType(Transform)),
          )
          .any((t) => t.transform.getTranslation().y > 0);
      expect(slide, isTrue);
      await tester.pump(const Duration(milliseconds: 600));
      final bites = tester.widget<PencilWhimsy>(
        find.descendant(of: squirrel(), matching: find.byType(PencilWhimsy)),
      );
      expect(bites.kind, WhimsyKind.squirrel);
      await tester.pump(Duration(milliseconds: const SquirrelPlan().total));
      await tester.pumpAndSettle();
      expect(squirrel(), findsNothing);
      // Never again that day, even after a rebuild or a new start.
      await open(tester, store, mugs: 4);
      expect(squirrel(), findsNothing);
    });

    testWidgets('sits by the newest mug, in its own row', (tester) async {
      ShelfSeason.now = () => DateTime(2026, 12, 21);
      final entries = {
        for (var i = 0; i < 6; i++)
          'g$i': CollectionEntry(
            mark: Mark.owned,
            added: i == 4 ? DateTime(2026, 12, 21) : DateTime(2026, 6, 1),
          ),
      };
      final store = fakeCollection(entries: entries);
      await open(tester, store, mugs: 6, settle: false);
      await tester.pump();
      final mug = tester.getRect(
        find.byWidgetPredicate((w) => w is ShelfMug && w.mug.id == 'g4'),
      );
      final at = tester.getRect(squirrel());
      expect(at.overlaps(mug), isTrue);
      expect(squirrel(), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('does not come for an old mug, or after today\'s visit', (
      tester,
    ) async {
      ShelfSeason.now = () => DateTime(2026, 12, 21);
      await open(tester, storeOf(4, added: DateTime(2026, 12, 10)), mugs: 4);
      expect(squirrel(), findsNothing);
      final visited = storeOf(
        4,
        added: DateTime(2026, 12, 21),
        settings: AppSettings(squirrelVisit: DateTime(2026, 12, 20)),
      );
      await open(tester, visited, mugs: 4, settle: false);
      await tester.pump();
      expect(squirrel(), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('under reduced motion it stands still, then fades', (
      tester,
    ) async {
      ShelfSeason.now = () => DateTime(2026, 12, 21);
      final store = storeOf(
        4,
        added: DateTime(2026, 12, 21),
        settings: const AppSettings(motion: MotionSetting.reduced),
      );
      await open(tester, store, mugs: 4, settle: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(squirrel(), findsOneWidget);
      Iterable<Transform> moved() => tester
          .widgetList<Transform>(
            find.descendant(of: squirrel(), matching: find.byType(Transform)),
          )
          .where((t) => t.transform.getTranslation().y != 0);
      await tester.pump(const Duration(milliseconds: 1000));
      expect(moved(), isEmpty);
      expect(
        tester
            .widget<PencilWhimsy>(
              find.descendant(
                of: squirrel(),
                matching: find.byType(PencilWhimsy),
              ),
            )
            .pose,
        1,
      );
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();
      expect(squirrel(), findsNothing);
    });

    testWidgets('is a decoration: no tap, nothing for a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      ShelfSeason.now = () => DateTime(2026, 12, 21);
      await open(
        tester,
        storeOf(4, added: DateTime(2026, 12, 21)),
        mugs: 4,
        settle: false,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.ancestor(of: squirrel(), matching: find.byType(IgnorePointer)),
        findsWidgets,
      );
      expect(
        find.descendant(of: squirrel(), matching: find.byType(Semantics)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: squirrel(),
          matching: find.byType(ExcludeSemantics),
        ),
        findsWidgets,
      );
      await tester.pumpAndSettle();
      handle.dispose();
    });
  });
}
