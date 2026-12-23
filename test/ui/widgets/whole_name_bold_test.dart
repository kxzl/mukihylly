// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/widgets/whole_name.dart';

import '../../helpers/bundled_fonts.dart';

const TextStyle _style = TextStyle(fontSize: 20, fontFamily: AppFonts.body);

double _width(FontWeight weight) {
  final painter = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: 'Satamakalatori',
      style: _style.copyWith(fontWeight: weight),
    ),
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('with bold text on, measures bold, and again when it changes', (
    tester,
  ) async {
    final plain = _width(FontWeight.normal);
    final bold = _width(FontWeight.bold);
    expect(bold, greaterThan(plain + 1));
    Widget at(bool boldText) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(boldText: boldText),
        child: Center(
          child: SizedBox(
            // Holds the plain word, not the bold one.
            width: (plain + bold) / 2,
            child: const WholeName(
              'Satamakalatori',
              joints: ['Satama|kalatori'],
              style: _style,
            ),
          ),
        ),
      ),
    );

    for (final boldText in [false, true, false]) {
      await tester.pumpWidget(at(boldText));
      expect(
        find.text(boldText ? 'Satama-\nkalatori' : 'Satamakalatori'),
        findsOneWidget,
        reason: 'bold text $boldText',
      );
    }
  });
}
