// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/widgets/sticker_button.dart';

void main() {
  for (final theme in [AppTheme.light, AppTheme.dark]) {
    testWidgets('draws a pencil glyph and keeps its label '
        '(${theme.brightness.name})', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Center(
              child: StickerButton(
                pencil: PencilGlyph.settings,
                label: 'Open it',
                onPressed: () => taps++,
              ),
            ),
          ),
        ),
      );

      expect(find.bySemanticsLabel('Open it'), findsOneWidget);
      expect(find.byType(PencilIcon), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
      expect(
        tester.getSize(find.byType(StickerButton)).width,
        AppSticker.iconStickerSize + 2 * AppSpacing.xs,
      );
      await tester.tap(find.byType(PencilIcon));

      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
