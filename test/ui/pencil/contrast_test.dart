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
import 'package:mukihylly/ui/pencil/pencil.dart';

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
    'All': 4.5, // selected chip
    'Wishlist': 4.5, // chip
    'Search mugs': 4.5, // text field hint
    'Rowanberry': 4.5, // name tag
    'x2': 4.5, // badge
    'Shelf': 4.5, // nav label (the sign title is a picture, checked below)
  };

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';
    testWidgets('kit text reaches its contrast on the real pixels, $theme', (
      tester,
    ) async {
      await pumpGallery(tester, dark: dark);
      final boxes = {for (final t in texts.keys) t: _textBox(tester, t)};
      // The sign title is hand lettering in ink, drawn into a picture.
      final sign = tester.getRect(
        find
            .descendant(
              of: find.byType(PencilSignTitle),
              matching: find.byType(CustomPaint),
            )
            .last,
      );
      debugPencilHideText = true;
      addTearDown(() => debugPencilHideText = false);
      await tester.pumpWidget(const SizedBox());
      await pumpGallery(tester, dark: dark);
      final img = await shoot(tester, 2);
      final px = (await tester.runAsync(() => img.toByteData()))!;
      final ink = (dark ? AppColors.dark : AppColors.light).ink;
      final lines = <String>[];
      for (final MapEntry(key: text, value: (box, color)) in boxes.entries) {
        final worst = _worst(px, img, box, color, 2);
        lines.add('$text ${worst.toStringAsFixed(1)}:1');
        expect(
          worst,
          greaterThanOrEqualTo(texts[text]!),
          reason: '$text on $theme: ${lines.last}',
        );
      }
      final title = _worst(px, img, sign, ink, 2);
      expect(title, greaterThanOrEqualTo(3), reason: 'sign title on $theme');
      lines.add('sign title ${title.toStringAsFixed(1)}:1');
      debugPrint('contrast $theme: ${lines.join(', ')}');
    });
  }
}
