import 'dart:ui' show Tristate;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart' show FieldPainter;
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/overview/printed.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_mug.dart';
import 'package:mukihylly/ui/widgets/mug_image.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

CollectionEntry entry(
  Mark mark, {
  num? value,
  String currency = 'EUR',
  int duplicates = 0,
}) => CollectionEntry(
  mark: mark,
  added: DateTime(2026, 12, 1),
  value: value,
  currency: currency,
  duplicates: duplicates,
);

Future<CollectionStore> pumpDetail(
  WidgetTester tester,
  String id, {
  CollectionStore? store,
  bool withCatalog = true,
  String? error,
  Catalog? catalog,
}) async {
  store ??= fakeCollection();
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(
        catalog: withCatalog ? (catalog ?? fixtureCatalog()) : null,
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
final Finder ownedRow = find.byKey(const ValueKey('owned-since-row'));
final Finder ownedLabel = find.descendant(
  of: ownedRow,
  matching: find.text(Strings.ownedLabel),
);

void main() {
  group('removing a mark', () {
    CollectionEntry full(Mark mark) => CollectionEntry(
      mark: mark,
      added: DateTime(2025, 3, 4),
      value: 42.5,
      currency: 'NOK',
      duplicates: 2,
      everOwned: true,
      note: 'From the flea market',
      photo: 'photos/alpha.png',
      photoAt: 1,
    );

    Future<CollectionStore> pumpFull(WidgetTester tester, Mark mark) =>
        pumpDetail(
          tester,
          'alpha',
          store: fakeCollection(entries: {'alpha': full(mark)}),
        );

    Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
    }

    for (final (mark, button, message) in [
      (Mark.owned, owned, () => Strings.toastRemovedOwned),
      (Mark.wishlist, wishlist, () => Strings.toastRemovedWishlist),
    ]) {
      testWidgets('${mark.name}: Undo puts the whole entry back', (
        tester,
      ) async {
        final store = await pumpFull(tester, mark);
        await tapAndSettle(tester, button);
        expect(store.value.entryOf('alpha'), isNull);
        expect(find.text(message()), findsOneWidget);

        await tester.tap(find.text(Strings.undo));
        await tester.pumpAndSettle();
        expect(store.value.entryOf('alpha'), full(mark));
      });

      testWidgets('${mark.name}: a second tap while the note is up does too', (
        tester,
      ) async {
        final store = await pumpFull(tester, mark);
        await tapAndSettle(tester, button);
        await tapAndSettle(tester, button);
        expect(store.value.entryOf('alpha'), full(mark));
        expect(find.text(Strings.undo), findsNothing);
      });
    }

    testWidgets('the other button while the note is up keeps the data', (
      tester,
    ) async {
      final store = await pumpFull(tester, Mark.owned);
      await tapAndSettle(tester, owned);
      await tapAndSettle(tester, wishlist);
      expect(
        store.value.entryOf('alpha'),
        full(Mark.owned).copyWith(mark: Mark.wishlist),
      );
    });

    testWidgets('after the note has left, a tap makes a new entry', (
      tester,
    ) async {
      final store = await pumpFull(tester, Mark.owned);
      await tapAndSettle(tester, owned);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text(Strings.undo), findsNothing);

      await tapAndSettle(tester, owned);
      final now = store.value.entryOf('alpha')!;
      expect(now.note, isNull);
      expect(now.photo, isNull);
    });

    testWidgets('to the wishlist and back keeps the data', (tester) async {
      final store = await pumpFull(tester, Mark.owned);
      await tapAndSettle(tester, wishlist);
      expect(
        store.value.entryOf('alpha'),
        full(Mark.owned).copyWith(mark: Mark.wishlist),
      );
      await tapAndSettle(tester, owned);
      expect(store.value.entryOf('alpha'), full(Mark.owned));
    });
  });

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

      // The name is on the sign.
      expect(
        tester.widget<PencilSignTitle>(find.byType(PencilSignTitle)).text,
        'Gamma Mug',
      );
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

    testWidgets('a hint in NOK shows in the display currency, and fills the '
        'empty value field', (tester) async {
      final nok = Catalog.fromJson({
        'version': 1,
        'mugs': [
          {
            'id': 'n1',
            'name': 'Nok Mug',
            'value_hint': {'low': 580, 'high': 580, 'currency': 'NOK'},
          },
        ],
      });
      await pumpDetail(
        tester,
        'n1',
        catalog: nok,
        store: fakeCollection(entries: {'n1': entry(Mark.owned)}),
      );
      expect(find.text(Strings.detailGuide), findsOneWidget);
      expect(find.text(Strings.money(50, DisplayCurrency.eur)), findsOneWidget);
      expect(find.text('50'), findsOneWidget);
    });

    group('converted value', () {
      Catalog withRates(Object? rates) => Catalog.fromJson({
        'version': 1,
        'mugs': [
          {'id': 'v1', 'name': 'Value Mug'},
        ],
        'eur_rates': ?rates,
      });
      final converted = find.byKey(const ValueKey('value-converted'));

      testWidgets('a EUR value shows its NOK amount, stored value untouched', (
        tester,
      ) async {
        final store = fakeCollection(
          settings: const AppSettings(currency: DisplayCurrency.nok),
          entries: {'v1': entry(Mark.owned, value: 20, currency: 'EUR')},
        );
        await pumpDetail(tester, 'v1', catalog: withRates(null), store: store);

        expect(
          tester.widget<Text>(converted).data,
          Strings.valueConverted('€20', 'NOK 232'),
        );
        expect(store.value.entryOf('v1')!.value, 20);
        expect(store.value.entryOf('v1')!.currency, 'EUR');
      });

      testWidgets('uses the catalog rates when it has them', (tester) async {
        final store = fakeCollection(
          settings: const AppSettings(currency: DisplayCurrency.nok),
          entries: {'v1': entry(Mark.owned, value: 20, currency: 'EUR')},
        );
        await pumpDetail(
          tester,
          'v1',
          catalog: withRates({'NOK': 11.48, 'SEK': 11.05}),
          store: store,
        );
        expect(tester.widget<Text>(converted).data, '€20 (about NOK 230)');
      });

      testWidgets('a rejected catalog rate falls back to the built-in one', (
        tester,
      ) async {
        final store = fakeCollection(
          settings: const AppSettings(currency: DisplayCurrency.nok),
          entries: {'v1': entry(Mark.owned, value: 20, currency: 'EUR')},
        );
        await pumpDetail(
          tester,
          'v1',
          catalog: withRates({'NOK': 1000}),
          store: store,
        );
        expect(tester.widget<Text>(converted).data, '€20 (about NOK 232)');
      });

      testWidgets('no line when the value is in the display currency', (
        tester,
      ) async {
        final store = fakeCollection(
          settings: const AppSettings(currency: DisplayCurrency.nok),
          entries: {'v1': entry(Mark.owned, value: 200, currency: 'NOK')},
        );
        await pumpDetail(tester, 'v1', catalog: withRates(null), store: store);
        expect(converted, findsNothing);
      });

      testWidgets('follows what is typed, and goes when it is cleared', (
        tester,
      ) async {
        final store = fakeCollection(
          settings: const AppSettings(currency: DisplayCurrency.nok),
          entries: {'v1': entry(Mark.owned, value: 20, currency: 'EUR')},
        );
        await pumpDetail(tester, 'v1', catalog: withRates(null), store: store);

        await tester.enterText(valueField, '30');
        await tester.pump();
        expect(tester.widget<Text>(converted).data, '€30 (about NOK 348)');
        expect(store.value.entryOf('v1')!.value, 30);

        await tester.enterText(valueField, '');
        await tester.pump();
        expect(converted, findsNothing);
      });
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

    testWidgets('the page is a book page: stage props, floor and dog-ear', (
      tester,
    ) async {
      // A scene without the open flag: the redrawn ones have no frame trees
      // (scene_wiring_test).
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(
          settings: const AppSettings(scenery: 'pencil-snowy-pond'),
        ),
      );
      final page = find.byType(BookPage);
      expect(page, findsOneWidget);
      expect(tester.widget<BookPage>(page).crease, BookCrease.spread);
      expect(find.byType(DogEarBack), findsOneWidget);
      // Two framing trees and a curl of steam stand on the stage.
      expect(find.byType(PencilFrameTree), findsNWidgets(2));
      expect(find.byType(PencilDoodle), findsOneWidget);
    });

    testWidgets('a pencil scene gets birches, an ink scene spruces', (
      tester,
    ) async {
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(
          settings: const AppSettings(scenery: 'ink-spruce-wood'),
        ),
      );
      final kinds = tester
          .widgetList<PencilFrameTree>(find.byType(PencilFrameTree))
          .map((t) => t.kind)
          .toSet();
      expect(kinds, {PencilTreeKind.spruce});
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(
          settings: const AppSettings(scenery: 'pencil-snowy-pond'),
        ),
      );
      final birch = tester
          .widgetList<PencilFrameTree>(find.byType(PencilFrameTree))
          .map((t) => t.kind)
          .toSet();
      expect(birch, {PencilTreeKind.birch});
    });

    testWidgets('no text stands up: nothing inside a StandUp is text', (
      tester,
    ) async {
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      // A pull-tab holds its button label: the one text on a standing piece
      // until a snapshot plays it (A2).
      final texts = find.descendant(
        of: find.byType(StandUp),
        matching: find.byType(Text),
      );
      for (final e in texts.evaluate()) {
        expect(
          find.ancestor(
            of: find.byWidget(e.widget),
            matching: find.byType(PencilButton),
          ),
          findsOneWidget,
        );
      }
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
      expect(ownedRow, findsOneWidget);
      expect(find.text(Strings.detailAdded), findsNothing);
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
    testWidgets('the big mug stands on the crease, in its own Hero', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411 * 2, 914 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await pumpDetail(tester, 'alpha');
      // No card under the mug: it stands on the stage, still, so the flight
      // lands on the rectangle the picture has.
      expect(
        find.ancestor(
          of: find.byType(MugHero),
          matching: find.byType(PencilCard),
        ),
        findsNothing,
      );
      expect(
        find.ancestor(of: find.byType(MugHero), matching: find.byType(StandUp)),
        findsNothing,
      );
      final hero = tester.getRect(find.byType(MugHero));
      expect(hero.size, const Size.square(200));
      // Its foot is on the crease: the floor's first printed line is under it.
      final kind = tester.getRect(
        find.text(Strings.edition(MugEdition.regular)),
      );
      expect(kind.top, greaterThanOrEqualTo(hero.bottom));
      expect(
        hero.center.dx,
        closeTo(tester.getSize(find.byType(MaterialApp)).width / 2, 8),
      );
    });

    testWidgets('the picture is the die-cut cut-paper mug', (tester) async {
      await pumpDetail(tester, 'alpha');
      expect(
        tester
            .widget<MugPicture>(
              find.descendant(
                of: find.byType(MugHero),
                matching: find.byType(MugPicture),
              ),
            )
            .dieCut,
        isTrue,
      );
      expect(
        find.descendant(
          of: find.byType(MugHero),
          matching: find.byType(PencilMug),
        ),
        findsOneWidget,
      );
      expect(find.byType(MugImage), findsNothing);
    });

    testWidgets('the shelf mug flies in and lands on the same cut-paper mug', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400 * 2, 800 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final store = fakeCollection(entries: {'alpha': entry(Mark.owned)});
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: fixtureCatalog()),
          collection: store,
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(AppRoutes.shelf);
      await tester.pumpAndSettle();

      PencilMug mugIn(Finder of) => tester.widget<PencilMug>(
        find.descendant(of: of, matching: find.byType(PencilMug)),
      );
      final shelfMug = find.descendant(
        of: find.byType(ShelfMug),
        matching: find.byType(MugHero),
      );
      final onShelf = mugIn(shelfMug.first);

      await tester.tap(find.byType(ShelfMug).first);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // In the air: the flying card holds the same cut-paper mug.
      final shuttle = find.byType(MugFlightShuttle);
      expect(shuttle, findsOneWidget);
      expect(mugIn(shuttle).color, onShelf.color);

      await tester.pumpAndSettle();
      expect(shuttle, findsNothing);
      final landed = mugIn(find.byType(MugHero));
      expect(landed.color, onShelf.color);
      expect(landed.shape, onShelf.shape);
      expect(landed.pattern, onShelf.pattern);
    });

    testWidgets('the mug name is on the sign, with no second heading', (
      tester,
    ) async {
      await pumpDetail(tester, 'alpha');
      final sign = find.byType(PencilSignTitle);
      expect(tester.widget<PencilSignTitle>(sign).text, 'Alpha Mug');
      // The sign sets each word on its own; no other widget repeats the name
      // (the old Nunito headline), and the generic title is gone.
      expect(find.text('Alpha Mug'), findsNothing);
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Mug'), findsOneWidget);
    });

    testWidgets('a missing mug keeps the generic title on the sign', (
      tester,
    ) async {
      await pumpDetail(tester, 'nope');
      expect(
        tester.widget<PencilSignTitle>(find.byType(PencilSignTitle)).text,
        Strings.detailTitle,
      );
    });

    testWidgets('value, copies, note and date are printed rows between rules', (
      tester,
    ) async {
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      // The value and the note are two paper slips.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter is FieldPainter &&
              (w.painter! as FieldPainter).slip,
        ),
        findsNWidgets(2),
      );
      for (final inside in [
        find.text(Strings.detailYear),
        find.text(Strings.detailSeries),
        find.text(Strings.detailValue),
        find.text(Strings.detailCopies),
        find.text(Strings.detailNote),
        ownedLabel,
        find.byKey(const ValueKey('value-input')),
        find.byKey(const ValueKey('copies-more')),
        find.byKey(const ValueKey('note-input')),
      ]) {
        await tester.ensureVisible(inside);
        expect(inside, findsOneWidget);
      }
      // A rule above, between and below the printed rows.
      expect(
        find.byType(PrintedRule),
        findsNWidgets(7),
        reason: 'six rows (year, series, value, copies, note, added) + 1',
      );
    });

    testWidgets('the label column lines up: every value ends at one edge', (
      tester,
    ) async {
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      final year = tester.getRect(find.text('2001'));
      final added = tester.getRect(
        find.text(Strings.date(DateTime(2026, 12, 1))),
      );
      // The card is tilted a little, so allow a few dp.
      expect(added.right, closeTo(year.right, 4));
      final label = tester.getRect(find.text(Strings.detailYear));
      expect(tester.getRect(ownedLabel).left, closeTo(label.left, 4));
    });

    testWidgets('edition and status are printed, a retired mug has a dot', (
      tester,
    ) async {
      await pumpDetail(tester, 'beta');
      expect(find.byType(PencilTag), findsNothing);
      expect(find.text(Strings.edition(MugEdition.seasonal)), findsOneWidget);
      final retired = find.text(Strings.retiredIn(2015));
      expect(retired, findsOneWidget);
      // The state is not carried by colour alone: bold text and a dot.
      expect(
        tester.widget<Text>(retired).style!.fontWeight,
        AppFontWeights.title,
      );
      final dot = find.descendant(
        of: find.ancestor(of: retired, matching: find.byType(Row)).first,
        matching: find.byType(DecoratedBox),
      );
      expect(dot, findsOneWidget);

      await pumpDetail(tester, 'gamma');
      expect(find.text(Strings.edition(MugEdition.limited)), findsOneWidget);
      expect(find.text(Strings.inShops), findsOneWidget);
      expect(
        find.descendant(
          of: find
              .ancestor(
                of: find.text(Strings.inShops),
                matching: find.byType(Row),
              )
              .first,
          matching: find.byType(DecoratedBox),
        ),
        findsNothing,
      );
    });

    testWidgets('both marks are pull-tabs', (tester) async {
      await pumpDetail(tester, 'alpha');
      for (final tab in [owned, wishlist]) {
        expect(
          tester
              .widget<PencilButton>(
                find.descendant(of: tab, matching: find.byType(PencilButton)),
              )
              .pullTab,
          isTrue,
        );
      }
    });

    testWidgets('the Wishlist button has a heart, filled when on', (
      tester,
    ) async {
      PencilButton button() => tester.widget<PencilButton>(
        find.descendant(of: wishlist, matching: find.byType(PencilButton)),
      );
      await pumpDetail(tester, 'alpha');
      expect(button().glyph, PencilGlyph.wishlistOutline);
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.wishlist)}),
      );
      expect(button().glyph, PencilGlyph.wishlistFilled);
      final ownedButton = tester.widget<PencilButton>(
        find.descendant(of: owned, matching: find.byType(PencilButton)),
      );
      expect(ownedButton.glyph, isNull);
    });

    testWidgets('the chosen mark stands, the other is printed', (tester) async {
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
      PaperShadow shadowOf(Finder tab) => tester
          .widget<StandUp>(
            find.descendant(of: tab, matching: find.byType(StandUp)),
          )
          .shadow;
      expect(shadowOf(owned).kind, PaperShadowKind.cut);
      expect(shadowOf(wishlist).kind, PaperShadowKind.none);
      final handle = tester.ensureSemantics();
      final data = tester.getSemantics(owned).getSemanticsData();
      expect(data.flagsCollection.isSelected, Tristate.isTrue);
      handle.dispose();
    });

    for (final language in ['en', 'nb', 'fi', 'sv']) {
      testWidgets('at 360 dp the mark buttons never cut a label ($language)', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360 * 2, 780 * 2);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await pumpDetail(
          tester,
          'gamma',
          store: fakeCollection(settings: AppSettings(language: language)),
        );
        expect(tester.takeException(), isNull);
        for (final button in [owned, wishlist]) {
          final label = find.descendant(
            of: button,
            matching: find.byType(RichText),
          );
          final paragraph = tester.renderObject<RenderParagraph>(label.first);
          expect(paragraph.didExceedMaxLines, isFalse);
        }
        // Either side by side or stacked, but never overlapping.
        final a = tester.getRect(owned);
        final b = tester.getRect(wishlist);
        expect(a.overlaps(b), isFalse);
        if ((a.top - b.top).abs() > 1) {
          // Stacked: full width, one above the other.
          expect(a.width, b.width);
          expect(a.bottom, lessThanOrEqualTo(b.top));
        }
      });
    }

    testWidgets('the mark buttons stack when they do not fit, side by side '
        'when they do', (tester) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpDetail(tester, 'gamma');
      expect(
        (tester.getRect(owned).top - tester.getRect(wishlist).top).abs(),
        lessThan(1),
      );

      tester.view.physicalSize = const Size(240, 1600);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(owned).bottom,
        lessThanOrEqualTo(tester.getRect(wishlist).top),
      );
      expect(tester.getRect(owned).width, tester.getRect(wishlist).width);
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

    for (final (language, scale) in [
      ('en', 1.0),
      ('nb', 2.0),
      ('fi', 2.0),
      ('sv', 2.0),
    ]) {
      testWidgets('a long name fits on the sign in $language at $scale', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360 * 2, 780 * 2);
        tester.view.devicePixelRatio = 2;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final store = fakeCollection(
          entries: {'long': entry(Mark.owned)},
          settings: AppSettings(language: language),
        );
        addTearDown(store.dispose);
        await tester.pumpWidget(
          MukihyllyApp(
            repository: fakeRepository(
              catalog: Catalog.fromJson({
                'version': 1,
                'mugs': [
                  {
                    'id': 'long',
                    'name': 'Kettle on the Stove',
                    'year': 1999,
                    'series': 'Anniversary Collection of the Great Valley',
                  },
                ],
              }),
            ),
            collection: store,
          ),
        );
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pushReplacementNamed(AppRoutes.mug('long'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final sign = find.byType(PencilSignTitle);
        final rect = tester.getRect(sign);
        final screen = tester.getRect(find.byType(Scaffold));
        expect(rect.left, greaterThanOrEqualTo(screen.left));
        expect(rect.right, lessThanOrEqualTo(screen.right));
      });
    }
  });

  group('book page', () {
    testWidgets('at large text the stage is only the header band: the mug '
        'sits on the floor, no trees', (tester) async {
      tester.view.physicalSize = const Size(411 * 2, 914 * 2);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpDetail(tester, 'alpha');
      expect(tester.takeException(), isNull);
      expect(find.byType(PencilFrameTree), findsNothing);
      expect(find.byType(MugHero), findsOneWidget);
      expect(tester.getSize(find.byType(MugHero)), const Size.square(200));
      // Above the kind line: the mug is the first thing on the floor.
      expect(
        tester.getRect(find.byType(MugHero)).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.text(Strings.edition(MugEdition.regular))).top,
        ),
      );
    });

    testWidgets('a short stage makes the mug smaller, never over the sign', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 520);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpDetail(tester, 'alpha');
      expect(tester.takeException(), isNull);
      final mug = tester.getRect(find.byType(MugHero));
      final sign = tester.getRect(find.byType(PencilSignTitle));
      expect(mug.width, lessThan(200));
      expect(mug.top, greaterThanOrEqualTo(sign.bottom));
    });

    testWidgets('the value field keeps above the keyboard', (tester) async {
      tester.view.physicalSize = const Size(411 * 2, 700 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.view.resetViewInsets);
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      await tester.ensureVisible(valueField);
      await tester.tap(valueField);
      await tester.pump();
      // The keyboard opens: 300 dp over the foot of the page.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 2);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(valueField).center.dy, lessThan(700 - 300));
      expect(tester.getRect(valueField).top, greaterThanOrEqualTo(0));
    });

    testWidgets('the not-found page is a book page with Back', (tester) async {
      await pumpDetail(tester, 'nope');
      expect(find.byType(BookPage), findsOneWidget);
      expect(find.byType(DogEarBack), findsOneWidget);
      expect(find.byType(PencilFrameTree), findsNothing);
    });
  });

  group('star burst (decision N)', () {
    final stars = find.byKey(const ValueKey('pencil-star-burst'));

    testWidgets('plays once when a tap fills the Wishlist heart, not when '
        'it empties or fills without a tap', (tester) async {
      final store = await pumpDetail(tester, 'alpha');
      expect(stars, findsNothing, reason: 'none at rest');

      await tester.tap(wishlist);
      await tester.pump();
      await tester.pump();
      expect(stars, findsOneWidget);
      await tester.pumpAndSettle();
      expect(stars, findsNothing);

      await tester.tap(wishlist);
      await tester.pump();
      await tester.pump();
      expect(store.value.markOf('alpha'), isNull);
      expect(stars, findsNothing);
      await tester.pumpAndSettle();

      store.mark('alpha', Mark.wishlist);
      await tester.pump();
      await tester.pump();
      expect(stars, findsNothing);
      await tester.pumpAndSettle();
    });
  });
}
