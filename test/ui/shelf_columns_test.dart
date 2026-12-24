// How many mugs stand on a shelf, by screen and "Text and button size", and
// that long names still fit in their cells.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_mug.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_view.dart';
import 'package:mukihylly/ui/screens/series/series_mug.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/wide_app.dart';

/// Invented, long, and first in the catalog, so they are on the first steps.
const _long = [
  'Amber Lighthouse', 'Amber Celebration', //
  'Amber Thunderstorm', 'Amber Rowing Boat', //
  'Amber Strawberries', 'Amber Midsummer', //
];

/// Screen, then mugs to a shelf in Normal and in Extra large.
const _cases = [
  (Size(360, 800), 3, 2),
  (Size(412, 915), 3, 2),
  (Size(600, 960), 4, 2),
  (Size(673, 841), 5, 2),
  (Size(768, 884), 5, 2),
  (Size(841, 673), 6, 4),
  (Size(1280, 800), 6, 6),
  // Phones turned sideways are not large screens: as before.
  (Size(800, 360), 5, 3),
  (Size(915, 412), 5, 4),
];

void main() {
  setUpAll(loadBundledFonts);

  Future<void> wait(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  void namesFit(WidgetTester tester, Type piece) {
    final texts = find.descendant(
      of: find.byType(piece),
      matching: find.byType(RichText),
    );
    expect(texts, findsWidgets);
    for (final element in texts.evaluate()) {
      final paragraph = element.renderObject! as RenderParagraph;
      final name = paragraph.text.toPlainText();
      expect(paragraph.didExceedMaxLines, isFalse, reason: name);
      // No word is cut in two: each stands on one line.
      for (final word in RegExp(r'[A-Za-z]+').allMatches(name)) {
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: word.start, extentOffset: word.end),
        );
        expect(
          {for (final box in boxes) box.top.round()}.length,
          1,
          reason: '${word[0]} in "$name"',
        );
      }
    }
  }

  for (final (size, normal, extraLarge) in _cases) {
    for (final (step, columns) in [
      (UiSize.normal, normal),
      (UiSize.values.last, extraLarge),
    ]) {
      testWidgets('$size ${step.name}: $columns mugs to a shelf, names whole', (
        tester,
      ) async {
        tester.view
          ..physicalSize = size * 2
          ..devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          await wideApp(tester, owned: 80, size: step, names: _long),
        );
        await wait(tester);
        expect(
          tester.widget<ShelfRow>(find.byType(ShelfRow).first).columns,
          columns,
        );
        namesFit(tester, ShelfName);
        tester
            .state<NavigatorState>(find.byType(Navigator).first)
            .pushReplacementNamed(AppRoutes.series(wideSeries.first));
        await wait(tester);
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -200),
        );
        await wait(tester);
        expect(
          tester
              .widget<StepRow>(find.byType(StepRow).first)
              .standing
              .length,
          columns,
        );
        namesFit(tester, SeriesMugName);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 20));
      });
    }
  }
}
