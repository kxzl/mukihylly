// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/screens/about_screen.dart';

void main() {
  testWidgets('About shows every paragraph and the disclosure', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const AboutScreen()),
    );

    expect(find.text(Strings.aboutTitle), findsWidgets);
    for (final paragraph in Strings.aboutParagraphs) {
      expect(find.text(paragraph), findsOneWidget);
    }
    expect(Strings.aboutRights, contains('not affiliated with'));
    expect(Strings.aboutRights, contains('Arabia'));
    expect(Strings.aboutRights, contains('Fiskars'));
    expect(Strings.aboutRights, contains('Moomin Characters'));
    expect(Strings.aboutAi, contains('AI coding tools'));
  });

  test('Only the rights line names Moomin; no em-dash', () {
    final others = Strings.aboutParagraphs.where(
      (p) => p != Strings.aboutRights,
    );
    expect(others.join(' ').toLowerCase(), isNot(contains('moomin')));
    final all = Strings.aboutParagraphs.join(' ');
    expect(all, isNot(contains('—')));
  });
}
