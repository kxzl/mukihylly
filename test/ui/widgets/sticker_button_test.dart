// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/widgets/sticker_button.dart';

void main() {
  testWidgets('taps through, has a label and a tap-sized disc', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: StickerButton(
              icon: Icons.settings,
              label: 'Open it',
              onPressed: () => taps++,
            ),
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Open it'), findsOneWidget);
    expect(
      tester.getSize(find.byType(StickerButton)).width,
      AppSticker.iconStickerSize + 2 * AppSpacing.xs,
    );
    await tester.tap(find.byIcon(Icons.settings));

    expect(taps, 1);
  });
}
