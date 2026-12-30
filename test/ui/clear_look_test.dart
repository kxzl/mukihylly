// The Clear look on the real pages: who gets it, that it takes hold at once,
// and that the signs of a mug can be seen on pure white and pure black.
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/phone_settings.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/series/series_mug.dart';
import 'package:mukihylly/ui/widgets/mug_image.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';
import '../helpers/series_catalog.dart';

final _root = GlobalKey();

Future<CollectionStore> _open(
  WidgetTester tester,
  String route, {
  AppSettings settings = const AppSettings(),
  Size size = const Size(360, 780),
  double text = 1,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(() => L10n.setLanguage('en'));
  final store = fakeCollection(
    settings: settings.copyWith(scenery: 'pencil-harbour-morning'),
    entries: {
      // One mug only: of several on a plank any one casts the plank's shadow.
      'h3': CollectionEntry(
        mark: Mark.owned,
        added: DateTime(2026, 12, 1),
        duplicates: 1,
      ),
      'h4': CollectionEntry(mark: Mark.wishlist, added: DateTime(2026, 12, 1)),
    },
  );
  await tester.pumpWidget(
    RepaintBoundary(
      key: _root,
      child: MukihyllyApp(
        key: UniqueKey(),
        repository: fakeRepository(catalog: seriesCatalog(12)),
        collection: store,
      ),
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(route);
  await tester.pumpAndSettle();
  return store;
}

bool _clear(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).last).pencil.clear;

void _phoneAsks(WidgetTester tester, {bool contrast = true}) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(highContrast: contrast);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// What "High contrast text" of the phone answers; an error for null.
void _phoneText(WidgetTester tester, bool? on) {
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(phoneSettingsChannel, (call) async {
    expect(call.method, 'highContrastText');
    return on ?? (throw PlatformException(code: 'no'));
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(phoneSettingsChannel, null);
    phoneContrastText.value = false;
  });
}

Future<Uint8List> _pixels(WidgetTester tester) async =>
    (await tester.runAsync(() async {
      final boundary =
          _root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    }))!;

void main() {
  setUpAll(loadBundledFonts);

  group('who gets it', () {
    testWidgets('System follows the high contrast of the phone, at once', (
      tester,
    ) async {
      _phoneAsks(tester, contrast: false);
      await _open(tester, AppRoutes.look);
      expect(_clear(tester), isFalse);
      _phoneAsks(tester);
      await tester.pumpAndSettle();
      expect(_clear(tester), isTrue);
      _phoneAsks(tester, contrast: false);
      await tester.pumpAndSettle();
      expect(_clear(tester), isFalse);
    });

    testWidgets('System follows "High contrast text" too', (tester) async {
      _phoneAsks(tester, contrast: false);
      _phoneText(tester, true);
      await _open(tester, AppRoutes.look);
      // Read again when the user is back from the settings of the phone.
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(_clear(tester), isTrue);
    });

    testWidgets('a phone that cannot tell counts as no', (tester) async {
      phoneContrastText.value = true;
      _phoneText(tester, null);
      await tester.runAsync(readPhoneContrastText);
      expect(phoneContrastText.value, isFalse);
      phoneContrastText.value = true;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        phoneSettingsChannel,
        null,
      );
      await tester.runAsync(readPhoneContrastText);
      expect(phoneContrastText.value, isFalse);
    });

    testWidgets('Normal and Clear do not ask the phone', (tester) async {
      _phoneAsks(tester);
      phoneContrastText.value = true;
      addTearDown(() => phoneContrastText.value = false);
      await _open(
        tester,
        AppRoutes.look,
        settings: const AppSettings(clear: ClearSetting.normal),
      );
      expect(_clear(tester), isFalse);
      _phoneAsks(tester, contrast: false);
      phoneContrastText.value = false;
      await _open(
        tester,
        AppRoutes.look,
        settings: const AppSettings(clear: ClearSetting.clear),
      );
      expect(_clear(tester), isTrue);
    });
  });

  // Drawings are kept in caches: none may stay behind in the old look.
  for (final theme in [ThemeSetting.light, ThemeSetting.dark]) {
    for (final (name, route) in [
      ('My mugs', AppRoutes.shelf),
      ('a series', AppRoutes.series(harbour)),
      ('a mug', AppRoutes.mug('h3')),
      ('Overview', AppRoutes.overview),
      ('Look', AppRoutes.look),
    ]) {
      testWidgets('$name changes whole while it is open (${theme.name})', (
        tester,
      ) async {
        AppSettings to(ClearSetting clear) =>
            AppSettings(theme: theme, clear: clear, language: 'en');
        final shots = <ClearSetting, Uint8List>{};
        // Once for the scene, which is read from disk the first time.
        await _open(tester, route, settings: to(ClearSetting.clear));
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 80)),
          );
          await tester.pumpAndSettle();
        }
        for (final look in [ClearSetting.clear, ClearSetting.normal]) {
          await _open(tester, route, settings: to(look));
          shots[look] = await _pixels(tester);
        }
        expect(shots[ClearSetting.clear], isNot(shots[ClearSetting.normal]));
        // Open in Normal now: over to Clear, and back.
        final store = await _open(
          tester,
          route,
          settings: to(ClearSetting.normal),
        );
        for (final look in [ClearSetting.clear, ClearSetting.normal]) {
          store.updateSettings((s) => s.copyWith(clear: look));
          await tester.pumpAndSettle();
          // In Normal the missing mugs of Overview cast such shadows too.
          if (name == 'Overview' && look == ClearSetting.normal) continue;
          final same = listEquals(await _pixels(tester), shots[look]);
          expect(same, isTrue, reason: '$look');
        }
      });
    }
  }

  group('the word on a missing mug', () {
    for (final lang in ['en', 'nb', 'fi', 'sv']) {
      testWidgets('is whole and big enough at 320 wide, Extra large and phone '
          'font 2.0 ($lang)', (tester) async {
        await _open(
          tester,
          AppRoutes.series(harbour),
          settings: AppSettings(
            clear: ClearSetting.clear,
            uiSize: UiSize.extraLarge,
            language: lang,
          ),
          size: const Size(320, 4000),
          text: 2,
        );
        expect(tester.takeException(), isNull);
        final words = find.descendant(
          of: find.byType(SeriesMugPiece),
          matching: find.byType(MissingWord),
        );
        expect(words, findsWidgets);
        for (var i = 0; i < words.evaluate().length; i++) {
          final f = words.at(i);
          final text = find.descendant(
            of: f,
            matching: find.text(Strings.isMissing),
          );
          final box = tester.getRect(f);
          final letters = tester.getRect(text);
          final piece = tester.getRect(
            find.ancestor(of: f, matching: find.byType(SeriesMugPiece)),
          );
          // Whole: the letters in the slip, the slip on the page and in its
          // own place.
          expect(letters.expandToInclude(box), box);
          expect(box.left, greaterThanOrEqualTo(piece.left));
          expect(box.right, lessThanOrEqualTo(piece.right));
          // Scaled down to the mug at most: still 16 dp letters or more.
          expect(letters.height, greaterThanOrEqualTo(20));
          // Most of the mug stays in sight.
          expect(box.height, lessThan(piece.height * .5));
        }
        // The line at the top shows the same sign.
        expect(
          find.descendant(
            of: find.byType(SeriesSigns),
            matching: find.byType(MissingWord),
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('only in the Clear look', (tester) async {
      await _open(
        tester,
        AppRoutes.series(harbour),
        settings: const AppSettings(clear: ClearSetting.normal),
      );
      expect(find.byType(MissingWord), findsNothing);
    });
  });

  // A white mug on white paper and a black one on black paper, as a cut-out
  // with nothing round it (a catalog picture or the user's own photo).
  for (final dark in [false, true]) {
    testWidgets('a nearly ${dark ? 'black' : 'white'} mug has an edge', (
      tester,
    ) async {
      final china = dark ? const Color(0xFF060606) : const Color(0xFFFBFBFB);
      final png = (await tester.runAsync(() async {
        final rec = ui.PictureRecorder();
        Canvas(rec).drawRect(
          const Rect.fromLTWH(40, 40, 120, 120),
          Paint()..color = china,
        );
        final image = await rec.endRecording().toImage(200, 200);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return data!.buffer.asUint8List();
      }))!;
      final theme = dark ? AppTheme.clearDark : AppTheme.clearLight;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Center(
            child: RepaintBoundary(
              key: _root,
              child: MugImage(image: MemoryImage(png), cutout: true, size: 200),
            ),
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        // The edge is read once nothing has been drawn for a moment.
        await tester.pump(const Duration(milliseconds: 100));
      }
      final px = await _pixels(tester);
      final ink = theme.extension<PencilStyle>()!.colors.ink;
      // Along the middle row: ink on the edge of the mug, and only there.
      final marks = [
        for (var x = 0; x < 200; x++)
          if (px[(100 * 200 + x) * 4 + 3] == 255 &&
              (px[(100 * 200 + x) * 4] / 255 - ink.r).abs() < .2)
            x,
      ];
      expect(marks, isNotEmpty);
      for (final x in marks) {
        expect((x - 40).abs() < 3 || (x - 160).abs() < 3, isTrue, reason: '$x');
      }
      expect(marks.any((x) => x < 100) && marks.any((x) => x > 100), isTrue);
    });
  }
}
