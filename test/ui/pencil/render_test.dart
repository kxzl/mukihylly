// Golden-free render of the kit gallery in light and dark: every piece
// paints without an error and draws something. With PENCIL_OUT set it also
// writes the PNGs for a person to look at.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../../helpers/bundled_fonts.dart';
import 'kit_helpers.dart';

const _text = 'A card with text keeps a calm core.';

void main() {
  setUpAll(loadBundledFonts);

  for (final page in [1, 2]) {
    for (final dark in [false, true]) {
      final name = '${page == 2 ? 'kit2' : 'kit'}-${dark ? 'dark' : 'light'}';
      testWidgets('gallery page $page renders, $name', (tester) async {
        await pumpGallery(tester, dark: dark, page: page);
        expect(tester.takeException(), isNull);
        final img = await shoot(tester, 2);
        expect(img.width, kitPage.width * 2);
        await savePng(tester, img, '$name.png');
        final small = await shoot(tester, 1);
        await savePng(tester, small, '$name-1x.png');
      });
    }
  }

  testWidgets('a pressed button renders mid-lift', (tester) async {
    await pumpGallery(tester, dark: false, reduced: false);
    final g = await tester.startGesture(tester.getCenter(find.text('Add')));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.takeException(), isNull);
    final img = await shoot(tester, 4);
    await savePng(tester, img, 'kit-pressed-4x.png');
    await g.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a card at 4x draws its outline and keeps its text', (
    tester,
  ) async {
    const key = ValueKey('card');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: key,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: SizedBox(
                  width: 180,
                  child: PencilCard(index: 4, child: Text(_text)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    final img = (await tester.runAsync(() => ro.toImage(pixelRatio: 4)))!;
    final px = (await tester.runAsync(() => img.toByteData()))!;
    // Count dark pixels: the pencil outline and the text are ink.
    final ink = AppColors.light.ink;
    var dark = 0;
    for (var o = 0; o < px.lengthInBytes; o += 4) {
      final r = px.getUint8(o), g = px.getUint8(o + 1), b = px.getUint8(o + 2);
      if ((r - ink.r * 255).abs() < 60 &&
          (g - ink.g * 255).abs() < 60 &&
          (b - ink.b * 255).abs() < 60) {
        dark++;
      }
    }
    expect(dark, greaterThan(500), reason: 'outline and text drawn');
    expect(find.text(_text), findsOneWidget);
    await savePng(tester, img, 'kit-card-4x.png');
  });
}
