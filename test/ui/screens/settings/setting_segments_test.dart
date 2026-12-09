// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/settings/setting_segments.dart';

final _four = [
  SegmentOption('en', Strings.languageEnglish),
  SegmentOption('nb', Strings.languageNorwegian, enabled: false),
  SegmentOption('fi', Strings.languageFinnish, enabled: false),
  SegmentOption('sv', Strings.languageSwedish, enabled: false),
];

/// Pumps [child] on a phone [width] dp wide, inside a note-like padding (the
/// same horizontal room a Settings row has at that width).
Future<void> pump(
  WidgetTester tester,
  Widget child, {
  double width = 360,
  ThemeData? theme,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 800),
          textScaler: TextScaler.linear(textScale),
        ),
        // The room inside a Settings group on this width: screen padding and
        // card padding on both sides.
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(AppSpacing.m * 2),
            child: child,
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('chip group at 360 dp', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('four chips fit and wrap, never clip (text scale $scale)', (
        tester,
      ) async {
        await pump(
          tester,
          SettingSegments<String>(
            options: _four,
            value: 'en',
            onChanged: (_) {},
          ),
          textScale: scale,
        );

        expect(tester.takeException(), isNull);
        final control = tester.getRect(find.byType(SettingSegments<String>));
        for (final label in _four.map((o) => o.label)) {
          final chip = tester.getRect(
            find.widgetWithText(SettingSegment, label),
          );
          expect(chip.left, greaterThanOrEqualTo(control.left), reason: label);
          expect(chip.right, lessThanOrEqualTo(control.right), reason: label);
          final text = tester.widget<Text>(
            find.descendant(
              of: find.widgetWithText(SettingSegment, label),
              matching: find.text(label),
            ),
          );
          expect(text.maxLines, 1);
        }
      });
    }

    testWidgets('every chip is a full-size tap target', (tester) async {
      await pump(
        tester,
        SettingSegments<String>(options: _four, value: 'en', onChanged: (_) {}),
      );

      for (final option in _four) {
        final size = tester.getSize(
          find.widgetWithText(SettingSegment, option.label),
        );
        expect(size.height, greaterThanOrEqualTo(AppSizes.tap));
      }
    });

    testWidgets('a tap picks the chip, a disabled one does nothing', (
      tester,
    ) async {
      final picked = <String>[];
      await pump(
        tester,
        SettingSegments<String>(
          options: _four,
          value: 'en',
          onChanged: picked.add,
        ),
      );

      await tester.tap(find.text(Strings.languageNorwegian));
      expect(picked, isEmpty);
      await tester.tap(find.text(Strings.languageEnglish));
      expect(picked, ['en']);
    });

    testWidgets('enabled false greys the whole group', (tester) async {
      final picked = <String>[];
      await pump(
        tester,
        SettingSegments<String>(
          options: const [
            SegmentOption('a', 'Pencil'),
            SegmentOption('b', 'Ink'),
          ],
          value: 'a',
          enabled: false,
          onChanged: picked.add,
        ),
      );

      await tester.tap(find.text('Ink'), warnIfMissed: false);
      expect(picked, isEmpty);
      for (final segment in tester.widgetList<SettingSegment>(
        find.byType(SettingSegment),
      )) {
        expect(segment.enabled, isFalse);
      }
      for (final chip in tester.widgetList<PencilChip>(
        find.byType(PencilChip),
      )) {
        expect(chip.onSelected, isNull);
      }
    });
  });

  testWidgets('selectedTint reaches the selected chip only', (tester) async {
    await pump(
      tester,
      SettingSegments<String>(
        options: const [
          SegmentOption('a', 'Pencil'),
          SegmentOption('b', 'Ink'),
        ],
        value: 'a',
        selectedTint: AppColors.light.spruce,
        onChanged: (_) {},
      ),
    );
    final chips = tester.widgetList<PencilChip>(find.byType(PencilChip));
    expect(
      [for (final c in chips) c.selectedTint],
      [AppColors.light.spruce, AppColors.light.spruce],
    );
    expect([for (final c in chips) c.selected], [true, false]);
  });

  group('the selected chip', () {
    for (final (name, theme, colors) in [
      ('light', AppTheme.light, AppColors.light),
      ('dark', AppTheme.dark, AppColors.dark),
    ]) {
      testWidgets('is the only one selected, in ink ($name)', (tester) async {
        await pump(
          tester,
          SettingSegments<String>(
            options: const [
              SegmentOption('a', 'System'),
              SegmentOption('b', 'Full'),
              SegmentOption('c', 'Reduced'),
            ],
            value: 'b',
            onChanged: (_) {},
          ),
          theme: theme,
        );

        expect(
          [
            for (final c in tester.widgetList<PencilChip>(
              find.byType(PencilChip),
            ))
              c.selected,
          ],
          [false, true, false],
        );
        for (final label in ['System', 'Full', 'Reduced']) {
          expect(
            tester.widget<Text>(find.text(label)).style?.color,
            colors.ink,
          );
        }
      });
    }
  });
}
