// Seen on an Android emulator: "Legg til et …" on My mugs at the largest
// settings (Extra large, phone font 2.0, largest display size). Its own file:
// it needs the real fonts, which stay loaded for the rest of a file.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../../../helpers/bundled_fonts.dart';
import '../../../helpers/fake_catalog.dart';

void main() {
  setUpAll(loadBundledFonts);
  tearDown(() => L10n.setLanguage('en'));

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('the shelf buttons keep every word in $language', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 1600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: fakeCollection(
            settings: AppSettings(
              uiSize: UiSize.extraLarge,
              language: language,
            ),
            entries: {
              'ng-2021-fireflies': CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026),
              ),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final key in ['shelf-camera', 'shelf-find']) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(RichText),
          ),
        );
        expect(paragraph.didExceedMaxLines, isFalse, reason: key);
      }
    });
  }
}
