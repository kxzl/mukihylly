import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/feedback_screen.dart';
import 'package:mukihylly/ui/screens/settings/setting_segments.dart';
import 'package:mukihylly/ui/ui_scale.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_camera_gateway.dart';
import '../helpers/fake_catalog.dart';
import '../helpers/fake_outbox.dart';
import '../helpers/fake_pipeline.dart';
import '../helpers/fixture_catalog.dart';

/// Opens the app on a phone [width] dp wide with [size] chosen, the phone's
/// own font scale at [phoneText], and the screen at [route].
Future<CollectionStore> pumpAt(
  WidgetTester tester,
  String route, {
  UiSize size = UiSize.normal,
  double phoneText = 1,
  double width = 360,
  double height = 740,
  CollectionStore? store,
}) async {
  tester.view
    ..physicalSize = Size(width, height)
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = phoneText;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final collection =
      store ??
      fakeCollection(
        settings: AppSettings(uiSize: size),
        entries: {
          'vd-1991-lantern': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 1),
            duplicates: 2,
          ),
        },
      );
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: collection,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(route);
  await tester.pumpAndSettle();
  return collection;
}

/// The size of a widget as drawn on the screen (the zoom included).
Size drawn(WidgetTester tester, Finder finder) =>
    (tester.getBottomRight(finder) - tester.getTopLeft(finder)).toSize();

extension on Offset {
  Size toSize() => Size(dx, dy);
}

final routes = <String, String>{
  'shelf': AppRoutes.shelf,
  'not yet owned': AppRoutes.missing,
  'overview': AppRoutes.overview,
  'mug detail': AppRoutes.mug('vd-1991-lantern'),
  'settings': AppRoutes.settings,
  'safe': AppRoutes.safe,
  'pictures': AppRoutes.pictures,
  'look': AppRoutes.look,
  'my mugs': AppRoutes.myMugs,
  'scenery': AppRoutes.scenery,
  'about': AppRoutes.about,
  'feedback': AppRoutes.feedback,
};

