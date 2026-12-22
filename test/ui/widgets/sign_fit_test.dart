// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../../helpers/bundled_fonts.dart';

/// The sign of a [SubPage] at [width] dp and [scale], with the real fonts.
/// Returns the font size of each word and its laid-out box.
Future<List<(double, Rect)>> pumpSign(
  WidgetTester tester,
  String title, {
  required double width,
  required double scale,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      // The small sign beside the dog-ear, as a narrow header has it.
      home: Scaffold(
        body: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const DogEarBack(),
                Expanded(
                  child: Center(
                    child: PencilSignTitle(
                      title,
                      size: PencilTokens.handJitterFrom,
                      stringLength: 12,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  expect(tester.takeException(), isNull);
  final sign = find.byType(PencilSignTitle);
  return [
    for (final word in title.split(' '))
      () {
        final f = find.descendant(of: sign, matching: find.text(word)).first;
        final text = tester.widget<Text>(f);
        return (text.style!.fontSize!, tester.getRect(f));
      }(),
  ];
}

void main() {
  setUpAll(loadBundledFonts);

  const titles = [
    'Samlingsoversikten',
    'Tusenfrydkruset fra Bestemorstua',
    'Et veldig langt navn på en kopp fra hytta',
  ];

  for (final width in [320.0, 360.0]) {
    for (final title in titles) {
      testWidgets('sign "$title" at $width dp: whole words, at most two '
          'lines, never smaller with larger text', (tester) async {
        double? atOne;
        for (final scale in [1.0, 1.3, 2.0]) {
          final words = await pumpSign(
            tester,
            title,
            width: width,
            scale: scale,
          );
          final size = words.first.$1;
          for (final (f, rect) in words) {
            // One line per word: no break inside a word.
            expect(rect.height, lessThan(f * 1.6), reason: '$scale');
            expect(rect.right, lessThanOrEqualTo(width), reason: '$scale');
          }
          final rows = <double>[];
          for (final (_, rect) in words) {
            if (!rows.any((top) => (top - rect.top).abs() < size / 2)) {
              rows.add(rect.top);
            }
          }
          expect(rows.length, lessThanOrEqualTo(2), reason: '$scale');
          atOne ??= size;
          expect(size, greaterThanOrEqualTo(atOne - 0.01), reason: '$scale');
          expect(size, lessThanOrEqualTo(AppTextSizes.sign * 1.3 + 0.01));
        }
      });
    }
  }
}
