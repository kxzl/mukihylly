import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_motion.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';
import 'package:mukihylly/ui/screens/settings/setting_row.dart';

import '../../helpers/fake_catalog.dart';

/// Opens the app on a tall phone, so every note is on screen at once.
Future<CollectionStore> pumpApp(
  WidgetTester tester, {
  AppSettings settings = const AppSettings(),
  String? route,
}) async {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = fakeCollection(settings: settings);
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
    ),
  );
  if (route != null) {
    tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
    await tester.pumpAndSettle();
  }
  return store;
}

/// The pill named [label] in the row titled [row].
Finder pill(String row, String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is SettingRow && w.title == row),
  matching: find.widgetWithText(ChoiceChip, label),
);

Future<void> pick(WidgetTester tester, String row, String label) async {
  await tester.tap(pill(row, label));
  await tester.pumpAndSettle();
}

Brightness brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).last)).brightness;

void main() {
  group('pickers change the store', () {
    testWidgets('theme, motion, opens with, sort and currency', (tester) async {
      final store = await pumpApp(tester, route: AppRoutes.settings);

      await pick(tester, Strings.themeTitle, Strings.themeDark);
      expect(store.value.settings.theme, ThemeSetting.dark);
      await pick(tester, Strings.themeTitle, Strings.themeLight);
      expect(store.value.settings.theme, ThemeSetting.light);
      await pick(tester, Strings.motionTitle, Strings.motionFull);
      expect(store.value.settings.motion, MotionSetting.full);
      await pick(tester, Strings.motionTitle, Strings.motionReduced);
      expect(store.value.settings.motion, MotionSetting.reduced);
      await pick(tester, Strings.defaultViewTitle, Strings.defaultViewMissing);
      expect(store.value.settings.homeView, HomeView.missing);
      await pick(tester, Strings.sortTitle, Strings.sortSeries);
      expect(store.value.settings.sort, SortOrder.series);
      await pick(tester, Strings.sortTitle, Strings.sortYear);
      expect(store.value.settings.sort, SortOrder.year);
      await pick(tester, Strings.currencyTitle, 'NOK');
      expect(store.value.settings.currency, DisplayCurrency.nok);
      await pick(tester, Strings.currencyTitle, 'SEK');
      expect(store.value.settings.currency, DisplayCurrency.sek);
    });

    testWidgets('the row and the pill show the stored choice', (tester) async {
      await pumpApp(
        tester,
        route: AppRoutes.settings,
        settings: const AppSettings(
          sort: SortOrder.year,
          currency: DisplayCurrency.sek,
        ),
      );

      expect(find.text(Strings.sortYearState), findsOneWidget);
      expect(find.text(Strings.currencyState('SEK')), findsOneWidget);
      expect(
        tester.widget<ChoiceChip>(pill(Strings.sortTitle, Strings.sortYear)),
        isA<ChoiceChip>().having((c) => c.selected, 'selected', isTrue),
      );
      expect(
        tester
            .widget<ChoiceChip>(pill(Strings.sortTitle, Strings.sortName))
            .selected,
        isFalse,
      );

      await pick(tester, Strings.sortTitle, Strings.sortName);
      expect(find.text(Strings.sortNameState), findsOneWidget);
      expect(find.text(Strings.sortYearState), findsNothing);
    });

    testWidgets('language stays English and the others cannot be picked', (
      tester,
    ) async {
      final store = await pumpApp(tester, route: AppRoutes.settings);

      expect(find.text(Strings.languageState), findsOneWidget);
      for (final other in [
        Strings.languageNorwegian,
        Strings.languageFinnish,
        Strings.languageSwedish,
      ]) {
        await tester.tap(pill(Strings.languageTitle, other));
        await tester.pumpAndSettle();
      }
      expect(store.value.settings.language, 'en');
      expect(
        tester
            .widget<ChoiceChip>(
              pill(Strings.languageTitle, Strings.languageEnglish),
            )
            .selected,
        isTrue,
      );
    });

    testWidgets('rows with no store field still say Coming later', (
      tester,
    ) async {
      await pumpApp(tester, route: AppRoutes.settings);

      for (final row in [
        Strings.catalogTitle,
        Strings.exportTitle,
        Strings.importTitle,
        Strings.picturesTitle,
      ]) {
        await tester.tap(find.text(row));
        await tester.pump();
        expect(find.text(Strings.comingLater), findsOneWidget, reason: row);
        await tester.pump(const Duration(seconds: 6));
      }
    });
  });

  group('settings take effect at once', () {
    testWidgets('theme switches the brightness of the app', (tester) async {
      await pumpApp(tester, route: AppRoutes.settings);
      expect(brightness(tester), Brightness.light);

      await pick(tester, Strings.themeTitle, Strings.themeDark);
      await tester.pump(const Duration(seconds: 1));
      expect(brightness(tester), Brightness.dark);

      await pick(tester, Strings.themeTitle, Strings.themeLight);
      await tester.pump(const Duration(seconds: 1));
      expect(brightness(tester), Brightness.light);
    });

    testWidgets('motion reduced sets disableAnimations, full clears it', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures.allOn;
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pumpApp(tester, route: AppRoutes.settings);
      bool disabled() =>
          MediaQuery.of(tester.element(find.byType(Scaffold).last))
              .disableAnimations;
      bool reduced() =>
          AppMotion.of(tester.element(find.byType(Scaffold).last)).reduced;
      expect(disabled(), isTrue);

      await pick(tester, Strings.motionTitle, Strings.motionFull);
      expect(disabled(), isFalse);
      expect(reduced(), isFalse);

      await pick(tester, Strings.motionTitle, Strings.motionReduced);
      expect(disabled(), isTrue);
      expect(reduced(), isTrue);
    });
  });

  group('opens with', () {
    testWidgets('the shelf is the default tab', (tester) async {
      await pumpApp(tester);

      expect(
        tester.widget<HomeScreen>(find.byType(HomeScreen)).tab,
        HomeTab.shelf,
      );
    });

    testWidgets('Not yet owned opens that tab at start', (tester) async {
      await pumpApp(
        tester,
        settings: const AppSettings(homeView: HomeView.missing),
      );

      expect(
        tester.widget<HomeScreen>(find.byType(HomeScreen)).tab,
        HomeTab.missing,
      );
    });

    testWidgets('the picker decides the tab of the next start', (tester) async {
      final store = await pumpApp(tester, route: AppRoutes.settings);
      await pick(tester, Strings.defaultViewTitle, Strings.defaultViewMissing);

      // The screen under Settings is not flipped by the change.
      expect(
        tester
            .widget<HomeScreen>(find.byType(HomeScreen, skipOffstage: false))
            .tab,
        HomeTab.shelf,
      );

      // A new start reads the stored choice.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store,
        ),
      );
      expect(
        tester.widget<HomeScreen>(find.byType(HomeScreen)).tab,
        HomeTab.missing,
      );
    });
  });

  group('scenery', () {
    testWidgets('the style pills and the scene list change the store', (
      tester,
    ) async {
      final store = await pumpApp(tester, route: AppRoutes.scenery);
      expect(store.value.settings.scenery, AppSettings.randomScenery);

      await tester.tap(find.widgetWithText(ChoiceChip, Strings.sceneStyleInk));
      await tester.pumpAndSettle();
      expect(store.value.settings.sceneStyle, SceneStyleSet.ink);
      await tester.tap(find.widgetWithText(ChoiceChip, Strings.sceneStyleBoth));
      await tester.pumpAndSettle();
      expect(store.value.settings.sceneStyle, SceneStyleSet.both);

      await tester.tap(find.byKey(const ValueKey('ink-starry-verandah')));
      await tester.pumpAndSettle();
      expect(store.value.settings.scenery, 'ink-starry-verandah');

      await tester.tap(find.byKey(const ValueKey(AppSettings.randomScenery)));
      await tester.pumpAndSettle();
      expect(store.value.settings.scenery, AppSettings.randomScenery);
    });

    testWidgets('the Settings row names the chosen scene', (tester) async {
      final store = await pumpApp(tester, route: AppRoutes.settings);
      expect(find.text(Strings.sceneryRandomState), findsOneWidget);

      store.updateSettings((s) => s.copyWith(scenery: 'pencil-snowy-pond'));
      await tester.pump();
      expect(
        find.text(Strings.sceneryFixedState('Snowy Pond')),
        findsOneWidget,
      );

      // A scene id that is no longer in the list reads as random.
      store.updateSettings((s) => s.copyWith(scenery: 'gone'));
      await tester.pump();
      expect(find.text(Strings.sceneryRandomState), findsOneWidget);
    });

    test('the scene list matches assets/scenes/scenes.json', () {
      final json = jsonDecode(
        File('assets/scenes/scenes.json').readAsStringSync(),
      ) as List;
      final free = [
        for (final s in json.cast<Map<String, dynamic>>())
          if (s['unlock'] == null) (s['id'], s['title'], s['style']),
      ];

      expect([for (final s in scenes) (s.id, s.title, s.style.name)], free);
    });
  });
}
