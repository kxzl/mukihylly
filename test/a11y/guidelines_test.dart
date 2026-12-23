// Flutter's accessibility guidelines on every main screen, in both themes at
// the Normal and the Extra large size step.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/a11y.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';
import '../helpers/fake_pack.dart';

void main() {
  // The build with sponsoring, whatever the define says.
  setUp(() => AppConfig.debugSponsors = true);
  tearDown(() => AppConfig.debugSponsors = null);

  setUpAll(loadBundledFonts);

  final screens = {
    'shelf': AppRoutes.shelf,
    'catalog': AppRoutes.missing,
    'overview': AppRoutes.overview,
    'mug': AppRoutes.mug('vd-1991-lantern'),
    'series': AppRoutes.series('Valley Days'),
    'settings': AppRoutes.settings,
    'safe': AppRoutes.safe,
    'pictures': AppRoutes.pictures,
    'look': AppRoutes.look,
    'my mugs': AppRoutes.myMugs,
    'scenery': AppRoutes.scenery,
    'about': AppRoutes.about,
    'sponsors': AppRoutes.sponsors,
    'new phone': AppRoutes.newPhone,
  };

  for (final size in [UiSize.normal, UiSize.extraLarge]) {
    for (final theme in [ThemeSetting.light, ThemeSetting.dark]) {
      for (final MapEntry(key: name, value: route) in screens.entries) {
        testWidgets('$name, ${size.name}, ${theme.name}', (tester) async {
          final handle = tester.ensureSemantics();
          tester.view
            // The mug page is taller by a little: at 740 a row is half
            // behind the screen edge (at 900 the Series row, since the
            // "Saved" lines keep their room), where the contrast guideline still
            // reads it and gets pixels of what lies there instead.
            ..physicalSize = Size(360, name == 'mug' ? 960 : 740)
            ..devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final store = fakeCollection(
            settings: AppSettings(uiSize: size, theme: theme),
            entries: {
              for (final id in [
                'vd-1991-lantern',
                'vd-1998-kettle',
                'sb-2005-lighthouse',
              ])
                id: CollectionEntry(
                  mark: Mark.owned,
                  added: DateTime(2026, 12, 1),
                ),
              'sb-2009-sailboat': CollectionEntry(
                mark: Mark.wishlist,
                added: DateTime(2026, 12, 1),
              ),
            },
          );
          await tester.pumpWidget(
            MukihyllyApp(
              repository: fakeRepository(catalog: sampleCatalog()),
              collection: store,
            ),
          );
          tester
              .state<NavigatorState>(find.byType(Navigator))
              .pushReplacementNamed(route);
          await tester.pumpAndSettle();
          // The scene and mug pictures, so that contrast reads the finished page.
          await settleImages(tester);
          await tester.pumpAndSettle();
          await expectAccessible(
            tester,
            pages: 3,
            contrast: size == UiSize.normal,
          );
          handle.dispose();
        });
      }
    }
  }

  // Screens in a state of their own: empty, failed, nothing found.
  for (final theme in [ThemeSetting.light, ThemeSetting.dark]) {
    for (final (name, route, error, search) in [
      ('empty shelf', AppRoutes.shelf, null, null),
      ('empty overview', AppRoutes.overview, null, null),
      ('catalog that failed to load', AppRoutes.missing, 'no network', null),
      ('catalog search with no match', AppRoutes.find, null, 'zzzz'),
    ]) {
      testWidgets('$name, ${theme.name}', (tester) async {
        final handle = tester.ensureSemantics();
        tester.view
          ..physicalSize = const Size(360, 740)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MukihyllyApp(
            repository: error == null
                ? fakeRepository(catalog: sampleCatalog())
                : fakeRepository(error: error),
            collection: fakeCollection(settings: AppSettings(theme: theme)),
          ),
        );
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pushReplacementNamed(route);
        await tester.pumpAndSettle();
        if (search != null) {
          await tester.enterText(find.byType(TextField), search);
          await tester.pumpAndSettle();
        }
        await expectAccessible(tester);
        handle.dispose();
      });
    }
  }
}
