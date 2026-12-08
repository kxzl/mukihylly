// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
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
        // The room inside a Settings note on this width: screen padding,
        // card padding and row padding on both sides.
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(AppSpacing.m * 2 + AppSpacing.s),
            child: child,
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('joined segmented control at 360 dp', () {
    for (final scale in [1.0, 1.3]) {
      testWidgets('four segments stay on one line (text scale $scale)', (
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
        final tops = {
          for (final label in _four.map((o) => o.label))
            tester.getTopLeft(find.widgetWithText(SettingSegment, label)).dy,
        };
        expect(tops, hasLength(1), reason: 'every segment on the same line');
        final control = tester.getSize(find.byType(SettingSegments<String>));
        expect(control.height, lessThan(AppSizes.tap * 1.6));
        expect(control.width, lessThanOrEqualTo(360));
        for (final label in _four.map((o) => o.label)) {
          final text = tester.widget<Text>(
            find.descendant(
              of: find.widgetWithText(SettingSegment, label),
              matching: find.text(label),
            ),
          );
          expect(text.maxLines, 1);
          expect(text.softWrap, isFalse);
        }
      });
    }

    testWidgets('every segment is a full-size tap target', (tester) async {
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

    testWidgets('a tap picks the segment, a disabled one does nothing', (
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

    testWidgets('enabled false greys the whole control', (tester) async {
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

      await tester.tap(find.text('Ink'));
      expect(picked, isEmpty);
      for (final segment in tester.widgetList<SettingSegment>(
        find.byType(SettingSegment),
      )) {
        expect(segment.enabled, isFalse);
      }
    });
  });

  group('the selected segment', () {
    for (final (name, theme, colors) in [
      ('light', AppTheme.light, AppColors.light),
      ('dark', AppTheme.dark, AppColors.dark),
    ]) {
      testWidgets('is lavender with fixed dark ink ($name)', (tester) async {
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

        final selected = find.widgetWithText(SettingSegment, 'Full');
        final material = tester.widget<Material>(
          find.descendant(of: selected, matching: find.byType(Material)),
        );
        expect(material.color, colors.lavender);
        final text = tester.widget<Text>(
          find.descendant(of: selected, matching: find.text('Full')),
        );
        expect(text.style?.color, colors.inkFixed);
        // The other segments draw the note ink on the note.
        final other = tester.widget<Text>(find.text('System'));
        expect(other.style?.color, colors.noteInk);
      });
    }
  });
}
