// Contrast of the kit's text on its real pixels (the method of experiment
// 06): the gallery is drawn once to find each text box, then again with all
// kit text transparent (`debugPencilHideText`), and every pixel inside the
// box is compared with the text colour. Judged on the worst 2 percent.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';

import '../../helpers/bundled_fonts.dart';
import 'kit_helpers.dart';

double _lin(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _lum(double r, double g, double b) =>
    0.2126 * _lin(r) + 0.7152 * _lin(g) + 0.0722 * _lin(b);

double _ratio(double a, double b) =>
    (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);

/// The text [text] in the gallery: its box on the page and its colour.
(Rect, Color) _textBox(WidgetTester tester, String text) {
  final f = find.byWidgetPredicate(
    (w) => w is RichText && w.text.toPlainText() == text,
  );
  expect(f, findsOneWidget, reason: text);
  final rich = tester.widget<RichText>(f);
  final box = tester.renderObject<RenderBox>(f);
  final tl = box.localToGlobal(Offset.zero);
  return (tl & box.size, rich.text.style!.color!);
}

/// The 2nd percentile of the per-pixel contrast of [color] against the
/// pixels of [img] inside [box] (logical pixels at [ratio]).
double _worst(ByteData px, ui.Image img, Rect box, Color color, double ratio) {
  final t = _lum(color.r, color.g, color.b);
  final rs = <double>[];
  for (
    var y = (box.top * ratio).floor();
    y < (box.bottom * ratio).ceil();
    y++
  ) {
    for (
      var x = (box.left * ratio).floor();
      x < (box.right * ratio).ceil();
      x++
    ) {
      if (x < 0 || y < 0 || x >= img.width || y >= img.height) continue;
      final o = (y * img.width + x) * 4;
      rs.add(
        _ratio(
          t,
          _lum(
            px.getUint8(o) / 255,
            px.getUint8(o + 1) / 255,
            px.getUint8(o + 2) / 255,
          ),
        ),
      );
    }
  }
  rs.sort();
  return rs[(rs.length * 0.02).floor()];
}

void main() {
  setUpAll(loadBundledFonts);

  const texts = {
    'Add': 4.5, // primary button
    'Cancel': 4.5, // secondary button
    'All': 4.5, // selected chip, spruce wash on a lavender note
    'Wishlist': 4.5, // chip on a lavender note
    'Search by name': 4.5, // text field hint
    'Rowanberry': 4.5, // name tag
    'Rosehip': 4.5, // name tag with a lamp accent wash
    'x2': 4.5, // badge
    'A card with text keeps a calm core of solid paper.': 4.5, // card body
    'Mukihylly': 3, // sign title: large hand lettering (WCAG large text)
  };

  const texts2 = {
    'Wish': 4.5, // secondary button with a heart
    'Wishlist': 4.5, // selected chip with a filled heart
    'By series': 4.5, // section title (22 dp is not large text)
    'Owned': 4.5, // lamp card
    'Wanted': 4.5, // lavender card
    'Shops': 4.5, // spruce card
    'Twice': 4.5, // heart card
    '40': 3, // big number on a tinted card (large text)
    '7 mugs': 4.5, // label tag, no string
    'Kettle on the Stove': 4.5, // two-line tag
    'Replace your shelf?': 4.5, // note dialog title
    'This replaces the mugs on this phone.': 4.5, // note dialog body
    'Keep': 4.5, // secondary button on a note
    'Replace': 4.5, // primary button on a note
    'On the shelf!': 4.5, // spruce note (the toast)
    'From the guide': 4.5, // soft note text on the lamp note
  };

  for (final (page, want) in [(1, texts), (2, texts2)]) {
    for (final (dark, clear) in [
      (false, false),
      (true, false),
      // The Clear look: every word 7:1.
      (false, true),
      (true, true),
    ]) {
      final theme = '${dark ? 'dark' : 'light'}${clear ? ', Clear' : ''}';
      testWidgets('kit text reaches its contrast on the real pixels, page '
          '$page, $theme', (tester) async {
        await pumpGallery(tester, dark: dark, page: page, clear: clear);
        final boxes = {for (final t in want.keys) t: _textBox(tester, t)};
        debugPencilHideText = true;
        addTearDown(() => debugPencilHideText = false);
        await tester.pumpWidget(const SizedBox());
        await pumpGallery(tester, dark: dark, page: page, clear: clear);
        final img = await shoot(tester, 2);
        final px = (await tester.runAsync(() => img.toByteData()))!;
        final lines = <String>[];
        for (final MapEntry(key: text, value: (box, color)) in boxes.entries) {
          final worst = _worst(px, img, box, color, 2);
          lines.add('$text ${worst.toStringAsFixed(1)}:1');
          expect(
            worst,
            greaterThanOrEqualTo(clear ? 7 : want[text]!),
            reason: '$text on $theme: ${lines.last}',
          );
        }
        debugPrint('contrast page $page $theme: ${lines.join(', ')}');
      });
    }
  }
}
