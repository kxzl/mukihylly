// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/overview/overview_stats.dart';
import 'package:mukihylly/ui/screens/overview/overview_worth.dart';

Future<void> pumpWorth(
  WidgetTester tester,
  ThemeData theme,
  OverviewStats stats,
) async {
  tester.view.physicalSize = const Size(360, 740);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Scaffold(
        body: OverviewWorth(stats: stats, currency: DisplayCurrency.eur),
      ),
    ),
  );
}

void main() {
  for (final theme in [AppTheme.light, AppTheme.dark]) {
    testWidgets('the fine print sits on the worth note, at text scale 2 '
        '(${theme.brightness.name})', (tester) async {
      const stats = OverviewStats(
        owned: 5,
        fromGuide: 2,
        noValue: 3,
        total: 1234,
      );
      await pumpWorth(tester, theme, stats);
      expect(tester.takeException(), isNull);
      final note = find.byType(PencilNote);
      expect(note, findsOneWidget);
      for (final line in [
        Strings.overviewWorth,
        Strings.overviewFromGuide(2, 5),
        Strings.overviewNoValue(3),
        Strings.overviewNote,
      ]) {
        final text = find.text(line);
        expect(
          find.descendant(of: note, matching: text),
          findsOneWidget,
          reason: line,
        );
        expect(
          tester.getRect(text).right,
          lessThanOrEqualTo(tester.getRect(note).right),
        );
      }
    });

    testWidgets('no owned value: the note keeps the worth line only '
        '(${theme.brightness.name})', (tester) async {
      await pumpWorth(tester, theme, const OverviewStats(owned: 2, noValue: 2));
      expect(tester.takeException(), isNull);
      expect(find.text(Strings.overviewNoWorth), findsOneWidget);
      expect(find.text(Strings.overviewNote), findsNothing);
      expect(find.text(Strings.overviewNoValue(2)), findsNothing);
    });
  }

  test('hasAnyValue is false for no owned mug and for mugs with no value', () {
    expect(hasAnyValue(const OverviewStats()), isFalse);
    expect(hasAnyValue(const OverviewStats(owned: 2, noValue: 2)), isFalse);
    expect(hasAnyValue(const OverviewStats(owned: 2, noValue: 1)), isTrue);
  });
}
