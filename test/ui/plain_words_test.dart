// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/fake_catalog.dart';

/// Opens the app on a 360 x 640 phone, at the largest text if [largest].
Future<void> _open(
  WidgetTester tester, {
  String? route,
  String language = 'en',
  bool largest = false,
  Map<String, CollectionEntry>? entries,
}) async {
  tester.view
    ..physicalSize = const Size(360, 640)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (largest) {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  addTearDown(() => L10n.setLanguage('en'));
  final store = fakeCollection(
    entries: entries ?? const {},
    settings: AppSettings(
      language: language,
      uiSize: largest ? UiSize.extraLarge : UiSize.normal,
    ),
  );
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
    ),
  );
  await tester.pumpAndSettle();
  if (route != null) {
    tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
    await tester.pumpAndSettle();
  }
}

Finder _sign(String title) =>
    find.byWidgetPredicate((w) => w is PencilSignTitle && w.text == title);

final _owned = {
  'vd-1991-lantern': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
};

void main() {
  testWidgets('the sign says the page you are on, with the number of mugs', (
    tester,
  ) async {
    await _open(tester, entries: _owned);
    expect(_sign(Strings.tabShelf), findsOneWidget);
    expect(find.text(Strings.mugCount(1)), findsOneWidget);
    expect(_sign(Strings.appName), findsNothing);

    await tester.tap(find.text(Strings.tabMissing));
    await tester.pumpAndSettle();
    expect(_sign(Strings.tabMissing), findsOneWidget);

    await tester.tap(find.text(Strings.navOverview));
    await tester.pumpAndSettle();
    expect(_sign(Strings.navOverview), findsOneWidget);
  });

  testWidgets('an empty shelf keeps the name of the app', (tester) async {
    await _open(tester);
    expect(_sign(Strings.appName), findsOneWidget);
  });

  for (final lang in L10n.supported) {
    testWidgets('no tab word breaks or is cut at the largest text ($lang)', (
      tester,
    ) async {
      await _open(tester, language: lang, largest: true);

      for (final word in [
        Strings.tabShelf,
        Strings.tabMissing,
        Strings.navOverview,
      ]) {
        final label = find.descendant(
          of: find.byType(BookTabs),
          matching: find.text(word),
        );
        final paragraph = tester.renderObject<RenderParagraph>(label);
        expect(paragraph.didExceedMaxLines, isFalse, reason: word);
        final box = tester.getRect(label);
        expect(box.left, greaterThanOrEqualTo(0), reason: word);
        expect(box.right, lessThanOrEqualTo(360), reason: word);
      }
      expect(
        find.descendant(
          of: find.byType(RibbonBookmark),
          matching: find.text(Strings.navSettings),
        ),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byType(RibbonBookmark)).width,
        greaterThanOrEqualTo(60),
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final largest in [false, true]) {
    testWidgets('Back is a word on a corner that works at the very edge '
        '(largest: $largest)', (tester) async {
      await _open(tester, route: AppRoutes.settings, largest: largest);

      final back = find.byType(DogEarBack);
      expect(
        find.descendant(of: back, matching: find.text(Strings.back)),
        findsOneWidget,
      );
      final size = tester.getSize(back);
      expect(size.width, greaterThanOrEqualTo(80));
      expect(size.height, greaterThanOrEqualTo(56));
      final corner = tester.getTopLeft(back);
      expect(corner.dx, 0);

      await tester.tapAt(corner + const Offset(1, 10));
      await tester.pumpAndSettle();
      expect(back, findsNothing);
    });
  }
}
