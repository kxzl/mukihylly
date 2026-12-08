// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';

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
    expect(small.length, lessThan(rich.length));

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
  // heart hatch, the cottage hatch and the ink outline.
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
          ..path(color: colors.heart)
          ..path(color: colors.cottage)
          ..path(color: colors.ink),
      );
    });
  }
}
