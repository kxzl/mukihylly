// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/about_screen.dart';
import 'package:mukihylly/ui/screens/thanks/wrap_button.dart';

void main() {
  testWidgets('About shows every paragraph and the disclosure', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const AboutScreen()),
    );

    expect(
      find.byWidgetPredicate(
        (w) => w is PencilSignTitle && w.text == Strings.aboutTitle,
      ),
      findsOneWidget,
    );
    for (final paragraph in Strings.aboutParagraphs) {
      expect(find.text(paragraph), findsOneWidget);
    }
    expect(Strings.aboutRights, contains('not affiliated with'));
    expect(Strings.aboutRights, contains('Arabia'));
    expect(Strings.aboutRights, contains('Fiskars'));
    expect(Strings.aboutRights, contains('Moomin Characters'));
    expect(Strings.aboutAi, contains('AI coding tools'));
  });

  testWidgets('About is one taped lavender note with every paragraph in it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const AboutScreen()),
    );

    final note = find.byType(PencilNote);
    expect(note, findsOneWidget);
    expect(tester.widget<PencilNote>(note).tint, PencilTint.lavender);
    expect(tester.widget<PencilNote>(note).tape, isTrue);
    for (final paragraph in Strings.aboutParagraphs) {
      expect(
        find.descendant(of: note, matching: find.text(paragraph)),
        findsOneWidget,
      );
    }
    // The letter doodle sits on the note.
    final doodle = find.descendant(
      of: note,
      matching: find.byType(PencilDoodle),
    );
    expect(doodle, findsOneWidget);
    expect(tester.widget<PencilDoodle>(doodle).kind, PencilDoodleKind.letter);
  });

  testWidgets('About names the fonts and opens the licence page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const AboutScreen()),
    );

    expect(Strings.aboutFonts, contains('Patrick Hand'));
    expect(Strings.aboutFonts, contains('Nunito'));
    expect(Strings.aboutFonts, contains('SIL Open Font License'));
    await tester.tap(find.text(Strings.aboutLicenses));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });

  testWidgets('About sits on a note and holds text scale 2.0', (tester) async {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const AboutScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PencilNote), findsOneWidget);
    // Scroll to the licence button: it is there, and nothing overflowed.
    await tester.scrollUntilVisible(
      find.text(Strings.aboutLicenses),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(Strings.aboutLicenses), findsOneWidget);
    expect(find.byType(WrapButton), findsOneWidget);
    expect(tester.takeException(), isNull);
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
