import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';

import '../helpers/fake_catalog.dart';

void main() {
  tearDown(() => L10n.setLanguage('en'));

  test('the first language of the phone that the app has, else English', () {
    String of(List<String> codes) => L10n.resolve(AppSettings.phoneLanguage, [
      for (final c in codes) Locale(c),
    ]);
    for (final norwegian in ['nb', 'nn', 'no']) {
      expect(of([norwegian]), 'nb');
    }
    expect(of(['fi']), 'fi');
    expect(of(['sv']), 'sv');
    expect(of(['de']), 'en');
    expect(of(['de', 'fi', 'sv']), 'fi');
    expect(of(['en', 'fi']), 'en');
    expect(of([]), 'en');
    expect(L10n.resolve('sv', const [Locale('fi')]), 'sv');
  });

  test('new settings follow the phone, saved ones keep their language', () {
    expect(const AppSettings().language, AppSettings.phoneLanguage);
    expect(AppSettings.fromJson(null).language, AppSettings.phoneLanguage);
    // What earlier versions saved, chosen or not.
    expect(AppSettings.fromJson({'language': 'en'}).language, 'en');
    // A change of something else keeps "not chosen".
    final other = const AppSettings().copyWith(sort: SortOrder.year);
    expect(
      AppSettings.fromJson(other.toJson()).language,
      AppSettings.phoneLanguage,
    );
  });

  Future<CollectionStore> pump(
    WidgetTester tester, {
    AppSettings settings = const AppSettings(),
  }) async {
    final store = fakeCollection(settings: settings);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  void phone(WidgetTester tester, List<Locale> locales) {
    tester.platformDispatcher.localesTestValue = locales;
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  }

  testWidgets('a Finnish phone starts in Finnish and follows a change', (
    tester,
  ) async {
    phone(tester, const [Locale('fi', 'FI')]);
    await pump(tester);
    expect(L10n.language, 'fi');
    expect(find.text(Strings.addFirstTitle), findsOneWidget);
    expect(find.text('Lisää ensimmäinen muki'), findsOneWidget);

    phone(tester, const [Locale('nn', 'NO')]);
    await tester.pumpAndSettle();
    expect(find.text('Legg til ditt første krus'), findsOneWidget);
  });

  testWidgets('a choice made in Settings wins over the phone', (tester) async {
    phone(tester, const [Locale('fi', 'FI')]);
    final store = await pump(tester);
    store.updateSettings((s) => s.copyWith(language: 'sv'));
    await tester.pumpAndSettle();
    expect(L10n.language, 'sv');

    phone(tester, const [Locale('nb', 'NO')]);
    await tester.pumpAndSettle();
    expect(L10n.language, 'sv');
  });
}
