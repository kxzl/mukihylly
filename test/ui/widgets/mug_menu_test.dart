import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_mug.dart';
import 'package:mukihylly/ui/widgets/long_press_hint.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

CollectionEntry entry(Mark mark) =>
    CollectionEntry(mark: mark, added: DateTime(2026, 12, 1));

Future<CollectionStore> pumpRoute(
  WidgetTester tester,
  String route,
  CollectionStore store,
) async {
  tester.view.physicalSize = const Size(400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog()),
      collection: store,
    ),
  );
  // The app opens on the Shelf; replacing it would count its hint twice.
  if (route != AppRoutes.shelf) {
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(route);
  }
  await tester.pumpAndSettle();
  return store;
}

Future<void> longPress(WidgetTester tester, Finder finder) async {
  await tester.longPress(finder);
  await tester.pumpAndSettle();
}

/// The sign of a sub-page, by its text (a mug page carries the mug's name).
Finder signTitle(String name) =>
    find.byWidgetPredicate((w) => w is PencilSignTitle && w.text == name);

void main() {
  group('on the Shelf', () {
    testWidgets('the menu is one paper card per action, no Material sheet', (
      tester,
    ) async {
      await pumpRoute(
        tester,
        AppRoutes.shelf,
        fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      await longPress(tester, find.text('Alpha Mug'));

      for (final label in [
        Strings.menuMoveToWishlist,
        Strings.menuRemoveOwned,
      ]) {
        final card = find.ancestor(
          of: find.text(label),
          matching: find.byType(PencilCard),
        );
        expect(card, findsOneWidget, reason: label);
        expect(tester.widget<PencilCard>(card).semanticLabel, label);
      }
      final material = tester.widget<Material>(
        find
            .ancestor(
              of: find.byType(PencilCard).first,
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color?.a, 0);
      expect(material.elevation, 0);
    });

    testWidgets('an owned mug offers move to wishlist and remove', (
      tester,
    ) async {
      final store = await pumpRoute(
        tester,
        AppRoutes.shelf,
        fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      await longPress(tester, find.text('Alpha Mug'));

      expect(find.text(Strings.menuMoveToWishlist), findsOneWidget);
      expect(find.text(Strings.menuRemoveOwned), findsOneWidget);
      expect(find.text(Strings.menuMarkOwned), findsNothing);

      await tester.tap(find.text(Strings.menuMoveToWishlist));
      await tester.pumpAndSettle();
      expect(store.value.markOf('alpha'), Mark.wishlist);
      expect(find.byType(ShelfMug), findsNothing);
    });

    testWidgets('remove clears the mark', (tester) async {
      final store = await pumpRoute(
        tester,
        AppRoutes.shelf,
        fakeCollection(
          entries: {'alpha': entry(Mark.owned), 'beta': entry(Mark.owned)},
        ),
      );
      await longPress(tester, find.text('Alpha Mug'));
      await tester.tap(find.text(Strings.menuRemoveOwned));
      await tester.pumpAndSettle();

      expect(store.value.markOf('alpha'), isNull);
      expect(store.value.markOf('beta'), Mark.owned);
      expect(find.text('Alpha Mug'), findsNothing);
      expect(find.text('Beta Mug'), findsOneWidget);
    });

    testWidgets('undo after removing an owned mug restores the exact entry', (
      tester,
    ) async {
      final full = CollectionEntry(
        mark: Mark.owned,
        added: DateTime(2025, 3, 4),
        value: 42.5,
        currency: 'NOK',
        duplicates: 2,
        everOwned: true,
        note: 'From the flea market',
      );
      final store = await pumpRoute(
        tester,
        AppRoutes.shelf,
        fakeCollection(entries: {'alpha': full, 'beta': entry(Mark.owned)}),
      );
      final before = jsonEncode(full.toJson());
      await longPress(tester, find.text('Alpha Mug'));
      await tester.tap(find.text(Strings.menuRemoveOwned));
      await tester.pumpAndSettle(const Duration(milliseconds: 300));

      expect(store.value.markOf('alpha'), isNull);
      expect(find.text(Strings.toastRemovedOwned), findsOneWidget);
      expect(find.text(Strings.undo), findsOneWidget);

      await tester.tap(find.text(Strings.undo));
      await tester.pumpAndSettle();

      expect(store.value.entryOf('alpha'), full);
      expect(jsonEncode(store.value.entryOf('alpha')!.toJson()), before);
      expect(find.text('Alpha Mug'), findsOneWidget);
      expect(find.text(Strings.toastRemovedOwned), findsNothing);
    });

    testWidgets('the undo note stays about 10 s, then removing stays removed', (
      tester,
    ) async {
      final store = await pumpRoute(
        tester,
        AppRoutes.shelf,
        fakeCollection(
          entries: {'alpha': entry(Mark.owned), 'beta': entry(Mark.owned)},
        ),
      );
      await longPress(tester, find.text('Alpha Mug'));
      await tester.tap(find.text(Strings.menuRemoveOwned));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.pump(const Duration(milliseconds: 9500));
      expect(find.text(Strings.undo), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pumpAndSettle();
      expect(find.text(Strings.undo), findsNothing);
      expect(store.value.markOf('alpha'), isNull);
    });

    testWidgets('undo after removing from the wishlist restores the entry', (
      tester,
    ) async {
      final wish = CollectionEntry(
        mark: Mark.wishlist,
        added: DateTime(2026, 2, 3),
        value: 12,
        everOwned: true,
        note: 'Birthday idea',
      );
      final store = await pumpRoute(
        tester,
        AppRoutes.missing,
        fakeCollection(entries: {'alpha': wish}),
      );
      await longPress(tester, find.text('Alpha Mug'));
      await tester.tap(find.text(Strings.wishRemove).last);
      await tester.pumpAndSettle(const Duration(milliseconds: 300));

      expect(store.value.markOf('alpha'), isNull);
      expect(find.text(Strings.toastRemovedWishlist), findsOneWidget);

      await tester.tap(find.text(Strings.undo));
      await tester.pumpAndSettle();

      expect(store.value.entryOf('alpha'), wish);
    });

    testWidgets('moving to the wishlist can be undone', (tester) async {
      final store = await pumpRoute(
        tester,
        AppRoutes.shelf,
        fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      await longPress(tester, find.text('Alpha Mug'));
      await tester.tap(find.text(Strings.menuMoveToWishlist));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(store.value.markOf('alpha'), Mark.wishlist);
      await tester.tap(find.text(Strings.undo));
      await tester.pumpAndSettle();
      expect(store.value.markOf('alpha'), Mark.owned);
    });

    testWidgets('a tap away closes the menu and changes nothing', (
      tester,
    ) async {
      final store = await pumpRoute(
        tester,
        AppRoutes.shelf,
        fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      await longPress(tester, find.text('Alpha Mug'));
      expect(find.text(Strings.menuRemoveOwned), findsOneWidget);

      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(find.text(Strings.menuRemoveOwned), findsNothing);
      expect(store.value.markOf('alpha'), Mark.owned);
    });

    testWidgets('a plain tap still opens the detail', (tester) async {
      await pumpRoute(
        tester,
        AppRoutes.shelf,
        fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      await tester.tap(find.text('Alpha Mug'));
      await tester.pumpAndSettle();
      expect(signTitle('Alpha Mug'), findsOneWidget);
    });

    testWidgets('a screen reader gets the menu as a custom action', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpRoute(
        tester,
        AppRoutes.shelf,
        fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      // By its label (the name and that it is owned): the grounded shelf is
      // not a list item, so the mug's own node is found through its text, not
      // through its widget.
      final label = Strings.shelfMugOwned('Alpha Mug');
      final node = find.semantics.byLabel(label).evaluate().single;
      final data = node.getSemanticsData();
      final actions = [
        for (final id in data.customSemanticsActionIds ?? <int>[])
          CustomSemanticsAction.getAction(id)!.label,
      ];
      expect(actions, [Strings.menuAction]);
      // The tap still works for a screen reader.
      expect(data.hasAction(SemanticsAction.tap), isTrue);

      tester.semantics.performAction(
        find.semantics.byLabel(label),
        SemanticsAction.customAction,
        args: CustomSemanticsAction.getIdentifier(
          CustomSemanticsAction(label: Strings.menuAction),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(Strings.menuRemoveOwned), findsOneWidget);
      handle.dispose();
    });
  });

  group('on Not yet owned', () {
    Finder row(String name) => find.text(name);

    testWidgets('a mug with no mark offers owned and wishlist', (tester) async {
      final store = await pumpRoute(
        tester,
        AppRoutes.missing,
        fakeCollection(),
      );
      await longPress(tester, row('Alpha Mug'));
      expect(find.text(Strings.menuMarkOwned), findsOneWidget);
      expect(find.text(Strings.wishAdd), findsWidgets);
      expect(find.text(Strings.menuRemoveOwned), findsNothing);

      await tester.tap(find.text(Strings.menuMarkOwned));
      await tester.pump();
      expect(store.value.markOf('alpha'), Mark.owned);
      expect(find.text(Strings.toastOwned), findsOneWidget);
      await tester.pumpAndSettle();
      // Owned, so it left the list.
      expect(row('Alpha Mug'), findsNothing);
    });

    testWidgets('add to wishlist keeps the mug in the list', (tester) async {
      final store = await pumpRoute(
        tester,
        AppRoutes.missing,
        fakeCollection(),
      );
      await longPress(tester, row('Beta Mug'));
      await tester.tap(find.text(Strings.wishAdd).last);
      await tester.pumpAndSettle();
      expect(store.value.markOf('beta'), Mark.wishlist);
      expect(row('Beta Mug'), findsOneWidget);
    });

    testWidgets('a wishlist mug offers owned and remove from wishlist', (
      tester,
    ) async {
      final store = await pumpRoute(
        tester,
        AppRoutes.missing,
        fakeCollection(entries: {'alpha': entry(Mark.wishlist)}),
      );
      await longPress(tester, row('Alpha Mug'));
      expect(find.text(Strings.menuMarkOwned), findsOneWidget);
      expect(find.text(Strings.wishAdd), findsNothing);

      await tester.tap(find.text(Strings.wishRemove).last);
      await tester.pumpAndSettle();
      expect(store.value.markOf('alpha'), isNull);
    });

    testWidgets('a tap on a row still opens the detail', (tester) async {
      await pumpRoute(tester, AppRoutes.missing, fakeCollection());
      // The hint line wraps beside the bird's corner: scroll the row clear
      // of the tab bar.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -150));
      await tester.pumpAndSettle();
      await tester.tap(row('Gamma Mug'));
      await tester.pumpAndSettle();
      expect(signTitle('Gamma Mug'), findsOneWidget);
    });

    testWidgets('a screen reader gets the menu as a custom action', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpRoute(tester, AppRoutes.missing, fakeCollection());
      final node = tester.getSemantics(find.text('Alpha Mug'));
      final ids = node.getSemanticsData().customSemanticsActionIds ?? <int>[];
      expect(
        [for (final id in ids) CustomSemanticsAction.getAction(id)!.label],
        [Strings.menuAction],
      );
      handle.dispose();
    });
  });

  group('the hint', () {
    Future<void> visit(WidgetTester tester, CollectionStore store) async {
      await pumpRoute(tester, AppRoutes.missing, store);
    }

    testWidgets('shows the first times and counts each view', (tester) async {
      final store = fakeCollection();
      for (var i = 1; i <= LongPressHint.maxViews; i++) {
        await visit(tester, store);
        expect(find.text(Strings.longPressHint), findsOneWidget, reason: '$i');
        expect(store.value.settings.longPressHintViews, i);
      }
      // The fourth visit is quiet and does not count further.
      await visit(tester, store);
      expect(find.text(Strings.longPressHint), findsNothing);
      expect(store.value.settings.longPressHintViews, LongPressHint.maxViews);
    });

    testWidgets('stays during the visit that counted it', (tester) async {
      final store = fakeCollection();
      await visit(tester, store);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text(Strings.longPressHint), findsOneWidget);
    });

    testWidgets('shows on the Shelf too, once it holds a mug', (tester) async {
      final store = fakeCollection(entries: {'alpha': entry(Mark.owned)});
      await pumpRoute(tester, AppRoutes.shelf, store);
      expect(find.text(Strings.longPressHint), findsOneWidget);
      expect(store.value.settings.longPressHintViews, 1);
    });

    testWidgets('is drawn with the pencil touch glyph, not a Material icon', (
      tester,
    ) async {
      await pumpRoute(
        tester,
        AppRoutes.shelf,
        fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      final hint = find.byType(LongPressHint);
      final icon = tester.widget<PencilIcon>(
        find.descendant(of: hint, matching: find.byType(PencilIcon)),
      );
      expect(icon.glyph, PencilGlyph.touch);
      expect(
        find.descendant(of: hint, matching: find.byType(Icon)),
        findsNothing,
      );
    });

    testWidgets('an empty shelf shows no hint and does not count', (
      tester,
    ) async {
      final store = fakeCollection();
      await pumpRoute(tester, AppRoutes.shelf, store);
      expect(find.text(Strings.longPressHint), findsNothing);
      expect(store.value.settings.longPressHintViews, 0);
    });
  });
}
