import 'dart:io';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

/// Builds a one-widget app and hands back the context under the theme.
Future<BuildContext> contextFor(
  WidgetTester tester, {
  required ThemeData theme,
  bool disableAnimations = false,
}) async {
  late BuildContext captured;
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Builder(
          builder: (context) {
            captured = context;
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  return captured;
}

void main() {
  group('Cottage palette', () {
    test('light values come from the style guide', () {
      const c = AppColors.light;
      expect(c.ink, const Color(0xFF2E2A3A));
      expect(c.paper, const Color(0xFFF6F1E7));
      expect(c.card, const Color(0xFFFBF8F1));
      expect(c.cottage, const Color(0xFFB8473A));
      expect(c.spruce, const Color(0xFF3E6B4F));
      expect(c.lavender, const Color(0xFF8C88B5));
      expect(c.lamp, const Color(0xFFE8B04A));
      expect(c.heart, const Color(0xFFD9707A));
      expect(c.plank, const Color(0xFFA9774E));
      expect(c.tintLamp, const Color(0xFFF7E3A8));
      expect(c.tintLavender, const Color(0xFFDEDCEE));
      expect(c.tintSpruce, const Color(0xFFD5E4D6));
      expect(c.tintHeart, const Color(0xFFF5D4D6));
    });

    test('dark values are night paper, cream text, lifted accents', () {
      const c = AppColors.dark;
      expect(c.paper, const Color(0xFF2A2732));
      expect(c.card, const Color(0xFF3B343B));
      expect(c.ink, const Color(0xFFF3E7CF));
      expect(c.cottage, const Color(0xFFD06556));
      expect(c.lamp, const Color(0xFFE8B45C));
    });

    test('the button fill is cottage red by day, rowan in the evening', () {
      expect(AppColors.dark.primary, const Color(0xFFA64A40));
      expect(AppColors.light.primary, AppColors.light.cottage);
    });

    test('fixed ink on every note tint is at least 4.5:1', () {
      for (final c in [AppColors.light, AppColors.dark]) {
        for (final tint in [
          c.tintLamp,
          c.tintLavender,
          c.tintSpruce,
          c.tintHeart,
        ]) {
          expect(contrast(c.inkFixed, tint), greaterThanOrEqualTo(4.5));
        }
      }
    });

    test('note ink and soft note ink on every settings note are 4.5:1', () {
      for (final c in [AppColors.light, AppColors.dark]) {
        for (final note in [
          c.noteLamp,
          c.noteLavender,
          c.noteSpruce,
          c.noteHeart,
        ]) {
          expect(contrast(c.noteInk, note), greaterThanOrEqualTo(4.5));
          expect(contrast(c.noteInkSoft, note), greaterThanOrEqualTo(4.5));
        }
      }
    });

    test('the lines of a note are at least 3:1 on every note', () {
      for (final c in [AppColors.light, AppColors.dark]) {
        for (final note in [
          c.noteLamp,
          c.noteLavender,
          c.noteSpruce,
          c.noteHeart,
        ]) {
          expect(contrast(c.notePencil, note), greaterThanOrEqualTo(3));
        }
      }
    });

    test('fixed dark ink on lavender is at least 4.5:1 in both themes', () {
      // Light ink is #262234 (4.63:1 on lavender); #2E2A3A was 4.18:1.
      expect(
        contrast(AppColors.light.inkFixed, AppColors.light.lavender),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(AppColors.dark.inkFixed, AppColors.dark.lavender),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('light notes keep the pastels, dark notes are dimmed pastels', () {
      const light = AppColors.light;
      const dark = AppColors.dark;
      expect(light.noteLamp, light.tintLamp);
      expect(light.noteLavender, light.tintLavender);
      expect(light.noteSpruce, light.tintSpruce);
      expect(light.noteHeart, light.tintHeart);
      expect(light.noteInk, light.inkFixed);
      // Dimmed: clearly darker than the pastel, but lighter than the cover so
      // the notes still stand out.
      for (final (note, tint) in [
        (dark.noteLamp, dark.tintLamp),
        (dark.noteLavender, dark.tintLavender),
        (dark.noteSpruce, dark.tintSpruce),
        (dark.noteHeart, dark.tintHeart),
      ]) {
        expect(note.computeLuminance(), lessThan(tint.computeLuminance() / 3));
        expect(
          note.computeLuminance(),
          greaterThan(dark.cover.computeLuminance()),
        );
      }
      // The toast and overview tints keep fixed ink, so they stay as they were.
      expect(dark.tintLamp, light.tintLamp);
    });

    test('the scene dim is clear in light and a dark veil in dark mode', () {
      expect(AppColors.light.sceneDim.a, 0);
      expect(AppColors.dark.sceneDim.a, inExclusiveRange(0.2, 0.7));
      expect(AppColors.dark.sceneDim.computeLuminance(), lessThan(0.02));
    });

    test('every scene has a preview palette', () {
      for (final id in const [
        'pencil-snowy-pond',
        'pencil-meadow-day',
        'pencil-sea-rocks',
        'ink-spruce-wood',
        'ink-sea-rocks',
        'ink-meadow-day',
        'ink-starry-verandah',
        'pencil-midsummer-night',
        'pencil-bonfire-shore',
        'pencil-midsummer-meadow',
        'ink-northern-lights',
        'ink-aurora-curtains',
        'ink-paper-aurora',
      ]) {
        expect(ScenePalettes.byId, contains(id));
      }
      expect(ScenePalettes.of('gone'), ScenePalettes.fallback);
    });

    test('the new scenes have a sky, a ground and an accent that differ', () {
      for (final scene in [...treatScenes, ...scenes.skip(7)]) {
        final p = ScenePalettes.byId[scene.id]!;
        expect(contrast(p.sky, p.ground), greaterThanOrEqualTo(1.2));
        expect(contrast(p.accent, p.sky), greaterThanOrEqualTo(1.2));
      }
    });

    test('text on paper and cards is at least 4.5:1 in both themes', () {
      for (final c in [AppColors.light, AppColors.dark]) {
        for (final text in [c.ink, c.inkSoft]) {
          for (final bg in [c.paper, c.card]) {
            expect(contrast(text, bg), greaterThanOrEqualTo(4.5));
          }
        }
        expect(contrast(c.onPrimary, c.primary), greaterThanOrEqualTo(4.5));
      }
    });

    test('evening text is 4.5:1 and marks 3:1 on every step of the paper', () {
      const c = AppColors.dark;
      for (final bg in [c.paper, ...LampTokens.steps, c.card]) {
        for (final text in [c.ink, c.inkSoft, c.danger]) {
          expect(contrast(text, bg), greaterThanOrEqualTo(4.5), reason: '$bg');
        }
        for (final mark in [
          c.pencil,
          c.cottage,
          c.spruce,
          c.lavender,
          c.lamp,
          c.heart,
        ]) {
          expect(contrast(mark, bg), greaterThanOrEqualTo(3), reason: '$bg');
        }
      }
    });

    test('the lamp pool gets lighter step by step, from the paper up', () {
      final lights = [
        AppColors.dark.paper,
        ...LampTokens.steps,
      ].map((c) => c.computeLuminance()).toList();
      expect(lights, List.of(lights)..sort());
      expect(LampTokens.scales, hasLength(LampTokens.steps.length));
    });

    test('series colours are six distinct colours', () {
      expect(AppColors.light.series.toSet(), hasLength(6));
    });

    test('lerp blends and copyWith replaces', () {
      final mid = AppColors.light.lerp(AppColors.dark, 0.5);
      expect(
        mid.paper,
        Color.lerp(AppColors.light.paper, AppColors.dark.paper, .5),
      );
      expect(AppColors.light.lerp(null, 0.5), AppColors.light);
      final changed = AppColors.light.copyWith(
        cottage: const Color(0xFF000000),
      );
      expect(changed.cottage, const Color(0xFF000000));
      expect(changed.spruce, AppColors.light.spruce);
    });
  });

  group('sticker tokens', () {
    test('outline is 3 dp white on light and 2 dp cream on dark', () {
      expect(AppSticker.light.outline.width, 3);
      expect(AppSticker.light.outline.color, const Color(0xFFFFFFFF));
      expect(AppSticker.dark.outline.width, 2);
      expect(AppSticker.dark.outline.color, const Color(0xFFF3E7CF));
    });

    test('radii follow the guide', () {
      expect(AppRadii.card, inInclusiveRange(16, 22));
      expect(AppRadii.note, 4);
      expect(AppSticker.cardRadius, BorderRadius.circular(AppRadii.card));
      expect(AppSticker.light.noteShape, isA<RoundedRectangleBorder>());
      expect(AppSticker.light.pillShape, isA<StadiumBorder>());
    });

    test('no shadow: elevation is zero and decoration has none', () {
      expect(AppSticker.elevation, 0);
      final box = AppSticker.light.decoration(AppColors.light.lamp);
      expect(box.boxShadow, isNull);
      expect(box.gradient, isNull);
      expect(box.border, isNotNull);
    });

    test('note tilt stays within 2 degrees', () {
      expect(AppSticker.tilt(1.5), closeTo(1.5 * pi / 180, 1e-9));
      expect(AppSticker.tilt(10), closeTo(2 * pi / 180, 1e-9));
      expect(AppSticker.tilt(-10), closeTo(-2 * pi / 180, 1e-9));
    });

    test('lerp mixes width and colour', () {
      final mid = AppSticker.light.lerp(AppSticker.dark, 0.5);
      expect(mid.outlineWidth, 2.5);
    });
  });

  group('type scale', () {
    test('sizes and weights', () {
      final text = AppTheme.light.textTheme;
      expect(text.displayLarge!.fontSize, 52);
      expect(text.displayMedium!.fontSize, greaterThanOrEqualTo(40));
      expect(text.headlineSmall!.fontSize, AppTextSizes.headline);
      expect(text.headlineMedium!.fontSize, AppTextSizes.headline);
      expect(text.headlineMedium!.fontWeight, FontWeight.w800);
      expect(text.titleLarge!.fontSize, AppTextSizes.title);
      expect(text.titleMedium!.fontWeight, FontWeight.w800);
      expect(text.labelLarge!.fontWeight, FontWeight.w700);
      expect(text.bodyLarge!.fontWeight, FontWeight.w600);
    });

    test('titles and big numbers are Patrick Hand, one weight, 20 dp up', () {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        final text = theme.textTheme;
        for (final style in [
          text.displayLarge!,
          text.displayMedium!,
          text.headlineSmall!,
          text.titleLarge!,
        ]) {
          expect(style.fontFamily, AppFonts.hand);
          expect(style.fontWeight, AppFontWeights.hand);
          // Style guide section 6: hand-lettered text at 20 dp and up only.
          expect(style.fontSize, greaterThanOrEqualTo(20));
        }
      }
    });

    test('body, labels and small titles are Nunito, in the theme weights', () {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        final text = theme.textTheme;
        for (final style in [
          text.headlineMedium!,
          text.titleMedium!,
          text.bodyLarge!,
          text.bodyMedium!,
          text.bodySmall!,
          text.labelLarge!,
          text.labelSmall!,
          // Not set by the app theme: they come from Material's defaults.
          text.titleSmall!,
          text.labelMedium!,
        ]) {
          expect(style.fontFamily, AppFonts.body);
        }
        expect(theme.primaryTextTheme.bodyMedium!.fontFamily, AppFonts.body);
      }
    });

    test('the family names match pubspec.yaml and the files exist', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('family: ${AppFonts.hand}'));
      expect(pubspec, contains('family: ${AppFonts.body}'));
      for (final path in [
        'assets/fonts/PatrickHand-Regular.ttf',
        'assets/fonts/Nunito-Variable.ttf',
        'assets/fonts/OFL-PatrickHand.txt',
        'assets/fonts/OFL-Nunito.txt',
      ]) {
        expect(pubspec, contains(path));
        expect(File(path).existsSync(), isTrue, reason: path);
      }
    });
  });

  group('motion tokens', () {
    const m = AppMotion.standard;

    test('values from style guide section 9', () {
      expect(m.pageTurn, const Duration(milliseconds: 280));
      expect(m.pageTurn, lessThan(const Duration(milliseconds: 300)));
      expect(m.pageTurnCurve, Curves.easeInOut);
      expect(m.popUp, const Duration(milliseconds: 220));
      expect(m.popStagger, const Duration(milliseconds: 40));
      expect(m.popSettle, const Duration(milliseconds: 300));
      expect(m.popCurve, const Cubic(0.22, 1.2, 0.36, 1));
      expect(m.noteIn, const Duration(milliseconds: 220));
      expect(m.noteOut, const Duration(milliseconds: 180));
      expect(m.hop, const Duration(milliseconds: 200));
      expect(m.fade, const Duration(milliseconds: 150));
    });

    test('pop-up items are all done within 300 ms after the turn', () {
      for (var count = 1; count <= 60; count++) {
        expect(
          m.popUpTotal(count),
          lessThanOrEqualTo(m.popSettle),
          reason: '$count items',
        );
      }
      expect(m.popUpDelay(2, 3), const Duration(milliseconds: 80));
      expect(m.popUpDelay(0, 40), Duration.zero);
    });

    test('reduced motion is a 150 ms fade, with no stagger', () {
      const r = AppMotion.reducedMotion;
      const fade = Duration(milliseconds: 150);
      expect(r.reduced, isTrue);
      expect([
        r.pageTurn,
        r.popUp,
        r.noteIn,
        r.noteOut,
        r.hop,
        r.stars,
      ], everyElement(fade));
      expect(r.popUpDelay(5, 6), Duration.zero);
      expect(r.popUpTotal(6), fade);
      expect(r.pageTurnCurve, Curves.linear);
    });

    test('lerp snaps to the nearer set', () {
      expect(m.lerp(AppMotion.reducedMotion, 0.2), m);
      expect(m.lerp(AppMotion.reducedMotion, 0.8), AppMotion.reducedMotion);
    });
  });

  group('read through the theme', () {
    testWidgets('light theme gives light tokens', (tester) async {
      final context = await contextFor(tester, theme: AppTheme.light);
      expect(context.appColors, AppColors.light);
      expect(context.appSticker, AppSticker.light);
      expect(context.appMotion, AppMotion.standard);
    });

    testWidgets('dark theme gives dark tokens', (tester) async {
      final context = await contextFor(tester, theme: AppTheme.dark);
      expect(context.appColors, AppColors.dark);
      expect(context.appSticker, AppSticker.dark);
      expect(Theme.of(context).colorScheme.surface, AppColors.dark.paper);
    });

    testWidgets('disableAnimations returns the reduced motion values', (
      tester,
    ) async {
      final context = await contextFor(
        tester,
        theme: AppTheme.light,
        disableAnimations: true,
      );
      expect(context.appMotion, AppMotion.reducedMotion);
      expect(AppMotion.of(context).pageTurn, AppMotion.reducedMotion.fade);
    });

    testWidgets('the theme dark mode follows the system', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          home: const Scaffold(),
        ),
      );
      final context = tester.element(find.byType(Scaffold));
      expect(context.appColors, AppColors.dark);
    });
  });
}
