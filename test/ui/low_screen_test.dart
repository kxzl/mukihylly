// A phone on its side: the picture is only the strip behind the sign, and the
// two ways to add the first mug are whole above the tabs.

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';
import '../helpers/fixture_catalog.dart';

Future<void> _pump(WidgetTester tester, Size size, String language) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1
    ..padding = const FakeViewPadding(top: 28, bottom: 24)
    ..viewPadding = const FakeViewPadding(top: 28, bottom: 24);
  addTearDown(tester.view.reset);
  addTearDown(() => L10n.setLanguage('en'));
  L10n.setLanguage(language);
  final store = fakeCollection(settings: AppSettings(language: language));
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
}

Finder _key(String value) => find.byKey(ValueKey(value));

BookPageState _page(WidgetTester tester) =>
    BookPage.of(tester.element(_key('empty-camera')));

void main() {
  setUpAll(loadBundledFonts);

  for (final language in L10n.supported) {
    testWidgets('on its side, $language: both buttons are whole above the '
        'tabs', (tester) async {
      await _pump(tester, const Size(914, 411), language);
      final tabs = tester.getRect(find.byType(BookTabs)).top;
      for (final name in ['empty-camera', 'empty-name']) {
        expect(tester.getRect(_key(name)).bottom, lessThanOrEqualTo(tabs));
        expect(_key(name).hitTestable(), findsOneWidget);
      }
      final page = _page(tester);
      expect(page.floorTop, page.bandBottom);
      // Under a quarter of the screen, status bar left out.
      expect(page.floorTop - 28, lessThan(411 / 4));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('upright keeps the picture and one button over the other', (
    tester,
  ) async {
    await _pump(tester, const Size(411, 914), 'en');
    final page = _page(tester);
    expect(page.floorTop, BookTokens.creaseTall * 914);
    expect(
      tester.getRect(_key('empty-name')).top,
      greaterThan(tester.getRect(_key('empty-camera')).bottom),
    );
  });
}
