import 'dart:ui' show Tristate;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

CollectionEntry entry(Mark mark, {num? value, int duplicates = 0}) =>
    CollectionEntry(
      mark: mark,
      added: DateTime(2026, 12, 1),
      value: value,
      duplicates: duplicates,
    );

Future<CollectionStore> pumpDetail(
  WidgetTester tester,
  String id, {
  CollectionStore? store,
  bool withCatalog = true,
  String? error,
}) async {
  store ??= fakeCollection();
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(
        catalog: withCatalog ? fixtureCatalog() : null,
        error: error,
      ),
      collection: store,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(AppRoutes.mug(id));
  await tester.pumpAndSettle();
  return store;
}

final Finder owned = find.byKey(const ValueKey('mark-owned'));
final Finder wishlist = find.byKey(const ValueKey('mark-wishlist'));
final Finder valueField = find.byKey(const ValueKey('value-input'));
final Finder noteField = find.byKey(const ValueKey('note-input'));

void main() {
  group('states', () {
    testWidgets('an id that is not in the catalog says so', (tester) async {
      await pumpDetail(tester, 'nope');
      expect(find.text(Strings.mugNotFound), findsOneWidget);
      expect(owned, findsNothing);
    });

    testWidgets('without a catalog it shows the loading line', (tester) async {
      await pumpDetail(tester, 'alpha', withCatalog: false);
      expect(find.text(Strings.loading), findsOneWidget);
    });

    testWidgets('without a catalog it shows the load error', (tester) async {
      await pumpDetail(
        tester,
        'alpha',
        withCatalog: false,
        error: Strings.catalogLoadFailed,
      );
      expect(find.text(Strings.catalogLoadFailed), findsOneWidget);
    });

    testWidgets('shows the facts, and leaves out what is missing', (
      tester,
    ) async {
      await pumpDetail(tester, 'gamma');

      expect(find.text('Gamma Mug'), findsOneWidget);
      expect(find.text(Strings.edition(MugEdition.limited)), findsOneWidget);
      expect(find.text(Strings.inShops), findsOneWidget);
      expect(find.text(Strings.detailYear), findsNothing);
      expect(find.text(Strings.detailSeries), findsNothing);
      expect(find.text(Strings.detailAdded), findsNothing);
      // Roughly 20 to 40 EUR, with the note that it is not a valuation.
      expect(
        find.text(
          Strings.guideRange(
            Strings.money(20, DisplayCurrency.eur),
            Strings.money(40, DisplayCurrency.eur),
          ),
        ),
        findsOneWidget,
      );
      expect(find.text(Strings.guideNote), findsOneWidget);
    });

    testWidgets('shows the rough value in the chosen currency', (tester) async {
      await pumpDetail(
        tester,
        'gamma',
        store: fakeCollection(
          settings: const AppSettings(currency: DisplayCurrency.nok),
        ),
      );

      expect(
        find.text(
          Strings.guideRange(
            Strings.money(232, DisplayCurrency.nok),
            Strings.money(464, DisplayCurrency.nok),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a mug with no value hint shows no guide', (tester) async {
      await pumpDetail(tester, 'alpha');

      expect(find.text(Strings.detailGuide), findsNothing);
      expect(find.text(Strings.guideNote), findsNothing);
      expect(find.text(Strings.retiredIn(2015)), findsNothing);
    });

    testWidgets('a retired mug says when', (tester) async {
      await pumpDetail(tester, 'beta');
      expect(find.text(Strings.retiredIn(2015)), findsOneWidget);
    });

    testWidgets('the content pops up with the page', (tester) async {
      await pumpDetail(tester, 'alpha');
      expect(find.byType(PopUpScope), findsOneWidget);
      expect(find.byType(PopUp), findsWidgets);
    });
  });

  group('marks', () {
    testWidgets('Owned marks the mug, hops, shows a note and the fields', (
      tester,
    ) async {
      final store = await pumpDetail(tester, 'alpha');
      expect(valueField, findsNothing);

      await tester.tap(owned);
      await tester.pump();

      expect(store.value.markOf('alpha'), Mark.owned);
      expect(find.text(Strings.toastOwned), findsOneWidget);
      expect(tester.widget<MarkHop>(find.byType(MarkHop).first).active, isTrue);
      await tester.pumpAndSettle();
      expect(valueField, findsOneWidget);
      expect(find.text(Strings.detailCopies), findsOneWidget);
      expect(find.text(Strings.detailAdded), findsOneWidget);
    });

    testWidgets('a second tap on Owned unmarks', (tester) async {
      final store = await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      expect(valueField, findsOneWidget);

      await tester.tap(owned);
      await tester.pumpAndSettle();

      expect(store.value.markOf('alpha'), isNull);
      expect(store.value.entryOf('alpha'), isNull);
      expect(valueField, findsNothing);
      expect(find.text(Strings.detailAdded), findsNothing);
    });

    testWidgets('Wishlist marks, shows a note, has no value fields', (
      tester,
    ) async {
      final store = await pumpDetail(tester, 'alpha');

      await tester.tap(wishlist);
      await tester.pump();

      expect(store.value.markOf('alpha'), Mark.wishlist);
      expect(find.text(Strings.toastWishlist), findsOneWidget);
      await tester.pumpAndSettle();
      expect(valueField, findsNothing);
      expect(find.text(Strings.detailAdded), findsOneWidget);

      await tester.tap(wishlist);
      await tester.pumpAndSettle();
      expect(store.value.markOf('alpha'), isNull);
    });

    testWidgets('Owned replaces Wishlist, and Wishlist keeps the copies', (
      tester,
    ) async {
      final store = await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.wishlist)}),
      );

      await tester.tap(owned);
      await tester.pumpAndSettle();
      expect(store.value.markOf('alpha'), Mark.owned);

      store.setDuplicates('alpha', 3);
      await tester.tap(wishlist);
      await tester.pumpAndSettle();
      expect(store.value.markOf('alpha'), Mark.wishlist);
      expect(store.value.entryOf('alpha')!.duplicates, 3);
      expect(store.value.entryOf('alpha')!.copies, 0);
    });
  });

  group('value and copies', () {
    testWidgets(
      'a value typed in EUR is stored with EUR, an empty field clears it',
      (tester) async {
        final store = await pumpDetail(
          tester,
          'gamma',
          store: fakeCollection(entries: {'gamma': entry(Mark.owned)}),
        );
        // The rough guide is the hint while the field is empty.
        expect(find.text('30'), findsOneWidget);

        await tester.enterText(valueField, '25,5');
        expect(store.value.entryOf('gamma')!.value, 25.5);

        await tester.enterText(valueField, '');
        expect(store.value.entryOf('gamma')!.value, isNull);
      },
    );

    testWidgets('a value typed in NOK stays in NOK, with its currency', (
      tester,
    ) async {
      final store = await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(
          entries: {'alpha': entry(Mark.owned)},
          settings: const AppSettings(currency: DisplayCurrency.nok),
        ),
      );
      expect(find.text('NOK'), findsOneWidget);
      // The hint names the currency of the field, not a fixed EUR.
      expect(find.text(Strings.valueHint('NOK')), findsOneWidget);
      expect(find.text(Strings.valueHint('EUR')), findsNothing);

      await tester.enterText(valueField, '232');
      final e = store.value.entryOf('alpha')!;
      expect(e.value, 232);
      expect(e.currency, 'NOK');
    });

    testWidgets(
      'a stored value shows in its own currency, not the display one',
      (tester) async {
        final store = await pumpDetail(
          tester,
          'alpha',
          store: fakeCollection(
            entries: {
              'alpha': CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026, 12, 1),
                value: 10,
                currency: 'EUR',
              ),
            },
            settings: const AppSettings(currency: DisplayCurrency.nok),
          ),
        );
        // 10 EUR stays 10 EUR; nothing is converted to 116 NOK.
        expect(find.text('10'), findsOneWidget);
        expect(find.text('116'), findsNothing);
        expect(find.text('EUR'), findsOneWidget);
        expect(find.text(Strings.valueHint('EUR')), findsOneWidget);

        // Editing keeps the currency it has, even after clearing the field.
        await tester.enterText(valueField, '');
        await tester.enterText(valueField, '12,5');
        final e = store.value.entryOf('alpha')!;
        expect(e.value, 12.5);
        expect(e.currency, 'EUR');
      },
    );

    testWidgets('a value in SEK shows 25.5 as typed', (tester) async {
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(
          entries: {
            'alpha': CollectionEntry(
              mark: Mark.owned,
              added: DateTime(2026, 12, 1),
              value: 25.5,
              currency: 'SEK',
            ),
          },
        ),
      );
      expect(find.text('25.5'), findsOneWidget);
      expect(find.text('SEK'), findsOneWidget);
      expect(find.text(Strings.valueHint('SEK')), findsOneWidget);
    });

    testWidgets('letters and minus signs cannot be typed', (tester) async {
      final store = await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );

      await tester.enterText(valueField, '-3x');
      expect(store.value.entryOf('alpha')!.value, isNull);
    });

    testWidgets('the stepper changes the extra copies, 0 at the least', (
      tester,
    ) async {
      final store = await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      final fewer = find.byKey(const ValueKey('copies-fewer'));
      final more = find.byKey(const ValueKey('copies-more'));
      expect(tester.widget<PencilStickerButton>(fewer).onPressed, isNull);

      await tester.ensureVisible(more);
      await tester.pump();
      await tester.tap(more);
      await tester.pump();
      await tester.tap(more);
      await tester.pump();
      expect(store.value.entryOf('alpha')!.duplicates, 2);
      expect(find.text('2'), findsOneWidget);

      await tester.tap(fewer);
      await tester.pump();
      expect(store.value.entryOf('alpha')!.duplicates, 1);
    });

    testWidgets('the stepper stops at the most copies', (tester) async {
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(
          entries: {
            'alpha': entry(
              Mark.owned,
              duplicates: CollectionEntry.maxDuplicates,
            ),
          },
        ),
      );

      expect(
        tester
            .widget<PencilStickerButton>(
              find.byKey(const ValueKey('copies-more')),
            )
            .onPressed,
        isNull,
      );
    });
  });

  group('note', () {
    testWidgets('a note is typed, saved with the entry and shown again', (
      tester,
    ) async {
      final store = await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      expect(find.text(Strings.detailNote), findsOneWidget);
      expect(tester.widget<TextField>(noteField).maxLines, greaterThan(1));

      await tester.enterText(noteField, 'Gift from Anna\nbox is torn');
      expect(store.value.entryOf('alpha')!.note, 'Gift from Anna\nbox is torn');
      expect(
        store.value.entryOf('alpha')!.toJson()['note'],
        'Gift from Anna\nbox is torn',
      );

      await tester.enterText(noteField, '   ');
      expect(store.value.entryOf('alpha')!.note, isNull);
    });

    testWidgets('a stored note fills the field, also on the wishlist', (
      tester,
    ) async {
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(
          entries: {
            'alpha': CollectionEntry(
              mark: Mark.wishlist,
              added: DateTime(2026, 12, 1),
              note: 'Look for it at the fair',
            ),
          },
        ),
      );
      expect(valueField, findsNothing);
      expect(find.text('Look for it at the fair'), findsOneWidget);
    });

    testWidgets('a mug with no mark has no note field', (tester) async {
      await pumpDetail(tester, 'alpha');
      expect(noteField, findsNothing);
    });

    testWidgets('switching to Wishlist and back keeps value, copies and note', (
      tester,
    ) async {
      final store = await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      await tester.enterText(valueField, '40');
      await tester.enterText(noteField, 'my note');
      store.setDuplicates('alpha', 2);
      await tester.pump();

      await tester.ensureVisible(wishlist);
      await tester.tap(wishlist);
      await tester.pumpAndSettle();
      var e = store.value.entryOf('alpha')!;
      expect(e.mark, Mark.wishlist);
      expect(e.value, 40);
      expect(e.duplicates, 2);
      expect(e.note, 'my note');
      expect(e.added, DateTime(2026, 12, 1));
      // Not shown while on the wishlist, except the note.
      expect(valueField, findsNothing);
      expect(find.text(Strings.detailCopies), findsNothing);
      expect(find.text('my note'), findsOneWidget);

      await tester.ensureVisible(owned);
      await tester.tap(owned);
      await tester.pumpAndSettle();
      e = store.value.entryOf('alpha')!;
      expect(e.mark, Mark.owned);
      expect(valueField, findsOneWidget);
      expect(find.text('40'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('my note'), findsOneWidget);
      expect(e.added, DateTime(2026, 12, 1));
    });
  });

  group('pencil kit', () {
    testWidgets('the picture sits on a straight card, in its own Hero', (
      tester,
    ) async {
      await pumpDetail(tester, 'alpha');
      final card = find.ancestor(
        of: find.byType(MugHero),
        matching: find.byType(PencilCard),
      );
      expect(card, findsOneWidget);
      // No index, so no tilt: the flight lands on the rectangle the picture has.
      expect(tester.widget<PencilCard>(card).index, isNull);
      final box = tester.getRect(card);
      final hero = tester.getRect(find.byType(MugHero));
      expect(hero.center, box.center);
      expect(hero.size, const Size.square(160));
    });

    testWidgets('edition and status are name tags, a retired mug is accented', (
      tester,
    ) async {
      await pumpDetail(tester, 'beta');
      PencilTag tag(String label) =>
          tester.widget<PencilTag>(find.widgetWithText(PencilTag, label));
      expect(tag(Strings.edition(MugEdition.seasonal)).accent, isNull);
      expect(tag(Strings.retiredIn(2015)).accent, isNotNull);

      await pumpDetail(tester, 'gamma');
      expect(tag(Strings.edition(MugEdition.limited)).accent, isNull);
      expect(tag(Strings.inShops).accent, isNull);
    });

    testWidgets('the chosen mark is the washed button, the other is paper', (
      tester,
    ) async {
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      expect(
        tester
            .widget<PencilButton>(
              find.descendant(of: owned, matching: find.byType(PencilButton)),
            )
            .primary,
        isTrue,
      );
      expect(
        tester
            .widget<PencilButton>(
              find.descendant(
                of: wishlist,
                matching: find.byType(PencilButton),
              ),
            )
            .primary,
        isFalse,
      );
      final handle = tester.ensureSemantics();
      final data = tester.getSemantics(owned).getSemanticsData();
      expect(data.flagsCollection.isSelected, Tristate.isTrue);
      handle.dispose();
    });

    for (final (language, scale) in [
      ('en', 1.0),
      ('nb', 1.0),
      ('fi', 2.0),
      ('nb', 2.0),
    ]) {
      testWidgets('owned mug in $language at text scale $scale: no overflow', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(411 * 2, 914 * 2);
        tester.view.devicePixelRatio = 2;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpDetail(
          tester,
          'gamma',
          store: fakeCollection(
            entries: {
              'gamma': CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026, 12, 1),
                value: 25,
                currency: 'NOK',
                note: 'A long note that has to wrap on a small screen',
              ),
            },
            settings: AppSettings(language: language),
          ),
        );
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('copies-more')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
        expect(owned, findsOneWidget);
      });
    }
  });
}
