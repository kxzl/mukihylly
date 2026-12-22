// The round 4 kit pieces (art pass 2, P1): card contrast, the opaque nav strip, the warmer night lamp tint, quiet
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

  group('cards over the scene', () {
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
