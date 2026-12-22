// The copies tower: a pyramid of paper mugs under "How many".
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/copies_tower.dart';

import '../../helpers/fake_catalog.dart';

void main() {
  group('rows', () {
    test('none below three copies', () {
      for (final n in [0, 1, 2]) {
        expect(CopiesTower.rowsFor(n), isEmpty);
      }
    });

    test('three is two under one, six is a pyramid of three rows', () {
      expect(CopiesTower.rowsFor(3), [2, 1]);
      expect(CopiesTower.rowsFor(6), [3, 2, 1]);
      expect(CopiesTower.rowsFor(10), [4, 3, 2, 1]);
    });

    test('in between it fills from the bottom, and never past ten mugs', () {
      expect(CopiesTower.rowsFor(4), [3, 1]);
      expect(CopiesTower.rowsFor(7), [4, 3]);
      for (var n = 0; n <= 99; n++) {
        final rows = CopiesTower.rowsFor(n);
        final mugs = rows.fold<int>(0, (a, b) => a + b);
        expect(mugs, lessThanOrEqualTo(CopiesTower.maxMugs));
        if (n >= 3) expect(mugs, n < 10 ? n : 10);
      }
    });
  });

  group('on the mug page', () {
    /// Opens the page of a mug with [total] mugs in all.
    Future<void> open(
      WidgetTester tester,
      int total, {
      UiSize size = UiSize.normal,
    }) async {
      tester.view
        ..physicalSize = const Size(400, 1400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: fakeCollection(
            settings: AppSettings(uiSize: size),
            entries: {
              'vd-1991-lantern': CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026, 12, 1),
                duplicates: total - 1,
              ),
            },
          ),
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(AppRoutes.mug('vd-1991-lantern'));
      await tester.pumpAndSettle();
    }

    int mugs(WidgetTester tester) => find
        .descendant(
          of: find.byType(CopiesTower),
          matching: find.byType(PencilIcon),
        )
        .evaluate()
        .length;

    testWidgets('two mugs: no tower', (tester) async {
      await open(tester, 2);
      expect(find.byType(CopiesTower), findsNothing);
    });

    testWidgets('three mugs: three paper mugs, as many as the number', (
      tester,
    ) async {
      await open(tester, 3);
      expect(mugs(tester), 3);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('how-many'))).data,
        '3',
      );
      expect(find.byType(PencilCritter), findsNothing);
    });

    testWidgets('six mugs: six mugs; the plus button grows it', (tester) async {
      await open(tester, 6);
      expect(mugs(tester), 6);
      await tester.ensureVisible(find.byKey(const ValueKey('copies-more')));
      await tester.tap(find.byKey(const ValueKey('copies-more')));
      await tester.pumpAndSettle();
      expect(mugs(tester), 7);
    });

    testWidgets('ten: ten mugs and the cat on top; twelve stays ten', (
      tester,
    ) async {
      await open(tester, 10);
      expect(mugs(tester), 10);
      expect(
        find.descendant(
          of: find.byType(CopiesTower),
          matching: find.byType(PencilCritter),
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await open(tester, 12);
      expect(mugs(tester), 10);
      expect(tester.takeException(), isNull);
    });

    for (final size in UiSize.values) {
      testWidgets('ten mugs fit at ${size.name} size', (tester) async {
        await open(tester, 10, size: size);
        expect(mugs(tester), 10);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('it takes no touch and says nothing to a screen reader', (
      tester,
    ) async {
      await open(tester, 6);
      expect(
        find.descendant(
          of: find.byType(CopiesTower),
          matching: find.byType(ExcludeSemantics),
        ),
        findsWidgets,
      );
    });
  });
}
