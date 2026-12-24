// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/widgets/mug_outline.dart';

Widget host(double width, {ThemeData? theme}) => MaterialApp(
  theme: theme ?? AppTheme.light,
  home: Scaffold(
    body: Center(child: MugOutline(width: width)),
  ),
);

RenderBox outlineBox(WidgetTester tester) => tester.renderObject<RenderBox>(
  find.descendant(
    of: find.byType(MugOutline),
    matching: find.byType(CustomPaint),
  ),
);

void main() {
  for (final width in [160.0, 320.0]) {
    testWidgets('paints the body and the handle at width $width', (
      tester,
    ) async {
      await tester.pumpWidget(host(width));

      final box = outlineBox(tester);
      expect(box.size, Size(width, width * MugOutline.aspect));
      expect(
        box,
        paints
          ..path()
          ..path(),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('draws with the theme cream, light and dark', (tester) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(host(200, theme: theme));
      final cream = theme.extension<AppColors>()!.cream;
      expect(outlineBox(tester), paints..path(color: cream));
    }
  });

  testWidgets('has a dark line round it in the Clear look', (tester) async {
    for (final theme in [AppTheme.clearLight, AppTheme.clearDark]) {
      await tester.pumpWidget(host(200, theme: theme));
      final c = theme.extension<AppColors>()!;
      expect(
        outlineBox(tester),
        paints
          ..path(color: c.inkFixed)
          ..path(color: c.inkFixed)
          ..path(color: c.cream),
      );
    }
  });

  test('the handle is on the right of the body', () {
    const size = Size(300, 276);
    final body = MugOutlinePainter.body(size).getBounds();
    final handle = MugOutlinePainter.handle(size).getBounds();

    expect(handle.right, greaterThan(body.right));
    expect(handle.center.dx, greaterThan(body.center.dx));
    expect(handle.right, lessThanOrEqualTo(size.width));
    expect(body.left, greaterThanOrEqualTo(0));
  });

  test('repaints only when the colour or the line width changes', () {
    const a = MugOutlinePainter(color: Color(0xFFFFFFFF), strokeWidth: 4);

    expect(
      a.shouldRepaint(
        const MugOutlinePainter(color: Color(0xFFFFFFFF), strokeWidth: 4),
      ),
      isFalse,
    );
    expect(
      a.shouldRepaint(
        const MugOutlinePainter(color: Color(0xFF000000), strokeWidth: 4),
      ),
      isTrue,
    );
  });
}