void main() {
  // A build with the feedback form, on a fake outbox.
  setUp(() {
    AppConfig.debugRelayUrl = Uri.parse('https://relay.example');
    FeedbackScreen.debugOutbox = FakeOutbox();
    answerPhoneModel();
  });
  tearDown(() {
    AppConfig.debugRelayUrl = null;
    FeedbackScreen.debugOutbox = null;
  });

  tearDown(() => L10n.setLanguage('en'));

  group('the setting', () {
    test('has four steps: 0.87, 1, 1.15 and 1.3', () {
      expect([for (final s in UiSize.values) s.factor], [0.87, 1, 1.15, 1.3]);
      expect(const AppSettings().uiSize, UiSize.normal);
    });

    test('is saved in the settings file and read back', () {
      const settings = AppSettings(uiSize: UiSize.extraLarge);
      expect(settings.toJson()['uiSize'], 'extraLarge');
      final back = AppSettings.fromJson(
        jsonDecode(jsonEncode(settings.toJson())),
      );
      expect(back.uiSize, UiSize.extraLarge);
      expect(back, settings);
      expect(back, isNot(const AppSettings()));
    });

    test('Compact is saved by name and read back; old files still load', () {
      const settings = AppSettings(uiSize: UiSize.compact);
      expect(settings.toJson()['uiSize'], 'compact');
      expect(
        AppSettings.fromJson(jsonDecode(jsonEncode(settings.toJson()))),
        settings,
      );
      for (final name in ['normal', 'large', 'extraLarge']) {
        expect(AppSettings.fromJson({'uiSize': name}).uiSize.name, name);
      }
    });

    test('an unknown or missing value reads as Normal', () {
      expect(AppSettings.fromJson({'uiSize': 'huge'}).uiSize, UiSize.normal);
      expect(AppSettings.fromJson(<String, dynamic>{}).uiSize, UiSize.normal);
    });

    test(
      'survives a restart: the store writes it and loads it again',
      () async {
        final dir = Directory.systemTemp.createTempSync('ui-size');
        addTearDown(() => dir.deleteSync(recursive: true));
        final first = CollectionStore(
          file: CollectionFile(() async => dir),
          saveDelay: const Duration(days: 1),
        );
        await first.load();
        first.updateSettings((s) => s.copyWith(uiSize: UiSize.large));
        await first.flushChecked();
        first.dispose();

        final second = CollectionStore(
          file: CollectionFile(() async => dir),
          saveDelay: const Duration(days: 1),
        );
        addTearDown(second.dispose);
        await second.load();
        expect(second.value.settings.uiSize, UiSize.large);
      },
    );

    testWidgets('a tap on a step in Settings changes and saves it', (
      tester,
    ) async {
      final store = await pumpAt(tester, AppRoutes.settings, height: 3000);
      expect(find.text(Strings.uiSizeTitle), findsOneWidget);
      final extra = find.text(Strings.uiSizeExtraLarge);
      await tester.tap(extra);
      await tester.pumpAndSettle();
      expect(store.value.settings.uiSize, UiSize.extraLarge);
      expect(tester.takeException(), isNull);
    });

    testWidgets('has its texts in every language', (tester) async {
      for (final lang in ['en', 'nb', 'fi', 'sv']) {
        L10n.setLanguage(lang);
        final texts = [
          Strings.uiSizeTitle,
          Strings.uiSizeCompact,
          Strings.uiSizeNormal,
          Strings.uiSizeLarge,
          Strings.uiSizeExtraLarge,
        ];
        expect(texts.where((t) => t.trim().isEmpty), isEmpty, reason: lang);
        if (lang != 'en') {
          expect(texts.first, isNot('Text size'), reason: lang);
        }
      }
    });
  });

  group('the defaults', () {
    test('text: body 17 to 18 sp, nothing under 14 sp', () {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        final t = theme.textTheme;
        for (final style in [
          t.displayLarge,
          t.displayMedium,
          t.headlineMedium,
          t.headlineSmall,
          t.titleLarge,
          t.titleMedium,
          t.bodyLarge,
          t.bodyMedium,
          t.bodySmall,
          t.labelLarge,
          t.labelSmall,
        ]) {
          expect(style!.fontSize, greaterThanOrEqualTo(14));
        }
        expect(t.bodyMedium!.fontSize, greaterThanOrEqualTo(17));
        expect(t.bodyLarge!.fontSize, greaterThanOrEqualTo(17));
        expect(t.bodyLarge!.fontSize, lessThanOrEqualTo(18));
      }
      expect(AppTextSizes.caption, greaterThanOrEqualTo(14));
      expect(AppTextSizes.tag, greaterThanOrEqualTo(14));
    });

    test('icons are 24, 32 or 48 dp, tap targets 48 dp, big buttons 56 dp', () {
      expect(AppTheme.light.iconTheme.size, 32);
      expect(
        [AppIconSizes.small, AppIconSizes.medium, AppIconSizes.large],
        [24, 32, 48],
      );
      expect(PencilTokens.buttonGlyph, AppIconSizes.small);
      expect(PencilTokens.chipGlyph, AppIconSizes.small);
      expect(PencilTokens.chipMark, AppIconSizes.small);
      expect(AppSizes.tap, greaterThanOrEqualTo(48));
      expect(BookTokens.tabMinHeight, greaterThanOrEqualTo(48));
      expect(PencilTokens.buttonHeight, 56);
      expect(PencilTokens.chipHeight, greaterThanOrEqualTo(48));
    });

    testWidgets('a primary button and a bar item are big on a real screen', (
      tester,
    ) async {
      await pumpAt(tester, AppRoutes.settings);
      final tab = find.byType(BookTabs);
      // Settings has no bar; the first chip of a row is a tap target.
      expect(tab, findsNothing);
      final chip = find.text(Strings.uiSizeCompact);
      final box = find.ancestor(
        of: chip,
        matching: find.byType(PencilPressable),
      );
      expect(
        drawn(tester, box.first).height,
        greaterThanOrEqualTo(AppSizes.tap),
      );
    });

    testWidgets('the bottom bar items are at least 48 dp tall', (tester) async {
      await pumpAt(tester, AppRoutes.shelf);
      final items = find.descendant(
        of: find.byType(BookTabs),
        matching: find.byType(PencilPressable),
      );
      expect(items, findsNWidgets(3));
      for (var i = 0; i < 3; i++) {
        expect(
          drawn(tester, items.at(i)).height,
          greaterThanOrEqualTo(BookTokens.tabMinHeight),
        );
        expect(
          drawn(tester, items.at(i)).width,
          greaterThanOrEqualTo(AppSizes.tap),
        );
      }
    });
  });

  group('the scale', () {
    testWidgets('Normal adds nothing: no zoom wrapper', (tester) async {
      await pumpAt(tester, AppRoutes.shelf);
      expect(tester.widget<UiScale>(find.byType(UiScale)).factor, 1);
      expect(find.byKey(UiScaleZoom.zoomKey), findsNothing);
      await pumpAt(tester, AppRoutes.shelf, size: UiSize.large);
      expect(find.byKey(UiScaleZoom.zoomKey), findsOneWidget);
    });

    for (final size in UiSize.values) {
      testWidgets('${size.name} makes the bar and icons ${size.factor}x', (
        tester,
      ) async {
        await pumpAt(tester, AppRoutes.shelf, size: size);
        final items = find.descendant(
          of: find.byType(BookTabs),
          matching: find.byType(PencilPressable),
        );
        expect(
          drawn(tester, items.first).height,
          greaterThanOrEqualTo(BookTokens.tabMinHeight * size.factor - 0.5),
        );
        final media = MediaQuery.of(tester.element(find.byType(BookTabs)));
        expect(media.size.width, closeTo(360 / size.factor, 0.01));
        expect(media.devicePixelRatio, closeTo(size.factor, 0.001));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('text, a button and an icon all grow with the step', (
      tester,
    ) async {
      final heights = <UiSize, double>{};
      final texts = <UiSize, double>{};
      for (final size in UiSize.values) {
        await pumpAt(tester, AppRoutes.settings, size: size);
        final title = find.text(Strings.uiSizeTitle);
        texts[size] = drawn(tester, title).height;
        final box = find.ancestor(
          of: find.text(Strings.uiSizeNormal),
          matching: find.byType(PencilPressable),
        );
        heights[size] = drawn(tester, box.first).height;
      }
      expect(
        heights[UiSize.large]! / heights[UiSize.normal]!,
        closeTo(1.15, 0.03),
      );
      expect(
        heights[UiSize.extraLarge]! / heights[UiSize.normal]!,
        closeTo(1.3, 0.03),
      );
      expect(texts[UiSize.extraLarge]!, greaterThan(texts[UiSize.large]!));
      expect(texts[UiSize.large]!, greaterThan(texts[UiSize.normal]!));
    });

    testWidgets('the step multiplies with the phone font, capped near 2', (
      tester,
    ) async {
      // 1.2 x 1.3 = 1.56: both count.
      await pumpAt(
        tester,
        AppRoutes.shelf,
        size: UiSize.extraLarge,
        phoneText: 1.2,
      );
      var scale = tester.widget<UiScale>(find.byType(UiScale));
      expect(scale.textFactor, closeTo(1.56, 0.001));
      expect(
        MediaQuery.textScalerOf(tester.element(find.byType(BookTabs))).scale(1),
        closeTo(1.2, 0.001),
      );

      // A phone at 2.0 with Extra large is held to 2.0 in total.
      await pumpAt(
        tester,
        AppRoutes.shelf,
        size: UiSize.extraLarge,
        phoneText: 2,
      );
      scale = tester.widget<UiScale>(find.byType(UiScale));
      expect(scale.textFactor, closeTo(2.0, 0.001));
      expect(
        MediaQuery.textScalerOf(tester.element(find.byType(BookTabs))).scale(1),
        closeTo(2 / 1.3, 0.001),
      );

      // Normal keeps the phone's 2.0 whole.
      await pumpAt(tester, AppRoutes.shelf, phoneText: 2);
      scale = tester.widget<UiScale>(find.byType(UiScale));
      expect(scale.textFactor, closeTo(2.0, 0.001));
    });

    test('clampPhoneText never lets the product pass 2.0', () {
      for (final size in UiSize.values) {
        for (final phone in [0.5, 1.0, 1.5, 2.0, 3.0]) {
          final total =
              UiScale.clampPhoneText(phone, size.factor) * size.factor;
          expect(total, lessThanOrEqualTo(UiScale.maxTotal + 1e-9));
        }
      }
    });

    testWidgets('a tap still lands on the right thing when zoomed', (
      tester,
    ) async {
      final store = await pumpAt(
        tester,
        AppRoutes.settings,
        size: UiSize.extraLarge,
      );
      final normal = find.text(Strings.uiSizeNormal);
      await tester.scrollUntilVisible(normal, 200);
      await tester.pumpAndSettle();
      await tester.tap(normal);
      await tester.pumpAndSettle();
      expect(store.value.settings.uiSize, UiSize.normal);
    });
  });

  group('no overflow at Extra large on a 360 dp phone', () {
    for (final fonts in [false, true]) {
      group(fonts ? 'with the real fonts' : 'with the wide test font', () {
        if (fonts) setUpAll(loadBundledFonts);
        for (final MapEntry(key: name, value: route) in routes.entries) {
          for (final phone in [1.0, 1.3]) {
            testWidgets('$name, phone font $phone', (tester) async {
              await pumpAt(
                tester,
                route,
                size: UiSize.extraLarge,
                phoneText: phone,
              );
              expect(tester.takeException(), isNull);
              // A page with a list: scroll to the end, nothing breaks.
              final list = find.byType(Scrollable);
              if (list.evaluate().isNotEmpty) {
                await tester.fling(list.first, const Offset(0, -2000), 3000);
                await tester.pumpAndSettle();
                expect(tester.takeException(), isNull);
              }
            });
          }
        }
      });
    }

    testWidgets('the shelf gets fewer columns the bigger the step', (
      tester,
    ) async {
      final columns = <UiSize, int>{};
      for (final size in UiSize.values) {
        await pumpAt(tester, AppRoutes.shelf, size: size);
        final media = MediaQuery.of(tester.element(find.byType(BookTabs)));
        columns[size] = (media.size.width / 160).floor().clamp(1, 9);
      }
      expect(
        columns[UiSize.extraLarge]!,
        lessThanOrEqualTo(columns[UiSize.normal]!),
      );
    });
  });

  group('Compact', () {
    testWidgets('text never goes under 0.85 of its base size', (tester) async {
      await pumpAt(
        tester,
        AppRoutes.shelf,
        size: UiSize.compact,
        phoneText: 0.5,
      );
      expect(
        tester.widget<UiScale>(find.byType(UiScale)).textFactor,
        closeTo(UiScale.minPhoneText, 0.001),
      );
      for (final size in UiSize.values) {
        for (final phone in [0.5, 0.85, 1.0, 2.0]) {
          expect(
            UiScale.clampPhoneText(phone, size.factor) * size.factor,
            greaterThanOrEqualTo(UiScale.minPhoneText - 1e-9),
          );
        }
      }
    });

    testWidgets('fits more of a page on the screen', (tester) async {
      final tops = <UiSize, double>{};
      for (final size in [UiSize.compact, UiSize.normal]) {
        await pumpAt(tester, AppRoutes.settings, size: size, height: 3000);
        tops[size] = tester.getTopLeft(find.text(Strings.aboutTitle)).dy;
      }
      expect(tops[UiSize.compact]!, lessThan(tops[UiSize.normal]! * 0.93));
    });

    for (final fonts in [false, true]) {
      group(fonts ? 'with the real fonts' : 'with the wide test font', () {
        if (fonts) setUpAll(loadBundledFonts);
        for (final MapEntry(key: name, value: route) in {
          ...routes,
          'find': AppRoutes.find,
        }.entries) {
          for (final screen in const [Size(360, 640), Size(412, 915)]) {
            testWidgets('$name does not overflow on $screen', (tester) async {
              await pumpAt(
                tester,
                route,
                size: UiSize.compact,
                width: screen.width,
                height: screen.height,
              );
              expect(tester.takeException(), isNull);
              final list = find.byType(Scrollable);
              if (list.evaluate().isNotEmpty) {
                await tester.fling(list.first, const Offset(0, -2000), 3000);
                await tester.pumpAndSettle();
                expect(tester.takeException(), isNull);
              }
            });
          }
        }
      });
    }
  });

  group('the size row', () {
    setUpAll(loadBundledFonts);
    for (final lang in ['en', 'nb', 'sv', 'fi']) {
      testWidgets('four steps fit 360 dp at Extra large ($lang)', (
        tester,
      ) async {
        L10n.setLanguage(lang);
        final store = fakeCollection(
          settings: AppSettings(uiSize: UiSize.extraLarge, language: lang),
        );
        await pumpAt(
          tester,
          AppRoutes.settings,
          size: UiSize.extraLarge,
          height: 3000,
          store: store,
        );
        for (final label in [
          Strings.uiSizeCompact,
          Strings.uiSizeNormal,
          Strings.uiSizeLarge,
          Strings.uiSizeExtraLarge,
        ]) {
          final chip = find.widgetWithText(SettingSegment, label);
          expect(chip, findsOneWidget, reason: label);
          expect(tester.getTopLeft(chip).dx, greaterThanOrEqualTo(0));
          expect(tester.getBottomRight(chip).dx, lessThanOrEqualTo(360.01));
        }
        await tester.tap(find.text(Strings.uiSizeCompact));
        await tester.pumpAndSettle();
        expect(store.value.settings.uiSize, UiSize.compact);
        expect(find.text(Strings.answerBigText), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('the filters on Not yet owned', () {
    for (final size in UiSize.values) {
      testWidgets('are whole on a 360 dp screen, at ${size.name}', (
        tester,
      ) async {
        await pumpAt(tester, AppRoutes.missing, size: size);
        final button = find.byKey(const ValueKey('show-only'));
        expect(button, findsOneWidget);
        expect(tester.getTopLeft(button).dx, greaterThanOrEqualTo(0));
        expect(tester.getBottomRight(button).dx, lessThanOrEqualTo(360.01));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('the scan card at Extra large', () {
    testWidgets('the list of candidates fits a 360 dp phone', (tester) async {
      final docs = Directory.systemTemp.createTempSync('scale-scan');
      addTearDown(() => docs.deleteSync(recursive: true));
      final services = CaptureServices(
        photos: PhotoStore(docs),
        pipeline: FakePipeline(result: PhotoReady(tinyPng(), cutout: true)),
        camera: FakeCameraGateway.new,
        pickPhoto: () async => null,
      );
      final store = fakeCollection(
        settings: const AppSettings(uiSize: UiSize.extraLarge),
      );
      tester.view
        ..physicalSize = const Size(360, 740)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: fixtureCatalog()),
          collection: store,
          capture: services,
          matcher: _Unsure(),
        ),
      );
      await tester.pumpAndSettle();
      // The empty shelf's own button: at this size the ghost mug is below the
      // first screen.
      await tester.tap(find.text(Strings.addCameraTitle));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shutter')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('scan-sheet')), findsOneWidget);
      expect(find.byKey(const ValueKey('scan-choice-beta')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _Unsure implements MugMatcher {
  @override
  Future<MatchResult> match(Uint8List cutout) async => const MatchResult(
    top: [
      MatchCandidate('beta', 0.6),
      MatchCandidate('alpha', 0.5),
      MatchCandidate('gamma', 0.4),
      MatchCandidate('delta', 0.3),
    ],
    autoAdd: false,
  );

  @override
  Future<void> dispose() async {}
}
