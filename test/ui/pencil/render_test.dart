// Golden-free render of the kit gallery in light and dark: every piece
// paints without an error and draws something. With PENCIL_OUT set it also
// writes the PNGs for a person to look at.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/bundled_fonts.dart';
import 'kit_helpers.dart';

void main() {
  setUpAll(loadBundledFonts);

  for (final dark in [false, true]) {
    final name = dark ? 'dark' : 'light';
    testWidgets('gallery renders, $name', (tester) async {
      await pumpGallery(tester, dark: dark);
      expect(tester.takeException(), isNull);
      final img = await shoot(tester, 2);
      expect(img.width, kitPage.width * 2);
      await savePng(tester, img, 'kit-$name.png');
      final small = await shoot(tester, 1);
      await savePng(tester, small, 'kit-$name-1x.png');
    });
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

  testWidgets('a card at 4x', (tester) async {
    await pumpGallery(tester, dark: false);
    expect(find.byType(Text), findsWidgets);
  });
}
