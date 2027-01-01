// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/phone_settings.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/about_screen.dart';
import 'package:mukihylly/ui/ui_scale.dart';
import 'package:mukihylly/ui/widgets/feedback_dialog.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';

void _answerPhone(WidgetTester tester, Map<String, String>? answer) {
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    phoneSettingsChannel,
    (call) async => call.method == 'phoneModel' ? answer : null,
  );
  addTearDown(
    () => messenger.setMockMethodCallHandler(phoneSettingsChannel, null),
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledFonts);
  tearDown(() => L10n.setLanguage('en'));

  testWidgets('About offers both ways and opens them prefilled', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    _answerPhone(tester, {'android': '15', 'maker': 'Acme', 'model': 'One'});
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AboutScreen(
          openUrl: (url) async => opened.add(url),
          versionName: '0.2.1',
          versionNumber: '2026',
        ),
      ),
    );
    await _tap(tester, find.text(Strings.feedbackTitle));

    expect(find.text(Strings.feedbackByMailLine), findsOneWidget);
    expect(find.text(Strings.feedbackOnGitHubLine), findsOneWidget);
    expect(
      find.widgetWithText(SelectableText, AppConfig.contactMail),
      findsWidgets,
    );

    await _tap(tester, find.text(Strings.feedbackByMail));
    await _tap(tester, find.text(Strings.feedbackOnGitHub));
    expect(opened.map((u) => u.scheme), ['mailto', 'https']);
    expect(
      opened.first.queryParameters['body'],
      allOf(contains('Phone: Acme One'), contains('0.2.1 (2026)')),
    );
    expect(opened.last.queryParameters['phone'], 'Acme One, Android 15');

    await _tap(tester, find.text(Strings.captureClose));
    expect(find.text(Strings.feedbackByMail), findsNothing);
  });

  testWidgets('a model that names its maker is not named twice', (
    tester,
  ) async {
    _answerPhone(tester, {'maker': 'Acme', 'model': 'ACME One'});
    expect((await readPhoneModel()).phone, 'ACME One');
  });

  testWidgets('a phone that says nothing gives nothing', (tester) async {
    _answerPhone(tester, null);
    final device = await readPhoneModel();
    expect(device.android, isNull);
    expect(device.phone, isNull);
  });

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('Settings row and choice fit 360x640 at Extra large, '
        '$language', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      _answerPhone(tester, {'android': '15', 'maker': 'Acme', 'model': 'One'});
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
          .pushNamed(AppRoutes.settings);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(Strings.feedbackTitle),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await _tap(tester, find.text(Strings.feedbackTitle));
      expect(find.text(Strings.feedbackByMail), findsOneWidget);
      expect(find.text(Strings.feedbackOnGitHub), findsOneWidget);
      await tester.ensureVisible(find.text(Strings.captureClose));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the text size of the app is filled in', (tester) async {
    _answerPhone(tester, null);
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) =>
            UiScaleZoom(size: UiSize.compact, child: child!),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showFeedbackChoice(
                context,
                openUrl: (url) async => opened.add(url),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, find.text('open'));
    await _tap(tester, find.text(Strings.feedbackByMail));
    expect(
      opened.single.queryParameters['body'],
      contains(Strings.feedbackTextSize((UiSize.compact.factor * 100).round())),
    );
  });
}
