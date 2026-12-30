import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/about_screen.dart';
import 'package:mukihylly/ui/screens/thanks/text_card.dart';

String _text(String key) => switch (key) {
  'aboutTitle' => Strings.aboutTitle,
  'aboutWhat' => Strings.aboutWhat,
  'aboutRights' => Strings.aboutRights,
  'aboutPictures' => Strings.aboutPictures,
  'aboutAi' => Strings.aboutAi,
  'aboutPrivacy' => Strings.aboutPrivacy,
  'aboutFree' => Strings.aboutFree,
  'aboutFonts' => Strings.aboutFonts,
  'aboutSource' => Strings.aboutSource,
  'aboutReport' => Strings.aboutReport,
  _ => throw ArgumentError(key),
};

void main() {
  // The build with sponsoring, whatever the define says.
  setUp(() => AppConfig.debugSponsors = true);
  tearDown(() => AppConfig.debugSponsors = null);

  // About the pictures: the build that has them, whatever the define says.
  setUp(() => AppConfig.debugCatalogPictures = true);
  tearDown(() => AppConfig.debugCatalogPictures = null);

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
    expect(Strings.aboutRights, contains('unofficial fan app'));
    expect(Strings.aboutRights, contains('not affiliated with or endorsed by'));
    expect(Strings.aboutRights, contains('Arabia/Fiskars'));
    expect(
      Strings.aboutRights,
      contains('Moomin is a trademark of Moomin Characters Oy'),
    );
    expect(Strings.aboutPictures, contains('Mug pictures belong'));
    expect(Strings.aboutPictures, contains('want it removed, contact us'));
    expect(Strings.aboutAi, contains('AI coding tools'));
  });

  testWidgets('About is printed flat on the page, one doodle standing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const AboutScreen()),
    );

    // No taped note, no card (owner decision D6).
    expect(find.byType(PencilNote), findsNothing);
    expect(find.byType(PencilCard), findsNothing);
    final sections = find.byType(TextSections);
    expect(sections, findsOneWidget);
    for (final paragraph in Strings.aboutParagraphs) {
      expect(
        find.descendant(of: sections, matching: find.text(paragraph)),
        findsOneWidget,
      );
    }
    // The letter doodle is the one piece that stands up: 72 dp, die-cut.
    final doodle = find.descendant(
      of: sections,
      matching: find.byType(PencilDoodleSticker),
    );
    expect(doodle, findsOneWidget);
    expect(
      tester.widget<PencilDoodleSticker>(doodle).kind,
      PencilDoodleKind.letter,
    );
    expect(tester.getSize(doodle), const Size.square(TextSections.doodleSize));
    // The doodle stands beside the lead paragraph, not under it.
    expect(
      tester.getTopLeft(doodle).dx,
      greaterThan(
        tester.getTopRight(find.text(Strings.aboutParagraphs.first)).dx - 1,
      ),
    );
    expect(
      tester.getTopLeft(doodle).dy,
      lessThan(
        tester.getBottomLeft(find.text(Strings.aboutParagraphs.first)).dy,
      ),
    );
    expect(
      find.descendant(of: sections, matching: find.byType(StandUp)),
      findsOneWidget,
    );
    // A dog-ear goes back; the page is a book page with the endpaper print.
    expect(find.byType(DogEarBack), findsOneWidget);
    expect(
      tester.widget<BookPage>(find.byType(BookPage)).print,
      BookPrint.endpaper,
    );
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

  testWidgets('About holds text scale 2.0', (tester) async {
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

    // Scroll to the licence button: it is there, and nothing overflowed.
    await tester.scrollUntilVisible(
      find.text(Strings.aboutLicenses),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(Strings.aboutLicenses), findsOneWidget);
    expect(find.byType(PencilButton), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('About has the two links, with the address as selectable text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AboutScreen(openUrl: (url) async => opened.add(url)),
      ),
    );

    expect(AppConfig.sourceUrl, 'https://github.com/kxzl/mukihylly');
    expect(AppConfig.reportUrl, 'https://github.com/kxzl/mukihylly/issues');
    expect(find.widgetWithText(SelectableText, AppConfig.sourceUrl), findsOne);
    expect(find.widgetWithText(SelectableText, AppConfig.reportUrl), findsOne);

    await tester.tap(find.text(Strings.aboutSource));
    await tester.tap(find.text(Strings.aboutReport));
    expect(opened, [
      Uri.parse(AppConfig.sourceUrl),
      Uri.parse(AppConfig.reportUrl),
    ]);
  });

  testWidgets('About says there is no money', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const AboutScreen()),
    );

    expect(find.text(Strings.aboutFree), findsOneWidget);
    expect(Strings.aboutFree, contains('no ads'));
    expect(Strings.aboutFree, contains('no purchases'));
  });

  group('in every app language', () {
    tearDown(() => L10n.setLanguage('en'));

    test('the fan notice, picture line and links are translated', () {
      const keys = [
        'aboutTitle',
        'aboutWhat',
        'aboutRights',
        'aboutPictures',
        'aboutAi',
        'aboutPrivacy',
        'aboutFree',
        'aboutFonts',
        'aboutSource',
        'aboutReport',
      ];
      final english = {for (final key in keys) key: _text(key)};
      for (final code in L10n.supported.where((c) => c != 'en')) {
        L10n.setLanguage(code);
        for (final key in keys) {
          final text = _text(key);
          expect(text, isNot(english[key]), reason: '$code $key');
          expect(text, isNotEmpty, reason: '$code $key');
        }
        // The rights line keeps the names and the trademark line.
        expect(Strings.aboutRights, contains('Moomin Characters Oy'));
        expect(Strings.aboutRights, contains('Arabia/Fiskars'));
        expect(Strings.aboutParagraphs.join(' '), isNot(contains('—')));
      }
    });

    testWidgets('the About page shows the translated notice', (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final code in ['nb', 'fi', 'sv']) {
        L10n.setLanguage(code);
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(code),
            theme: AppTheme.light,
            home: const AboutScreen(),
          ),
        );
        expect(find.text(Strings.aboutRights), findsOneWidget, reason: code);
        expect(find.text(Strings.aboutPictures), findsOneWidget, reason: code);
        expect(find.text(Strings.aboutSource), findsOneWidget, reason: code);
        expect(find.text(Strings.aboutReport), findsOneWidget, reason: code);
      }
    });
  });

  group('the version', () {
    tearDown(() => L10n.setLanguage('en'));

    Future<void> pumpAbout(
      WidgetTester tester, {
      String? name,
      String? number,
    }) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light,
          home: AboutScreen(versionName: name, versionNumber: number),
        ),
      );
    }

    Future<String?> licencePageVersion(WidgetTester tester) async {
      await tester.tap(find.text(Strings.aboutLicenses));
      await tester.pumpAndSettle();
      return tester
          .widget<LicensePage>(find.byType(LicensePage))
          .applicationVersion;
    }

    testWidgets('is one selectable line in every language', (tester) async {
      const lines = {
        'en': 'Version 0.2.1 (2026)',
        'nb': 'Versjon 0.2.1 (2026)',
        'fi': 'Versio 0.2.1 (2026)',
        'sv': 'Version 0.2.1 (2026)',
      };
      for (final MapEntry(key: code, value: line) in lines.entries) {
        L10n.setLanguage(code);
        await pumpAbout(tester, name: '0.2.1', number: '2026');
        expect(
          find.widgetWithText(SelectableText, line),
          findsOneWidget,
          reason: code,
        );
      }
    });

    testWidgets('goes to the licence page', (tester) async {
      await pumpAbout(tester, name: '0.2.1', number: '2026');
      expect(await licencePageVersion(tester), '0.2.1 (2026)');
    });

    testWidgets('is the name alone without a number', (tester) async {
      await pumpAbout(tester, name: '0.2.1');
      expect(find.text(Strings.aboutVersion('0.2.1')), findsOneWidget);
      expect(await licencePageVersion(tester), '0.2.1');
    });

    testWidgets('is left out when the build has none', (tester) async {
      await pumpAbout(tester);
      expect(find.textContaining('Version'), findsNothing);
      expect(await licencePageVersion(tester), isNull);
    });
  });

  test('Only the rights line names Moomin; no em-dash', () {
    final others = Strings.aboutParagraphs.where(
      (p) => p != Strings.aboutRights,
    );
    expect(others.join(' ').toLowerCase(), isNot(contains('moomin')));
    final all = Strings.aboutParagraphs.join(' ');
    expect(all, isNot(contains('—')));
  });

  test('the e-mail subject holds the app and its version, nothing else', () {
    final uri = AppConfig.contactMailUri(name: '0.2.0', number: '2025');
    expect(uri.scheme, 'mailto');
    expect(uri.path, AppConfig.contactMail);
    expect(uri.queryParameters, {'subject': 'Mukihylly 0.2.0 (2025)'});
    expect('$uri', isNot(contains('+')));
    expect(
      File('docs/privacy.md').readAsStringSync(),
      contains(AppConfig.contactMail),
    );
  });
}
