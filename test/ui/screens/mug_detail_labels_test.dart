// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

/// The mug page's buttons with the real fonts (Ahem is far wider).
void main() {
  setUpAll(loadBundledFonts);

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('at 360 dp and large text no button label is cut ($language)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360 * 2, 640 * 2);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final mark in [null, Mark.wishlist]) {
        final store = fakeCollection(
          entries: {
            if (mark != null)
              'gamma': CollectionEntry(
                mark: mark,
                added: DateTime(2026, 12, 1),
              ),
          },
          settings: AppSettings(language: language),
        );
        addTearDown(store.dispose);
        await tester.pumpWidget(
          MukihyllyApp(
            key: UniqueKey(),
            repository: fakeRepository(catalog: fixtureCatalog()),
            collection: store,
          ),
        );
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pushReplacementNamed(AppRoutes.mug('gamma'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final key in ['mark-owned', 'mark-wishlist']) {
          final button = find.byKey(ValueKey(key));
          await tester.ensureVisible(button);
          final label = tester.renderObject<RenderParagraph>(
            find.descendant(of: button, matching: find.byType(RichText)).last,
          );
          expect(label.didExceedMaxLines, isFalse, reason: key);
        }
      }
    });
  }
}
