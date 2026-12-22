// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';

import '../../helpers/bundled_fonts.dart';
import 'find_screen_test.dart' show pumpFind, smallPhone, type;

void main() {
  // Real widths: a label is cut or not by the bundled font.
  setUpAll(loadBundledFonts);

  for (final lang in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('360 dp, $lang: no button of a row is cut off', (tester) async {
      final store = await pumpFind(tester, language: lang);
      smallPhone(tester, store, 1);
      await tester.pumpAndSettle();
      await type(tester, 'alpha');
      for (final label in [Strings.iHaveIt, Strings.iWantIt]) {
        final words = find.text(label);
        expect(words, findsOneWidget);
        expect(
          tester
              .renderObject<RenderParagraph>(
                find.descendant(of: words, matching: find.byType(RichText)),
              )
              .didExceedMaxLines,
          isFalse,
          reason: label,
        );
      }
    });
  }
}
