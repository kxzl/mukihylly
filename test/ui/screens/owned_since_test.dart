// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/l10n/strings_fi.dart';
import 'package:mukihylly/l10n/strings_nb.dart';
import 'package:mukihylly/l10n/strings_sv.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

CollectionEntry _owned({OwnedSince since = const OwnedSince.app()}) =>
    CollectionEntry(
      mark: Mark.owned,
      added: DateTime(2020, 3, 10),
      since: since,
    );

Future<CollectionStore> _pump(
  WidgetTester tester,
  CollectionEntry entry, {
  String id = 'alpha',
  Size size = const Size(400, 900),
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = fakeCollection(entries: {id: entry});
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog()),
      collection: store,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(AppRoutes.mug(id));
  await tester.pumpAndSettle();
  return store;
}

final Finder _row = find.byKey(const ValueKey('owned-since-row'));
final Finder _edit = find.byKey(const ValueKey('owned-since-edit'));
final Finder _save = find.byKey(const ValueKey('owned-save'));
final Finder _cancel = find.byKey(const ValueKey('owned-cancel'));

/// Scrolls the detail page until [target] is on screen.
Future<void> _reveal(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester) async {
  await _reveal(tester, _edit);
  await tester.tap(_edit);
  await tester.pumpAndSettle();
}

Finder _rowText(String text) =>
    find.descendant(of: _row, matching: find.text(text));

