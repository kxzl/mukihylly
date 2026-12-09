// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/overview/overview_stats.dart';
import 'package:mukihylly/ui/screens/overview_screen.dart';

void main() {
  for (final theme in [AppTheme.light, AppTheme.dark]) {
    testWidgets(
      'the fine print sits on one note, at text scale 2 (${theme.brightness.name})',
      (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        const stats = OverviewStats(owned: 5, fromGuide: 2, noValue: 3);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(body: OverviewNotes(stats: stats)),
          ),
        );
        expect(tester.takeException(), isNull);
        final note = find.byType(PencilNote);
        expect(note, findsOneWidget);
        for (final line in [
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
      },
    );
  }
}
