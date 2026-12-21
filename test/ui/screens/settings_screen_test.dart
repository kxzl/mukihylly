import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_size.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/folder_copy.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/recognition_repository.dart';
import 'package:mukihylly/data/scene_pack_repository.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/backup_scope.dart';
import 'package:mukihylly/ui/catalog_refresh_scope.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/image_pack_scope.dart';
import 'package:mukihylly/ui/recognition_files_scope.dart';
import 'package:mukihylly/ui/scene_pack_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';
import 'package:mukihylly/ui/screens/settings_screen.dart';
import 'package:mukihylly/ui/screens/sponsors_screen.dart';
import 'package:mukihylly/ui/screens/settings/printed_panel.dart';
import 'package:mukihylly/ui/screens/settings/setting_row.dart';
import 'package:mukihylly/ui/screens/settings/setting_segments.dart';

import '../../helpers/fake_catalog.dart';

/// Opens the app on a tall phone, so every note is on screen at once.
Future<CollectionStore> pumpApp(
  WidgetTester tester, {
  AppSettings settings = const AppSettings(),
  String? route,
}) async {
  tester.view.physicalSize = const Size(800, 8000);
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

/// Opens only the Settings screen on a phone 360 dp wide. The screen under it
/// in [pumpApp] is not part of what this checks.
Future<CollectionStore> pumpSettingsNarrow(
  WidgetTester tester, {
  ThemeData? theme,
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(360, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = fakeCollection();
  addTearDown(store.dispose);
  final repository = fakeRepository(catalog: sampleCatalog());
  final refresh = CatalogRefresh(repository: repository, manifestUrl: '');
  addTearDown(refresh.dispose);
  final pack = ImagePackRepository(
    documents: () async => Directory.systemTemp,
    refresh: refresh,
  );
  addTearDown(pack.dispose);
  final scenePack = ScenePackRepository(
    documents: () async => Directory.systemTemp,
    refresh: refresh,
  );
  addTearDown(scenePack.dispose);
  final recognition = RecognitionRepository(
    documents: () async => Directory.systemTemp,
    refresh: refresh,
  );
  addTearDown(recognition.dispose);
  final status = BackupStatus();
  addTearDown(status.dispose);
  final backup = BackupService(
    store: store,
    documents: () async => Directory.systemTemp,
    temp: () async => Directory.systemTemp,
  );
  await tester.pumpWidget(
    CollectionScope(
      store: store,
      child: BackupScope(
        service: backup,
        status: status,
        autoCopy: AutoCopyService(
          backup: backup,
          status: status,
          platform: const ChannelFolderCopy(),
        ),
        // A large size, so the warning line is part of the layout check.
        measure: () async =>
            const BackupSize(bytes: 23000000, photos: 120, legacyPhotos: 5),
        child: CatalogRefreshScope(
          refresh: refresh,
          child: ImagePackScope(
            pack: pack,
            child: ScenePackScope(
              pack: scenePack,
              child: RecognitionFilesScope(
                files: recognition,
                child: MaterialApp(
                  theme: theme ?? AppTheme.light,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: TextScaler.linear(textScale)),
                    child: child!,
                  ),
                  home: const SettingsScreen(),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return store;
}

/// The segment named [label] in the row titled [row].
Finder pill(String row, String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is SettingRow && w.title == row),
  matching: find.widgetWithText(SettingSegment, label),
);

Future<void> pick(WidgetTester tester, String row, String label) async {
  await tester.tap(pill(row, label));
  await tester.pumpAndSettle();
}

Brightness brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).last)).brightness;

void main() {
  testWidgets('Settings has a Sponsors row that opens the sponsors page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = fakeCollection();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(AppRoutes.settings);
    await tester.pumpAndSettle();

    expect(find.text(Strings.groupAbout, skipOffstage: false), findsOneWidget);
    expect(find.text(Strings.groupThanks, skipOffstage: false), findsOneWidget);
    final row = find.text(Strings.sponsorsTitle, skipOffstage: false);
    expect(row, findsOneWidget);
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(SponsorsScreen), findsOneWidget);
  });

  group('on a 360 dp phone', () {
    testWidgets('no row overflows and every chip is a full tap target', (
      tester,
    ) async {
      await pumpSettingsNarrow(tester);

      expect(tester.takeException(), isNull);
      for (final element in tester.widgetList<SettingRow>(
        find.byType(SettingRow, skipOffstage: false),
      )) {
        expect(element.options.length, inInclusiveRange(2, 4));
      }
      for (final label in [
        Strings.languageEnglish,
        Strings.languageNorwegian,
        Strings.languageFinnish,
        Strings.languageSwedish,
        Strings.motionSystem,
        Strings.motionFull,
        Strings.motionReduced,
      ]) {
        final size = tester.getSize(
          find.widgetWithText(SettingSegment, label).first,
        );
        expect(size.height, greaterThanOrEqualTo(AppSizes.tap), reason: label);
        expect(size.width, lessThanOrEqualTo(360), reason: label);
      }
    });

    for (final lang in ['en', 'nb', 'fi', 'sv']) {
      testWidgets('text at 2.0 does not overflow ($lang)', (tester) async {
        L10n.setLanguage(lang);
        addTearDown(() => L10n.setLanguage('en'));
        await pumpSettingsNarrow(tester, textScale: 2);
        await tester.pump();

        expect(tester.takeException(), isNull);
        // Scroll to the end: every group builds once.
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -8000),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('each group is a tint band behind its heading, with no box', (
      tester,
    ) async {
      await pumpSettingsNarrow(tester);

      for (final heading in [
        Strings.groupLook,
        Strings.groupCollection,
        Strings.groupLanguage,
      ]) {
        expect(
          find.ancestor(
            of: find.text(heading),
            matching: find.byType(SettingsGroupHeader),
          ),
          findsOneWidget,
          reason: heading,
        );
      }
      // No group is a boxed panel any more: the page has none.
      expect(find.byType(PrintedPanel, skipOffstage: false), findsNothing);
      // The bands take the four note tints in turn.
      expect(
        [
          for (final h in tester.widgetList<SettingsGroupHeader>(
            find.byType(SettingsGroupHeader, skipOffstage: false),
          ))
            h.tint,
        ].take(5),
        [...settingsNoteTints, settingsNoteTints.first],
      );
      expect(settingsNoteTints.toSet(), PencilTint.values.toSet());
      // Lamp is not the top band, and the three groups of chips (their
      // selected wash is lavender) are not lavender.
      expect(settingsNoteTints.first, isNot(PencilTint.lamp));
      expect(settingsNoteTints.take(3), isNot(contains(PencilTint.lavender)));
      // Printed flat (owner decision D6): no card, no taped note, no sliver.
      expect(find.byType(PencilCard, skipOffstage: false), findsNothing);
      expect(find.byType(PencilNote, skipOffstage: false), findsNothing);
      // The rows between the headings are split by printed rules.
      expect(find.byType(PrintedRule, skipOffstage: false), findsWidgets);
    });

    testWidgets('each group has one standing doodle of 60 dp on its band', (
      tester,
    ) async {
      await pumpSettingsNarrow(tester);

      final kinds = [
        for (final d in tester.widgetList<PencilDoodleSticker>(
          find.byType(PencilDoodleSticker, skipOffstage: false),
        ))
          d.kind,
      ];
      // In the order of the groups on the page: Look, Collection, Language,
      // Catalog, Backup, Pictures, Thanks, About.
      expect(kinds, [
        PencilDoodleKind.mountain,
        PencilDoodleKind.cup,
        PencilDoodleKind.globe,
        PencilDoodleKind.book,
        PencilDoodleKind.box,
        PencilDoodleKind.frame,
        PencilDoodleKind.flower,
        PencilDoodleKind.letter,
      ]);
      expect(kinds.toSet(), PencilDoodleKind.notes.toSet());
      // The first doodle stands on the Look band, at its right end, and it
      // is the one piece that stands up in the group.
      final look = find.ancestor(
        of: find.text(Strings.groupLook),
        matching: find.byType(SettingsGroupHeader),
      );
      final doodle = find.descendant(
        of: look,
        matching: find.byType(PencilDoodleSticker),
      );
      expect(doodle, findsOneWidget);
      expect(
        find.descendant(of: look, matching: find.byType(StandUp)),
        findsOneWidget,
      );
      expect(tester.getSize(doodle), const Size.square(60));
      expect(
        tester.getTopRight(doodle).dx,
        greaterThan(tester.getCenter(look).dx),
      );
      // The doodle is clear of the heading.
      expect(
        tester.getTopLeft(doodle).dx,
        greaterThan(tester.getTopRight(find.text(Strings.groupLook)).dx),
      );
    });

    for (final (name, theme, colors) in [
      ('light', AppTheme.light, AppColors.light),
      ('dark', AppTheme.dark, AppColors.dark),
    ]) {
      testWidgets('headings are kit section titles ($name)', (tester) async {
        await pumpSettingsNarrow(tester, theme: theme);

        final heading = tester.widget<Text>(find.text(Strings.groupLook));
        expect(heading.style?.color, colors.ink);
        expect(heading.style?.fontSize, AppTextSizes.section);
        expect(
          find.ancestor(
            of: find.text(Strings.groupLook),
            matching: find.byType(PencilSectionTitle),
          ),
          findsOneWidget,
        );
        final state = tester.widget<Text>(
          find.text(Strings.sceneryRandomState),
        );
        expect(state.style?.color, colors.inkSoft);
      });
    }

    testWidgets('Motion offers System, Full and Reduced', (tester) async {
      await pumpSettingsNarrow(tester);

      final row = tester.widget<SettingRow<MotionSetting>>(
        find.byType(SettingRow<MotionSetting>),
      );
      expect(
        [for (final o in row.options) o.label],
        [Strings.motionSystem, Strings.motionFull, Strings.motionReduced],
      );
    });
  });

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
      await pick(tester, Strings.sortTitle, Strings.sortOwned);
      expect(store.value.settings.sort, SortOrder.owned);
      await pick(tester, Strings.currencyTitle, 'NOK');
      expect(store.value.settings.currency, DisplayCurrency.nok);
      await pick(tester, Strings.currencyTitle, 'SEK');
      expect(store.value.settings.currency, DisplayCurrency.sek);
    });

    testWidgets('"Add sure matches automatically" is off, and saves at once', (
      tester,
    ) async {
      final store = await pumpApp(tester, route: AppRoutes.settings);
      expect(store.value.settings.autoAddScans, isFalse);
      expect(find.text(Strings.scanAutoOffState), findsOneWidget);
      await pick(tester, Strings.scanAutoTitle, Strings.settingOn);
      expect(store.value.settings.autoAddScans, isTrue);
      expect(find.text(Strings.scanAutoOnState), findsOneWidget);
      await pick(tester, Strings.scanAutoTitle, Strings.settingOff);
      expect(store.value.settings.autoAddScans, isFalse);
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
        tester
            .widget<SettingSegment>(pill(Strings.sortTitle, Strings.sortYear))
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<SettingSegment>(pill(Strings.sortTitle, Strings.sortName))
            .selected,
        isFalse,
      );

      await pick(tester, Strings.sortTitle, Strings.sortName);
      expect(find.text(Strings.sortNameState), findsOneWidget);
      expect(find.text(Strings.sortYearState), findsNothing);
    });

    testWidgets('every language can be picked and the app follows', (
      tester,
    ) async {
      final store = await pumpApp(tester, route: AppRoutes.settings);
      addTearDown(() => L10n.setLanguage('en'));

      Finder segment(String label) =>
          find.widgetWithText(SettingSegment, label);
      bool selected(String label) =>
          tester.widget<SettingSegment>(segment(label)).selected;

      expect(selected(Strings.languageEnglish), isTrue);
      // The state line names the chosen language in itself.
      expect(
        find.descendant(
          of: find.byType(SettingRow<String>),
          matching: find.text(Strings.languageEnglish),
        ),
        findsNWidgets(2),
      );
      for (final (code, label) in [
        ('nb', Strings.languageNorwegian),
        ('fi', Strings.languageFinnish),
        ('sv', Strings.languageSwedish),
        ('en', Strings.languageEnglish),
      ]) {
        expect(tester.widget<SettingSegment>(segment(label)).enabled, isTrue);
        await tester.tap(segment(label));
        await tester.pumpAndSettle();
        expect(store.value.settings.language, code);
        expect(selected(label), isTrue);
        expect(L10n.language, code);
      }
    });

    testWidgets('the Language options are the languages L10n knows', (
      tester,
    ) async {
      await pumpApp(tester, route: AppRoutes.settings);

      expect(L10n.supported, ['en', 'nb', 'fi', 'sv']);
      expect(
        find.descendant(
          of: find.byType(SettingRow<String>),
          matching: find.byType(SettingSegment),
        ),
        findsNWidgets(L10n.supported.length),
      );
    });

    testWidgets('the Language heading shows once', (tester) async {
      await pumpApp(tester, route: AppRoutes.settings);

      expect(find.text(Strings.groupLanguage), findsOneWidget);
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

      await tester.tap(
        find.widgetWithText(SettingSegment, Strings.sceneStyleInk),
      );
      await tester.pumpAndSettle();
      expect(store.value.settings.sceneStyle, SceneStyleSet.ink);
      await tester.tap(
        find.widgetWithText(SettingSegment, Strings.sceneStyleBoth),
      );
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
      for (final (list, unlock) in [(scenes, null), (treatScenes, 'treat')]) {
        final listed = [
          for (final s in json.cast<Map<String, dynamic>>())
            if (s['unlock'] == unlock) (s['id'], s['title'], s['style']),
        ];
        expect([for (final s in list) (s.id, s.title, s.style.name)], listed);
      }
    });
  });
}
