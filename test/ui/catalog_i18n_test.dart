// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/mug_search.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/overview/overview_stats.dart';
import 'package:mukihylly/ui/screens/missing/missing_filters.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_order.dart';

import '../helpers/fake_catalog.dart';

Catalog _catalog() => Catalog.fromJson({
  'version': 1,
  'mugs': [
    {
      'id': 'm-1',
      'name': 'Snow Lantern',
      'series': 'Winter mugs',
      'series_nb': 'Vinterkrus',
      'name_nb': 'Snølykt',
      'description': 'A lantern in the snow.',
      'description_nb': 'En lykt i snøen.',
    },
    {'id': 'm-2', 'name': 'Zebra Mug', 'name_nb': 'Aking'},
    {'id': 'm-3', 'name': 'Midsummer'},
  ],
});

CollectionEntry _owned() =>
    CollectionEntry(mark: Mark.owned, added: DateTime(2026, 1, 1));

Future<CollectionStore> _pump(WidgetTester tester, {String? route}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = fakeCollection(
    entries: {
      for (final id in ['m-1', 'm-2', 'm-3']) id: _owned(),
    },
  );
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: _catalog()),
      collection: store,
    ),
  );
  await tester.pumpAndSettle();
  if (route != null) {
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(route);
    await tester.pumpAndSettle();
  }
  return store;
}

String _sign(WidgetTester tester) =>
    tester.widget<PencilSignTitle>(find.byType(PencilSignTitle)).text;

void main() {
  tearDown(() => L10n.setLanguage('en'));

  testWidgets('the shelf shows names in the language and falls back', (
    tester,
  ) async {
    final store = await _pump(tester);
    expect(find.text('Snow Lantern'), findsOneWidget);
    expect(find.text('Snølykt'), findsNothing);

    store.updateSettings((s) => s.copyWith(language: 'nb'));
    await tester.pumpAndSettle();

    expect(find.text('Snølykt'), findsOneWidget);
    expect(find.text('Snow Lantern'), findsNothing);
    expect(find.text('Aking'), findsOneWidget);
    // No Norwegian name: the English one stays.
    // The test font is wide: the name may be hyphenated on the shelf.
    expect(
      find.byWidgetPredicate(
        (w) => w is Text && w.semanticsLabel == 'Midsummer',
      ),
      findsOneWidget,
    );

    store.updateSettings((s) => s.copyWith(language: 'en'));
    await tester.pumpAndSettle();
    expect(find.text('Snow Lantern'), findsOneWidget);
  });

  testWidgets('the detail page switches name, series and description', (
    tester,
  ) async {
    final store = await _pump(tester, route: AppRoutes.mug('m-1'));
    expect(_sign(tester), 'Snow Lantern');
    expect(find.text('Winter mugs'), findsOneWidget);
    expect(find.text('A lantern in the snow.'), findsOneWidget);

    store.updateSettings((s) => s.copyWith(language: 'nb'));
    await tester.pumpAndSettle();

    expect(_sign(tester), 'Snølykt');
    expect(find.text('Vinterkrus'), findsOneWidget);
    expect(find.text('En lykt i snøen.'), findsOneWidget);
  });

  testWidgets('the detail page of a mug with no translation stays English', (
    tester,
  ) async {
    final store = await _pump(tester, route: AppRoutes.mug('m-3'));
    store.updateSettings((s) => s.copyWith(language: 'nb'));
    await tester.pumpAndSettle();

    expect(_sign(tester), 'Midsummer');
  });

  test('search matches the name in both languages', () {
    final catalog = _catalog();
    final lantern = catalog.mugs.first;
    L10n.setLanguage('nb');
    bool finds(String q) =>
        searchMugs(catalog, catalog.mugs, q).contains(lantern);

    expect(finds('snølykt'), isTrue);
    expect(finds('lantern'), isTrue);
    expect(finds('xyz'), isFalse);
  });

  test('sorting by name follows the language', () {
    final mugs = _catalog().mugs;
    String order(SortOrder o) => sortedMugs(mugs, o).map((m) => m.id).join(',');

    List<String> shelf() => sortedOwnedMugs(
      mugs,
      (_) => true,
      SortOrder.name,
    ).map((m) => m.id).toList();

    // English: Midsummer, Snow Lantern, Zebra Mug.
    expect(order(SortOrder.name), 'm-3,m-1,m-2');
    expect(shelf(), ['m-3', 'm-1', 'm-2']);

    L10n.setLanguage('nb');
    // Norwegian: Aking, Midsummer, Snølykt.
    expect(order(SortOrder.name), 'm-2,m-3,m-1');
    expect(shelf(), ['m-2', 'm-3', 'm-1']);
  });

  test('the overview labels a series in the language, keyed in English', () {
    final stats = computeOverviewStats(mugs: _catalog().mugs, entries: {});
    final winter = stats.series.firstWhere((s) => s.name == 'Winter mugs');

    expect(winter.label, 'Winter mugs');
    L10n.setLanguage('nb');
    final nb = computeOverviewStats(mugs: _catalog().mugs, entries: {});
    final winterNb = nb.series.firstWhere((s) => s.name == 'Winter mugs');
    expect(winterNb.label, 'Vinterkrus');
    expect(winterNb.name, 'Winter mugs');
  });
}
