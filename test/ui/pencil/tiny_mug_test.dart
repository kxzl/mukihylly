import 'dart:ui';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_line.dart';

void main() {
  test('an empty outline draws nothing', () {
    final recorder = PictureRecorder();
    pencilOutline(
      Canvas(recorder),
      const [],
      const Color(0xFF000000),
      alpha: 1,
      secondAlpha: 0.5,
    );
    recorder.endRecording().dispose();
  });

  // As on a 640 by 340 phone with large text and the keyboard open.
  testWidgets('a mug with next to no room paints without an error', (
    tester,
  ) async {
    for (final dieCut in [false, true]) {
      for (var side = 0.0; side <= 24; side++) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Center(
              child: SizedBox(
                width: side,
                height: side,
                child: PencilMug(color: const Color(0xFF888888), dieCut: dieCut),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull, reason: '$side $dieCut');
      }
    }
  });
}
