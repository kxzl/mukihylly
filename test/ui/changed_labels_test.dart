// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil_widgets.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/ui_scale.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';

/// True if [text] is on screen whole: not cut at its line limit.
bool shownWhole(WidgetTester tester, String text) =>
    !tester.renderObject<RenderParagraph>(find.text(text)).didExceedMaxLines;

/// Button and row texts that were reworded, at 360 dp and Extra large.
void main() {
  setUpAll(loadBundledFonts);
  tearDown(() => L10n.setLanguage('en'));

  void smallPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  for (final language in L10n.supported) {
    testWidgets('reworded buttons are whole in $language', (tester) async {
      smallPhone(tester);
      L10n.setLanguage(language);
      final labels = [
        if (language == 'fi') ...[Strings.scanMore, Strings.scanSearch],
        if (language == 'nb') Strings.downloadStop,
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) =>
              UiScaleZoom(size: UiSize.extraLarge, child: child!),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(AppSpacing.l),
              child: Column(
                children: [
                  for (final label in labels)
                    PencilButton(label: label, onPressed: () {}),
                  PencilTextField(hint: Strings.searchHint),
                ],
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      for (final text in [...labels, Strings.searchHint]) {
        expect(shownWhole(tester, text), isTrue, reason: text);
      }
    });

    testWidgets('the bring-a-copy-back row is whole in $language', (
      tester,
    ) async {
      smallPhone(tester);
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
          .pushReplacementNamed(AppRoutes.safe);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(Strings.importTitle),
        100,
        scrollable: find.byType(Scrollable).last,
      );

      expect(tester.takeException(), isNull);
      expect(shownWhole(tester, Strings.importTitle), isTrue);
    });
  }
}
