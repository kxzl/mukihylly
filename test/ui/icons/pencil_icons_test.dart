// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/icons/pencil_types.dart';

Widget host(ThemeData theme, Widget child) => MaterialApp(
  theme: theme,
  home: Scaffold(body: Center(child: child)),
);

void main() {
  final themes = {'light': AppTheme.light, 'dark': AppTheme.dark};

  for (final MapEntry(key: themeName, value: theme) in themes.entries) {
    for (final size in [24.0, 48.0]) {
      testWidgets('every glyph paints at ${size.toInt()} px ($themeName)', (
        tester,
      ) async {
        for (final glyph in PencilGlyph.values) {
          await tester.pumpWidget(host(theme, PencilIcon(glyph, size: size)));

          expect(
            tester.getSize(find.byType(PencilIcon)),
            Size.square(size),
            reason: glyph.name,
          );
          expect(find.byType(CustomPaint), findsWidgets);
          expect(tester.takeException(), isNull, reason: glyph.name);
        }
      });
    }
  }

  testWidgets('both drawings of every glyph have strokes inside the grid', (
    tester,
  ) async {
    for (final glyph in PencilGlyph.values) {
      for (final rich in [false, true]) {
        final layers = PencilPaths.layers(glyph, rich: rich);

        expect(layers, isNotEmpty, reason: '${glyph.name} rich=$rich');
        for (final layer in layers) {
          final bounds = layer.path.getBounds();
          expect(layer.width, greaterThan(0));
          expect(layer.alpha, inInclusiveRange(0, 1));
          expect(bounds.longestSide, greaterThan(0), reason: glyph.name);
          expect(bounds.left, greaterThan(-1), reason: glyph.name);
          expect(bounds.top, greaterThan(-1), reason: glyph.name);
          expect(bounds.right, lessThan(25), reason: glyph.name);
          expect(bounds.bottom, lessThan(25), reason: glyph.name);
        }
      }
    }
  });

  Rect inkBounds(PencilGlyph glyph, {required bool rich}) =>
      PencilPaths.layers(glyph, rich: rich)
          .where((l) => l.hue == PencilHue.ink)
          .map((l) => l.path.getBounds())
          .reduce((a, b) => a.expandToInclude(b));

  group('the glyphs added for the screens', () {
    const added = [
      PencilGlyph.lock,
      PencilGlyph.shuffle,
      PencilGlyph.plus,
      PencilGlyph.minus,
      PencilGlyph.close,
      PencilGlyph.missing,
      PencilGlyph.touch,
      PencilGlyph.camera,
    ];

    test('each has an ink outline in both drawings', () {
      for (final glyph in added) {
        for (final rich in [false, true]) {
          expect(
            PencilPaths.layers(
              glyph,
              rich: rich,
            ).any((l) => l.hue == PencilHue.ink),
            isTrue,
            reason: '${glyph.name} rich=$rich',
          );
        }
      }
    });

    test('missing is ink dashes only, owned has a green tint', () {
      for (final rich in [false, true]) {
        final missing = PencilPaths.layers(PencilGlyph.missing, rich: rich);
        expect(missing.single.hue, PencilHue.ink);
        // Dashes: many separate strokes, not one outline.
        expect(
          missing.single.path.computeMetrics().length,
          greaterThanOrEqualTo(8),
        );
        final owned = PencilPaths.layers(PencilGlyph.owned, rich: rich);
        expect(owned.first.hue, PencilHue.spruce);
      }
    });

    test('plus is a cross, minus a flat bar, lock is taller than wide', () {
      final plus = inkBounds(PencilGlyph.plus, rich: false);
      expect((plus.width - plus.height).abs(), lessThan(1));
      final minus = inkBounds(PencilGlyph.minus, rich: false);
      expect(minus.width, greaterThan(10));
      expect(minus.height, lessThan(2));
      final cross = inkBounds(PencilGlyph.close, rich: false);
      expect((cross.width - cross.height).abs(), lessThan(1));
      final lock = inkBounds(PencilGlyph.lock, rich: false);
      expect(lock.height, greaterThan(lock.width));
    });

    test('touch is a fingertip with two ripple arcs under it, centred', () {
      for (final rich in [false, true]) {
        final box = inkBounds(PencilGlyph.touch, rich: rich);
        expect(box.center.dx, closeTo(12, 0.8));
        expect(box.center.dy, closeTo(12, 1.2));
        // About as big as the mug and the lock, and clear of the grid edge.
        expect(box.width, inInclusiveRange(10, 14));
        expect(box.height, inInclusiveRange(16, 20));
        expect(box.top, greaterThan(1.5));
        expect(box.bottom, lessThan(22));

        final ink = PencilPaths.layers(
          PencilGlyph.touch,
          rich: rich,
        ).where((l) => l.hue == PencilHue.ink).map((l) => l.path.getBounds());
        final finger = ink.reduce((a, b) => a.height >= b.height ? a : b);
        final arcs = ink.where((r) => r.top >= finger.bottom).toList();
        expect(arcs, hasLength(2));
        // The outer arc is wider than the inner one, and both are wider
        // than they are tall: ripples, not sparks.
        arcs.sort((a, b) => a.width.compareTo(b.width));
        expect(arcs.last.width, greaterThan(arcs.first.width + 2));
        for (final arc in arcs) {
          expect(arc.width, greaterThan(arc.height * 1.5));
          // They sit under the finger, not off to one side.
          expect(arc.center.dx, inInclusiveRange(finger.left, finger.right));
        }
      }
    });

    test('shuffle has two arrows that cross in the middle', () {
      final box = inkBounds(PencilGlyph.shuffle, rich: false);
      expect(box.width, greaterThan(14));
      expect(box.center.dy, closeTo(12, 1));
    });
  });

  test('the glyphs of the sticker buttons are optically centred', () {
    // The overview used to sit about 1.7 low because of its floor line.
    for (final glyph in [
      PencilGlyph.overview,
      PencilGlyph.settings,
      PencilGlyph.back,
    ]) {
      for (final rich in [false, true]) {
        final c = inkBounds(glyph, rich: rich).center;
        expect(c.dx, closeTo(12, 0.6), reason: '${glyph.name} rich=$rich');
        expect(c.dy, closeTo(12, 0.6), reason: '${glyph.name} rich=$rich');
      }
    }
  });

  testWidgets('the rich drawing is used from 40 px and can be forced', (
    tester,
  ) async {
    CustomPainter painterOf() => tester
        .widget<CustomPaint>(
          find
              .descendant(
                of: find.byType(PencilIcon),
                matching: find.byType(CustomPaint),
              )
              .first,
        )
        .painter!;
    final small = PencilPaths.layers(PencilGlyph.mug, rich: false);
    final rich = PencilPaths.layers(PencilGlyph.mug, rich: true);
    // The small drawing has the bolder line.
    expect(small.last.width, greaterThan(rich.last.width));

    await tester.pumpWidget(
      host(AppTheme.light, const PencilIcon(PencilGlyph.mug, size: 39)),
    );
    final at39 = painterOf();
    await tester.pumpWidget(
      host(AppTheme.light, const PencilIcon(PencilGlyph.mug, size: 40)),
    );
    final at40 = painterOf();

    // The two painters differ in their layers, so one must repaint for the other.
    expect(at40.shouldRepaint(at39), isTrue);
    await tester.pumpWidget(
      host(
        AppTheme.light,
        const PencilIcon(PencilGlyph.mug, size: 24, rich: true),
      ),
    );
    expect(painterOf().shouldRepaint(at40), isFalse);
  });

  group('semantics', () {
    testWidgets('a label makes it an image with that label', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          AppTheme.light,
          const PencilIcon(PencilGlyph.search, semanticLabel: 'Search'),
        ),
      );

      expect(find.bySemanticsLabel('Search'), findsOneWidget);
      final data = tester.getSemantics(find.bySemanticsLabel('Search'));
      expect(data.label, 'Search');
      expect(data.flagsCollection.isImage, isTrue);
      handle.dispose();
    });

    testWidgets('without a label it is left out of the semantics tree', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(AppTheme.light, const PencilIcon(PencilGlyph.search)),
      );

      expect(find.bySemanticsLabel(RegExp('.+')), findsNothing);
      expect(tester.getSemantics(find.byType(PencilIcon)).label, isEmpty);
      handle.dispose();
    });
  });

  group('cached paths', () {
    test('the same Path objects come back on every call', () {
      for (final glyph in PencilGlyph.values) {
        for (final rich in [false, true]) {
          final first = PencilPaths.layers(glyph, rich: rich);
          final second = PencilPaths.layers(glyph, rich: rich);

          expect(identical(first, second), isTrue);
          for (var i = 0; i < first.length; i++) {
            expect(identical(first[i].path, second[i].path), isTrue);
          }
        }
      }
    });

    testWidgets('painting and repainting does not rebuild any path', (
      tester,
    ) async {
      // Warm the cache for what this test draws.
      final warm = PencilPaths.layers(PencilGlyph.mug, rich: false);
      final before = PencilPaths.buildCount;

      for (final theme in [AppTheme.light, AppTheme.dark, AppTheme.light]) {
        await tester.pumpWidget(host(theme, const PencilIcon(PencilGlyph.mug)));
        await tester.pump();
      }
      await tester.pumpWidget(
        host(AppTheme.light, const PencilIcon(PencilGlyph.mug, size: 30)),
      );

      expect(PencilPaths.buildCount, before);
      expect(
        identical(PencilPaths.layers(PencilGlyph.mug, rich: false), warm),
        isTrue,
      );
    });

    testWidgets('shouldRepaint is false for the same size and colours', (
      tester,
    ) async {
      CustomPainter painterOf() => tester
          .widget<CustomPaint>(
            find
                .descendant(
                  of: find.byType(PencilIcon),
                  matching: find.byType(CustomPaint),
                )
                .first,
          )
          .painter!;

      await tester.pumpWidget(
        host(AppTheme.light, const PencilIcon(PencilGlyph.back)),
      );
      final first = painterOf();
      await tester.pumpWidget(
        host(AppTheme.light, const PencilIcon(PencilGlyph.back, size: 30)),
      );
      final sameDetail = painterOf();
      await tester.pumpWidget(
        host(AppTheme.dark, const PencilIcon(PencilGlyph.back)),
      );
      await tester.pumpAndSettle();
      final dark = painterOf();

      expect(sameDetail.shouldRepaint(first), isFalse);
      expect(dark.shouldRepaint(first), isTrue);
    });
  });

  // `paints` walks the drawing calls in order, so these use glyphs whose
  // layers are known: wishlistOutline is one ink path, wishlistFilled is the
  // cottage tint, the cottage hatch and the ink outline.
  RenderBox paintBox(WidgetTester tester) => tester.renderObject<RenderBox>(
    find
        .descendant(
          of: find.byType(PencilIcon),
          matching: find.byType(CustomPaint),
        )
        .first,
  );

  testWidgets('the outline is the theme ink, or the colour passed in', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(AppTheme.dark, const PencilIcon(PencilGlyph.wishlistOutline)),
    );
    expect(paintBox(tester), paints..path(color: AppColors.dark.ink));

    await tester.pumpWidget(
      host(
        AppTheme.light,
        PencilIcon(PencilGlyph.wishlistOutline, ink: AppColors.light.inkFixed),
      ),
    );
    await tester.pumpAndSettle();
    expect(paintBox(tester), paints..path(color: AppColors.light.inkFixed));
  });

  for (final MapEntry(key: themeName, value: theme) in themes.entries) {
    testWidgets('hatch colours come from the theme palette ($themeName)', (
      tester,
    ) async {
      final colors = theme.extension<AppColors>()!;
      await tester.pumpWidget(
        host(theme, const PencilIcon(PencilGlyph.wishlistFilled)),
      );

      expect(
        paintBox(tester),
        paints
          ..path(color: colors.cottage.withValues(alpha: 0.85))
          ..path(color: colors.cottage)
          ..path(color: colors.ink),
      );
    });
  }
}
