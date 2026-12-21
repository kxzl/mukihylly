// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/find_screen.dart';
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

CollectionEntry entry(Mark mark, {int duplicates = 0, num? value}) =>
    CollectionEntry(
      mark: mark,
      added: DateTime(2026, 12, 1),
      duplicates: duplicates,
      value: value,
    );

Future<CollectionStore> pumpFind(
  WidgetTester tester, {
  Map<String, CollectionEntry> entries = const {},
  int extra = 0,
  String route = AppRoutes.find,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = fakeCollection(entries: entries);
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog(extra: extra)),
      collection: store,
    ),
  );
  tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
  await tester.pumpAndSettle();
  return store;
}

Future<void> type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText), text);
  await tester.pumpAndSettle();
}

Finder key(String value) => find.byKey(ValueKey(value));

void main() {
  testWidgets('before typing it lists every mug with the answer', (
    tester,
  ) async {
    await pumpFind(
      tester,
      entries: {
        'alpha': entry(Mark.owned),
        'beta': entry(Mark.owned, duplicates: 2),
        'gamma': entry(Mark.wishlist),
      },
    );

    expect(find.text(Strings.mugCount(4)), findsOneWidget);
    expect(find.text(Strings.youHaveIt), findsOneWidget);
    expect(find.text(Strings.youHaveCount(3)), findsOneWidget);
    expect(find.text(Strings.youDoNotHaveIt), findsNWidgets(2));
    expect(find.text(Strings.onYourWishlist), findsOneWidget);
    // An owned mug has no buttons; a wished one only "I have it".
    expect(key('have-alpha'), findsNothing);
    expect(key('have-gamma'), findsOneWidget);
    expect(key('want-gamma'), findsNothing);
    expect(key('want-delta'), findsOneWidget);
    expect(find.text(Strings.findClear), findsNothing);
  });

  testWidgets('"I have it" keeps the page and Undo takes it back', (
    tester,
  ) async {
    final store = await pumpFind(tester);
    await type(tester, 'delta');

    await tester.tap(key('have-delta'));
    await tester.pumpAndSettle();
    expect(store.value.markOf('delta'), Mark.owned);
    expect(find.byType(FindScreen), findsOneWidget);
    expect(find.text(Strings.youHaveIt), findsOneWidget);

    // Undo does not time out.
    await tester.pump(const Duration(minutes: 1));
    await tester.tap(key('undo-delta'));
    await tester.pumpAndSettle();
    expect(store.value.markOf('delta'), isNull);
    expect(find.text(Strings.youDoNotHaveIt), findsOneWidget);
  });

  testWidgets('Undo of "I have it" on a wished mug keeps what it had', (
    tester,
  ) async {
    final wished = entry(Mark.wishlist, value: 20);
    final store = await pumpFind(tester, entries: {'delta': wished});
    await tester.tap(key('have-delta'));
    await tester.pumpAndSettle();
    await tester.tap(key('undo-delta'));
    await tester.pumpAndSettle();
    expect(store.value.entryOf('delta'), wished);
  });

  testWidgets('Undo goes when the mug is changed elsewhere', (tester) async {
    final store = await pumpFind(tester);
    await tester.tap(key('want-delta'));
    await tester.pumpAndSettle();
    expect(store.value.markOf('delta'), Mark.wishlist);
    expect(key('undo-delta'), findsOneWidget);

    store.setNote('delta', 'from the mug page');
    await tester.pumpAndSettle();
    expect(key('undo-delta'), findsNothing);
  });

  testWidgets('a row opens the mug and Back returns to the same search', (
    tester,
  ) async {
    await pumpFind(tester);
    await type(tester, 'gamma');
    await tester.tap(find.text('Gamma Mug'));
    await tester.pumpAndSettle();
    expect(find.byType(MugDetailScreen), findsOneWidget);

    AppRoutes.back(tester.element(find.byType(MugDetailScreen)));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      'gamma',
    );
    expect(find.text(Strings.mugCount(1)), findsOneWidget);
  });

  testWidgets('no match says so, shows close names and a way back', (
    tester,
  ) async {
    await pumpFind(tester);
    await type(tester, 'gama');
    expect(find.text(Strings.noSuchMug), findsOneWidget);
    expect(find.text(Strings.closeNames), findsOneWidget);
    expect(find.text('Gamma Mug'), findsOneWidget);
    // No scanner here, so no camera button.
    expect(key('find-camera'), findsNothing);

    await tester.tap(key('find-all'));
    await tester.pumpAndSettle();
    expect(find.text(Strings.mugCount(4)), findsOneWidget);
  });

  testWidgets('Clear is a word and empties the field', (tester) async {
    await pumpFind(tester);
    await type(tester, 'alpha');
    await tester.tap(find.text(Strings.findClear));
    await tester.pumpAndSettle();
    expect(find.text(Strings.mugCount(4)), findsOneWidget);
  });

  testWidgets('each row says the answer to a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpFind(tester, entries: {'alpha': entry(Mark.owned)});
    expect(
      find.bySemanticsLabel(
        'Alpha Mug, ${Strings.mugMeta(2001, 'Brook')}, ${Strings.youHaveIt}',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('builds only the rows on screen with a large catalog', (
    tester,
  ) async {
    await pumpFind(tester, extra: 500);
    expect(find.byKey(const ValueKey('find-extra-499')), findsNothing);
    expect(find.text(Strings.youDoNotHaveIt).evaluate().length, lessThan(40));
  });

  group('the shelf buttons', () {
    testWidgets('Find opens the Find page, also on a series shelf', (
      tester,
    ) async {
      await pumpFind(
        tester,
        route: AppRoutes.shelfSeries('Brook'),
        entries: {'alpha': entry(Mark.owned)},
      );
      expect(key('shelf-add'), findsOneWidget);
      await tester.tap(key('shelf-find'));
      await tester.pumpAndSettle();
      expect(find.byType(FindScreen), findsOneWidget);
    });

    testWidgets('stay at the top while the shelf scrolls', (tester) async {
      await pumpFind(
        tester,
        route: AppRoutes.shelf,
        extra: 150,
        entries: {for (var i = 0; i < 150; i++) 'extra-$i': entry(Mark.owned)},
      );
      final list = find.byType(CustomScrollView).last;
      await tester.drag(list, const Offset(0, -3000));
      await tester.pumpAndSettle();
      final at = tester.getRect(key('shelf-find'));
      await tester.drag(list, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.getRect(key('shelf-find')), at);
    });
  });
}
