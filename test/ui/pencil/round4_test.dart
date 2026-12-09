// The round 4 kit pieces (art pass 2, P1): the wash at 0.45 and its
// contrast floors, the opaque nav strip, the warmer night lamp tint, quiet
// night specks, the section title on a tag, and the one-shot star burst.
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart';

import '../../helpers/bundled_fonts.dart';

double _lin(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _lum(Color c) =>
    0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);

double _ratio(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// [scene] under the paper wash of [paper] at [PencilTokens.sceneWash].
Color _washed(Color scene, Color paper) =>
    Color.alphaBlend(paper.withValues(alpha: PencilTokens.sceneWash), scene);

/// A pencil line of [ink] at [alpha] over [under].
Color _line(Color ink, double alpha, Color under) =>
    Color.alphaBlend(ink.withValues(alpha: alpha), under);

/// Sky pixels of each scene, sampled from `assets/scenes` (the upper 70
/// percent of the sky picture, at a quarter size): the median sky and the
/// brightest pixel (a cloud by day, the moon at night).
const Map<String, (Color, Color)> _daySky = {
  'pencil-snowy-pond': (Color(0xFFDBD7DD), Color(0xFFF6F9E7)),
  'pencil-meadow-day': (Color(0xFFCADADE), Color(0xFFF7F7F0)),
  'pencil-sea-rocks': (Color(0xFFC6D8DA), Color(0xFFF8F8F5)),
  'ink-spruce-wood': (Color(0xFFD3D4EC), Color(0xFFD3D4EC)),
  'ink-sea-rocks': (Color(0xFFD9ECE5), Color(0xFFF2EBDB)),
  'ink-meadow-day': (Color(0xFFC3DFE6), Color(0xFFFCFAF4)),
  'ink-starry-verandah': (Color(0xFFBBDCE3), Color(0xFFF9FBF1)),
};
const Map<String, (Color, Color)> _nightSky = {
  'pencil-snowy-pond': (Color(0xFF30354C), Color(0xFFF6F9E7)),
  'pencil-meadow-day': (Color(0xFF2F3648), Color(0xFFF3F5E1)),
  'pencil-sea-rocks': (Color(0xFF30354E), Color(0xFFF7F8E7)),
  'ink-spruce-wood': (Color(0xFF292F44), Color(0xFFFAF3DF)),
  'ink-sea-rocks': (Color(0xFF292F44), Color(0xFFF6F4DF)),
  'ink-meadow-day': (Color(0xFF2D3144), Color(0xFFF9F4DB)),
  'ink-starry-verandah': (Color(0xFF435787), Color(0xFFDFEEF1)),
};

/// The art pass 2 reference pixel: the Meadow Day sky where the cards sit
/// (washed at 70 percent it was 226,230,227; at 45 percent 210,221,223).
const Color _meadowSky = Color(0xFFB5CDD8);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  bool dark = false,
  bool reduced = false,
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reduced,
        ),
        child: c!,
      ),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  setUpAll(loadBundledFonts);

  group('the scene wash (decision K)', () {
    test('is 0.45 in both themes', () {
      expect(PencilTokens.sceneWash, 0.45);
    });

    test('text on its card keeps 4.5:1 in both themes', () {
      for (final c in [AppColors.light, AppColors.dark]) {
        expect(_ratio(c.ink, c.card), greaterThanOrEqualTo(4.5));
        for (final tint in PencilTint.values) {
          expect(
            _ratio(c.noteInk, c.noteFill(tint)),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
    });

    test('by day a card stands off the washed sky: fill 1.25:1 at the '
        'reference sky, the pencil outline 3:1 everywhere', () {
      const c = AppColors.light;
      final style = PencilStyle.light;
      expect(
        _ratio(c.card, _washed(_meadowSky, c.paper)),
        greaterThanOrEqualTo(1.25),
      );
      for (final MapEntry(key: id, value: (median, brightest))
          in _daySky.entries) {
        for (final sky in [median, brightest]) {
          final under = _washed(sky, c.paper);
          expect(
            _ratio(_line(c.ink, style.lineAlpha, under), under),
            greaterThanOrEqualTo(3),
            reason: id,
          );
        }
      }
    });

    test('at night the moon reads as a moon and the cream outline '
        'separates the card (3:1)', () {
      const c = AppColors.dark;
      final style = PencilStyle.dark;
      for (final MapEntry(key: id, value: (sky, moon)) in _nightSky.entries) {
        final washedSky = _washed(sky, c.paper);
        expect(
          _ratio(_washed(moon, c.paper), washedSky),
          greaterThanOrEqualTo(3),
          reason: '$id moon',
        );
        expect(
          _ratio(_line(c.outline, style.lineAlpha, washedSky), washedSky),
          greaterThanOrEqualTo(3),
          reason: '$id outline',
        );
      }
    });
  });

  group('night colours', () {
    test('the night lamp tint is ochre, not olive, and keeps cream text', () {
      const c = AppColors.dark;
      final hsl = HSLColor.fromColor(c.noteLamp);
      expect(hsl.hue, inInclusiveRange(25, 45), reason: 'ochre, not olive');
      // Art pass 3, finding 6: a warm amber, not the dull brown of round 4
      // (saturation 0.44).
      expect(hsl.saturation, greaterThanOrEqualTo(0.55), reason: 'amber');
      expect(_ratio(c.noteInk, c.noteLamp), greaterThanOrEqualTo(4.5));
      expect(_ratio(c.noteInkSoft, c.noteLamp), greaterThanOrEqualTo(4.5));
    });

    test('night specks on a mug stay within 1.15:1 of the plate (no '
        'pitting), day specks are unchanged', () {
      for (final m in PencilStyle.dark.colors.series) {
        expect(
          _ratio(PencilStyle.dark.toothOn(m), m),
          lessThanOrEqualTo(1.15),
          reason: '$m',
        );
      }
      expect(PencilStyle.light.plateToothMix, 0.35);
    });
  });

  group('nav strip', () {
    for (final dark in [false, true]) {
      testWidgets('is opaque paper: what is under it never shows through, '
          '${dark ? 'dark' : 'light'}', (tester) async {
        const key = ValueKey('strip-test');
        // The strip over [under]: its pixels inside the strip.
        Future<(List<int>, int)> shot(Color under) async {
          await _pump(
            tester,
            RepaintBoundary(
              key: key,
              child: ColoredBox(
                color: under,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: PencilNavStrip(
                    items: const [
                      PencilNavItem(PencilGlyph.mug, 'Shelf'),
                      PencilNavItem(PencilGlyph.overview, 'Overview'),
                    ],
                    selected: 0,
                    onSelected: (_) {},
                  ),
                ),
              ),
            ),
            dark: dark,
          );
          final strip = tester.getRect(find.byType(PencilNavStrip));
          final origin = tester.getTopLeft(find.byKey(key));
          final ro = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(key),
          );
          final img = (await tester.runAsync(() => ro.toImage()))!;
          final px = (await tester.runAsync(() => img.toByteData()))!;
          // The rim and the core: inside the torn top edge (up to about
          // 6 dp deep) and the cut sides and bottom (their edge pixels are
          // anti-aliased).
          final inner = Rect.fromLTRB(
            strip.left + 5,
            strip.top + 11,
            strip.right - 5,
            strip.bottom - 8,
          ).shift(-origin);
          final out = <int>[];
          for (var y = inner.top.ceil(); y < inner.bottom; y++) {
            for (var x = inner.left.ceil(); x < inner.right; x++) {
              out.add(px.getUint32((y * img.width + x) * 4));
            }
          }
          return (out, img.width);
        }

        final (overRed, _) = await shot(const Color(0xFFFF0000));
        final (overBlue, _) = await shot(const Color(0xFF0000FF));
        expect(overRed.length, greaterThan(1000));
        var leaks = 0;
        for (var i = 0; i < overRed.length; i++) {
          if (overRed[i] != overBlue[i]) leaks++;
        }
        expect(leaks, 0, reason: '$leaks of ${overRed.length} pixels leak');
      });
    }
  });

  group('section title on a tag (N2)', () {
    testWidgets('onScene puts the title on a non-hanging tag, still a '
        'header in the hand lettering', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PencilSectionTitle('By series', onScene: true),
            PencilSectionTitle('Plain'),
          ],
        ),
      );
      final tag = find.ancestor(
        of: find.text('By series'),
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is TagPainter,
        ),
      );
      expect(tag, findsOneWidget);
      expect(
        (tester.widget<CustomPaint>(tag).painter! as TagPainter).hanging,
        isFalse,
      );
      // The plain title has no tag.
      expect(
        find.ancestor(
          of: find.text('Plain'),
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is TagPainter,
          ),
        ),
        findsNothing,
      );
      expect(
        tester.getSemantics(find.text('By series')).flagsCollection.isHeader,
        isTrue,
      );
      final style = tester.widget<Text>(find.text('By series')).style!;
      expect(style.fontFamily, AppFonts.hand);
      // The text sits inside the tag paper.
      final paper = tester.getRect(tag);
      final text = tester.getRect(find.text('By series'));
      expect(paper.contains(text.topLeft + const Offset(1, 1)), isTrue);
      expect(paper.contains(text.bottomRight - const Offset(1, 1)), isTrue);
      handle.dispose();
    });

    testWidgets('a long title wraps inside its parent at text scale 2.0', (
      tester,
    ) async {
      await _pump(
        tester,
        const SizedBox(
          width: 220,
          child: PencilSectionTitle(
            'Samlingsoversikten etter serie',
            onScene: true,
          ),
        ),
        scale: 2,
      );
      expect(tester.takeException(), isNull);
      final tag = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is TagPainter,
      );
      expect(tester.getSize(tag).width, lessThanOrEqualTo(220));
      final text = tester.getRect(find.byType(Text));
      expect(tester.getRect(tag).bottom, greaterThan(text.bottom));
    });
  });

  group('star burst (decision N)', () {
    Widget heart(bool on, VoidCallback tap) => PencilStarBurst(
      filled: on,
      child: PencilStickerButton(
        glyph: on ? PencilGlyph.wishlistFilled : PencilGlyph.wishlistOutline,
        label: 'Wishlist',
        onPressed: tap,
      ),
    );

    Future<void Function()> pumpHeart(
      WidgetTester tester, {
      bool reduced = false,
      bool startOn = false,
    }) async {
      var on = startOn;
      late StateSetter set;
      await _pump(
        tester,
        StatefulBuilder(
          builder: (context, s) {
            set = s;
            return heart(on, () => s(() => on = !on));
          },
        ),
        reduced: reduced,
      );
      // Fills the heart without a tap (a menu, an undo).
      return () => set(() => on = !on);
    }

    final stars = find.byKey(const ValueKey('pencil-star-burst'));

    testWidgets('plays once when a tap fills the heart, done under 300 ms, '
        'on transform and opacity only', (tester) async {
      await pumpHeart(tester);
      expect(stars, findsNothing, reason: 'not on the first build');
      await tester.tap(find.byType(PencilStickerButton));
      await tester.pump();
      await tester.pump();
      expect(stars, findsOneWidget);
      expect(
        PencilTokens.starBurst,
        lessThan(const Duration(milliseconds: 300)),
      );
      // Only transform and opacity between the burst and its stars.
      final between = find.ancestor(
        of: stars,
        matching: find.byWidgetPredicate(
          (w) =>
              w is FadeTransition ||
              w is ScaleTransition ||
              w is SlideTransition,
        ),
      );
      expect(between, findsAtLeastNWidgets(3));
      expect(
        find.ancestor(of: stars, matching: find.byType(Opacity)),
        findsNothing,
      );
      expect(
        find.ancestor(of: stars, matching: find.byType(IgnorePointer)),
        findsWidgets,
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(stars, findsOneWidget);
      await tester.pump(PencilTokens.starBurst);
      expect(stars, findsNothing, reason: 'gone at rest');
      expect(tester.hasRunningAnimations, isFalse);

      // Emptying it plays nothing.
      await tester.tap(find.byType(PencilStickerButton));
      await tester.pump();
      await tester.pump();
      expect(stars, findsNothing);
    });

    testWidgets('no burst when the heart fills without a tap', (tester) async {
      final fill = await pumpHeart(tester);
      fill();
      await tester.pump();
      await tester.pump();
      expect(stars, findsNothing);
    });

    testWidgets('no burst on an undo right after a tap that emptied the '
        'heart (review 107, S1)', (tester) async {
      final toggle = await pumpHeart(tester, startOn: true);
      await tester.tap(find.byType(PencilStickerButton));
      await tester.pump();
      await tester.pump();
      expect(stars, findsNothing, reason: 'emptied');
      // The snack bar's Undo, or a sync, fills it again within the window.
      toggle();
      await tester.pump();
      await tester.pump();
      expect(stars, findsNothing);
    });

    testWidgets('a tap elsewhere does not arm the heart', (tester) async {
      final toggle = await pumpHeart(tester);
      await tester.tapAt(const Offset(5, 5));
      toggle();
      await tester.pump();
      await tester.pump();
      expect(stars, findsNothing);
    });

    testWidgets('a rebuild while filled does not play it again', (
      tester,
    ) async {
      await pumpHeart(tester);
      await tester.tap(find.byType(PencilStickerButton));
      await tester.pump();
      await tester.pump();
      expect(stars, findsOneWidget);
      await tester.pump(PencilTokens.starBurst * 2);
      expect(stars, findsNothing);
      tester.element(find.byType(StatefulBuilder)).markNeedsBuild();
      await tester.pump();
      await tester.pump();
      expect(stars, findsNothing);
    });

    testWidgets('the stars are drawn in the overlay: a clipping card or row '
        'does not cut them', (tester) async {
      var on = false;
      await _pump(
        tester,
        StatefulBuilder(
          builder: (context, s) => ClipRect(
            child: SizedBox.square(
              dimension: 48,
              child: heart(on, () => s(() => on = !on)),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(PencilStickerButton));
      await tester.pump();
      await tester.pump();
      expect(stars, findsOneWidget);
      RenderObject? ro = tester.renderObject(stars);
      while (ro != null) {
        expect(ro, isNot(isA<RenderClipRect>()));
        ro = ro.parent;
      }
      // Centred on the heart.
      expect(
        (tester.getCenter(stars) -
                tester.getCenter(find.byType(PencilStickerButton)))
            .distance,
        lessThan(PencilTokens.starsSize.height),
      );
      await tester.pumpAndSettle();
    });

    testWidgets('no burst under reduced motion', (tester) async {
      await pumpHeart(tester, reduced: true);
      await tester.tap(find.byType(PencilStickerButton));
      await tester.pump();
      await tester.pump();
      expect(stars, findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('the stars say nothing and the heart keeps its label', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpHeart(tester);
      await tester.tap(find.byType(PencilStickerButton));
      await tester.pump();
      expect(find.bySemanticsLabel('Wishlist'), findsOneWidget);
      await tester.pumpAndSettle();
      handle.dispose();
    });
  });
}
