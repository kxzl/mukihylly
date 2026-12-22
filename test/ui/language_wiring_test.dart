// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';

import '../helpers/fake_catalog.dart';

void main() {
  tearDown(() => L10n.setLanguage('en'));

  testWidgets('starts in the saved language', (tester) async {
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: fakeCollection(settings: const AppSettings(language: 'sv')),
      ),
    );

    expect(L10n.language, 'sv');
    expect(find.text('Mina muggar'), findsOneWidget);
    expect(find.text(Strings.tabShelf), findsOneWidget);
    expect(
      Localizations.localeOf(tester.element(find.byType(HomeScreen))),
      const Locale('sv'),
    );
  });

  testWidgets('a language change reaches every screen on the stack', (
    tester,
  ) async {
    final store = fakeCollection();
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed(AppRoutes.settings);
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsWidgets);

    store.updateSettings((s) => s.copyWith(language: 'nb'));
    await tester.pumpAndSettle();

    // The Settings screen on top and the home screen under it.
    expect(find.text('Innstillinger'), findsWidgets);
    expect(find.text('Settings'), findsNothing);
    final home = find.byType(HomeScreen, skipOffstage: false);
    expect(
      find.descendant(
        of: home,
        matching: find.text('Mine krus', skipOffstage: false),
        skipOffstage: false,
      ),
      findsWidgets,
    );
    // Material's own texts follow too.
    expect(
      MaterialLocalizations.of(
        tester.element(find.byType(HomeScreen, skipOffstage: false)),
      ).backButtonTooltip,
      isNot('Back'),
    );

    store.updateSettings((s) => s.copyWith(language: 'en'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Innstillinger'), findsNothing);
  });
}
