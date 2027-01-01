// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/release_note_files.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/whats_new_screen.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';

const _files = {
  '0.2.9': '<en-US>\n• Nine.\n</en-US>\n<no-NO>\n• Ni.\n</no-NO>',
  '0.2.10': '<en-US>\n• Ten.\n</en-US>\n<sv-SE>\n• Tio.\n</sv-SE>',
  '0.2.11': 'not a notes file <en-US>',
};

Future<void> _open(
  WidgetTester tester, {
  Future<Map<String, String>> Function()? load,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: WhatsNewScreen(
        load: load ?? () async => _files,
        versionName: '0.2.9',
      ),
    ),
  );
  await tester.pumpAndSettle();
}

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

void main() {
  setUpAll(loadBundledFonts);
  tearDown(() => L10n.setLanguage('en'));

  testWidgets('newest first, and the version on the phone is marked', (
    tester,
  ) async {
    await _open(tester);

    expect(
      _top(tester, Strings.aboutVersion('0.2.10')),
      lessThan(_top(tester, Strings.aboutVersion('0.2.9'))),
    );
    expect(find.text(Strings.aboutVersion('0.2.11')), findsNothing);
    expect(find.text(Strings.whatsNewYours), findsOneWidget);
    expect(
      _top(tester, Strings.whatsNewYours),
      greaterThan(_top(tester, Strings.aboutVersion('0.2.9'))),
    );
  });

  for (final (language, title, ten, nine) in [
    ('en', "What's new", 'Ten.', 'Nine.'),
    ('nb', 'Hva er nytt', 'Ten.', 'Ni.'),
    ('fi', 'Mitä uutta', 'Ten.', 'Nine.'),
    ('sv', 'Vad är nytt', 'Tio.', 'Nine.'),
  ]) {
    testWidgets('in $language, with English where it has no block', (
      tester,
    ) async {
      L10n.setLanguage(language);
      await _open(tester);

      expect(Strings.whatsNewTitle, title);
      expect(find.text(ten), findsOneWidget);
      expect(find.text(nine), findsOneWidget);
    });

    testWidgets('the bundled notes fit 360x640 Extra large in $language', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(360, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: fakeCollection(
            settings: AppSettings(
              language: language,
              uiSize: UiSize.extraLarge,
            ),
          ),
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(AppRoutes.whatsNew);
      await tester.pumpAndSettle();

      expect(find.textContaining('0.2.'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('notes that cannot be read are said, and can be tried again', (
    tester,
  ) async {
    var reads = 0;
    await _open(
      tester,
      load: () async {
        if (reads++ == 0) throw StateError('no assets');
        return _files;
      },
    );
    expect(find.text(Strings.whatsNewFailed), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text(Strings.scanRetry));
    await tester.pumpAndSettle();
    expect(find.text('Ten.'), findsOneWidget);
  });

  testWidgets('About opens it', (tester) async {
    tester.view
      ..physicalSize = const Size(400, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: fakeCollection(),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(AppRoutes.about);
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.whatsNewTitle));
    await tester.pumpAndSettle();

    expect(find.byType(WhatsNewScreen), findsOneWidget);
  });

  testWidgets('the notes are bundled, and name no Moomin', (tester) async {
    final files = await tester.runAsync(loadReleaseNoteFiles);

    expect(files!.keys, containsAll(['0.2.0', '0.2.3']));
    for (final text in files.values) {
      expect(text.toLowerCase(), isNot(contains('moomin')));
      expect(text.toLowerCase(), isNot(contains('mumi')));
    }
  });
}