void main() {
  test('every new text is translated into nb, fi and sv', () {
    const keys = [
      'ownedWhen',
      'ownedSinceYear',
      'ownedDateUnknown',
      'ownedChange',
      'ownedSheetTitle',
      'ownedExact',
      'ownedYearOnly',
      'ownedUnknown',
      'ownedPickDay',
      'ownedYearList',
      'ownedSave',
      'sortOwned',
      'sortOwnedState',
    ];
    for (final table in [stringsNb, stringsFi, stringsSv]) {
      for (final key in keys) {
        expect(table[key], isNotNull, reason: key);
      }
      expect(table['ownedSinceYear'], contains('{year}'));
    }
    addTearDown(() => L10n.setLanguage('en'));
    L10n.setLanguage('fi');
    expect(Strings.ownedSinceYear(2015), 'Vuodesta 2015');
  });

  group('display', () {
    testWidgets('an app date shows the day added, as before', (tester) async {
      await _pump(tester, _owned());
      expect(_rowText(Strings.date(DateTime(2020, 3, 10))), findsOneWidget);
    });

    testWidgets('an exact date shows that day', (tester) async {
      await _pump(
        tester,
        _owned(since: OwnedSince.exact(DateTime(2012, 5, 6))),
      );
      expect(_rowText(Strings.date(DateTime(2012, 5, 6))), findsOneWidget);
    });

    testWidgets('a year shows "Since 2015"', (tester) async {
      await _pump(tester, _owned(since: const OwnedSince.inYear(2015)));
      expect(_rowText(Strings.ownedSinceYear(2015)), findsOneWidget);
      expect(Strings.ownedSinceYear(2015), 'Since 2015');
    });

    testWidgets('unknown shows the label with no date', (tester) async {
      await _pump(tester, _owned(since: const OwnedSince.unknown()));
      expect(_rowText(Strings.ownedWhen), findsOneWidget);
      expect(_rowText(Strings.ownedDateUnknown), findsOneWidget);
      expect(find.text(Strings.detailAdded), findsNothing);
    });

    testWidgets('a wishlist mug still shows the date added, with no edit', (
      tester,
    ) async {
      await _pump(
        tester,
        CollectionEntry(mark: Mark.wishlist, added: DateTime(2020, 3, 10)),
      );
      expect(find.text(Strings.detailAdded), findsOneWidget);
      expect(_row, findsNothing);
      expect(_edit, findsNothing);
    });

    testWidgets('the edit button and the row are at least a finger tall', (
      tester,
    ) async {
      await _pump(tester, _owned());
      await _reveal(tester, _edit);
      expect(tester.getSize(_edit).height, greaterThanOrEqualTo(AppSizes.tap));
      expect(tester.getSize(_row).height, greaterThanOrEqualTo(AppSizes.tap));
    });
  });

  group('the sheet', () {
    testWidgets('opens from the button and from the row', (tester) async {
      await _pump(tester, _owned());
      await _open(tester);
      expect(find.text(Strings.ownedSheetTitle), findsOneWidget);
      expect(find.text(Strings.ownedExact), findsOneWidget);
      expect(find.text(Strings.ownedYearOnly), findsOneWidget);
      expect(find.text(Strings.ownedUnknown), findsOneWidget);
      await tester.tap(_cancel);
      await tester.pumpAndSettle();
      expect(find.text(Strings.ownedSheetTitle), findsNothing);

      await _reveal(tester, _row);
      await tester.tap(_row);
      await tester.pumpAndSettle();
      expect(find.text(Strings.ownedSheetTitle), findsOneWidget);
    });

    testWidgets('Cancel changes nothing', (tester) async {
      final store = await _pump(tester, _owned());
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('owned-unknown')));
      await tester.pumpAndSettle();
      await tester.tap(_cancel);
      await tester.pumpAndSettle();
      expect(store.value.entryOf('alpha')!.since, const OwnedSince.app());
      expect(_rowText(Strings.date(DateTime(2020, 3, 10))), findsOneWidget);
    });

    testWidgets('Only the year: pick one from the list and save', (
      tester,
    ) async {
      final store = await _pump(tester, _owned());
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('owned-year')));
      await tester.pumpAndSettle();
      // The list opens on the year of the date shown (2020).
      expect(find.byKey(const ValueKey('owned-year-2020')), findsOneWidget);
      final year = find.byKey(const ValueKey('owned-year-2015'));
      await tester.dragUntilVisible(
        year,
        find.byKey(const ValueKey('owned-year-list')),
        const Offset(0, -60),
      );
      await tester.ensureVisible(year);
      await tester.pumpAndSettle();
      await tester.tap(year);
      await tester.pumpAndSettle();
      await tester.tap(_save);
      await tester.pumpAndSettle();

      final e = store.value.entryOf('alpha')!;
      expect(e.since, const OwnedSince.inYear(2015));
      expect(e.added, DateTime(2020, 3, 10));
      expect(_rowText(Strings.ownedSinceYear(2015)), findsOneWidget);
    });

    testWidgets('the year list reaches back to 1990 and not before', (
      tester,
    ) async {
      await _pump(tester, _owned());
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('owned-year')));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.byKey(const ValueKey('owned-year-1990')),
        find.byKey(const ValueKey('owned-year-list')),
        const Offset(0, -200),
      );
      expect(find.byKey(const ValueKey('owned-year-1990')), findsOneWidget);
      expect(find.byKey(const ValueKey('owned-year-1989')), findsNothing);
    });

    testWidgets("I do not know saves 'unknown'", (tester) async {
      final store = await _pump(tester, _owned());
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('owned-unknown')));
      await tester.pumpAndSettle();
      await tester.tap(_save);
      await tester.pumpAndSettle();
      expect(store.value.entryOf('alpha')!.since, const OwnedSince.unknown());
      expect(_rowText(Strings.ownedDateUnknown), findsOneWidget);
    });

    testWidgets('Exact date: the calendar stops at today and saves a day', (
      tester,
    ) async {
      final store = await _pump(tester, _owned());
      await _open(tester);
      // The sheet starts on the exact date shown.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('owned-pick-day')),
          matching: find.textContaining(Strings.date(DateTime(2020, 3, 10))),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('owned-pick-day')));
      await tester.pumpAndSettle();
      final picker = tester.widget<CalendarDatePicker>(
        find.byType(CalendarDatePicker),
      );
      final now = DateTime.now();
      expect(picker.firstDate, DateTime(1990));
      expect(picker.lastDate, DateTime(now.year, now.month, now.day));

      await tester.tap(find.text('15'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(_save);
      await tester.pumpAndSettle();

      final e = store.value.entryOf('alpha')!;
      expect(e.since, OwnedSince.exact(DateTime(2020, 3, 15)));
      expect(e.added, DateTime(2020, 3, 10));
      expect(_rowText(Strings.date(DateTime(2020, 3, 15))), findsOneWidget);
    });

    testWidgets('an existing year opens on that year', (tester) async {
      final store = await _pump(
        tester,
        _owned(since: const OwnedSince.inYear(2003)),
      );
      await _open(tester);
      expect(find.byKey(const ValueKey('owned-year-2003')), findsOneWidget);
      await tester.tap(_save);
      await tester.pumpAndSettle();
      expect(
        store.value.entryOf('alpha')!.since,
        const OwnedSince.inYear(2003),
      );
    });

    testWidgets('it fits a small phone at large text without overflow', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await _pump(tester, _owned(), size: const Size(320, 560));
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('owned-year')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_save, findsOneWidget);
    });
  });
}
