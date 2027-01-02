// A language change sorts the lists again and renames the series.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/overview/overview_tiles.dart';

import '../helpers/fake_catalog.dart';

Catalog _catalog() => Catalog.fromJson({
  'version': 1,
  'mugs': [
    {
      'id': 'a',
      'name': 'Apple',
      'name_nb': 'Zebra',
      'series': 'Brook',
      'series_nb': 'Bekk',
    },
    {'id': 'b', 'name': 'Berry', 'name_nb': 'Bjorn', 'series': 'Brook'},
  ],
});

void main() {
  tearDown(() => L10n.setLanguage('en'));

  Future<CollectionStore> pump(WidgetTester tester, String route) async {
    tester.view
      ..physicalSize = const Size(400, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = fakeCollection();
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: _catalog()),
        collection: store,
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(route);
    await tester.pumpAndSettle();
    return store;
  }

  void phone(WidgetTester tester, String code) {
    tester.platformDispatcher.localesTestValue = [Locale(code)];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  }

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text).first).dy;

  testWidgets('Missing sorts again after a language change in Settings', (
    tester,
  ) async {
    final store = await pump(tester, AppRoutes.missing);
    expect(top(tester, 'Apple'), lessThan(top(tester, 'Berry')));

    store.updateSettings((s) => s.copyWith(language: 'nb'));
    await tester.pumpAndSettle();

    expect(top(tester, 'Bjorn'), lessThan(top(tester, 'Zebra')));
  });

  testWidgets('Find sorts again after the phone language changes', (
    tester,
  ) async {
    phone(tester, 'en');
    await pump(tester, AppRoutes.find);
    expect(top(tester, 'Apple'), lessThan(top(tester, 'Berry')));

    phone(tester, 'nb');
    await tester.pumpAndSettle();

    expect(top(tester, 'Bjorn'), lessThan(top(tester, 'Zebra')));
  });

  testWidgets('Overview renames its series after the phone language changes', (
    tester,
  ) async {
    phone(tester, 'en');
    await pump(tester, AppRoutes.overview);
    String label() =>
        tester.widget<SeriesRow>(find.byType(SeriesRow)).progress.label;
    expect(label(), 'Brook');

    phone(tester, 'nb');
    await tester.pumpAndSettle();

    expect(L10n.language, 'nb');
    expect(label(), 'Bekk');
  });

}
