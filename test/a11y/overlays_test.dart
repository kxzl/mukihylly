// The accessibility guidelines on what is not a plain route: the long-press
// menu, the "Owned since" sheet, the scan screens and the capture screen.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/capture_screen.dart';

import '../helpers/a11y.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/fake_camera_gateway.dart';
import '../helpers/fake_catalog.dart';
import '../helpers/fixture_catalog.dart';
import '../ui/screens/scan_live_test.dart' as live;
import '../ui/screens/scan_screen_test.dart'
    show ScriptedMatcher, choice, pumpScan, shoot, unsure;

void main() {
  setUpAll(loadBundledFonts);

  for (final size in [UiSize.normal, UiSize.extraLarge]) {
    for (final theme in [ThemeSetting.light, ThemeSetting.dark]) {
      final tag = '${size.name}, ${theme.name}';
      final settings = AppSettings(uiSize: size, theme: theme);

      testWidgets('the mug menu, $tag', (tester) async {
        final handle = tester.ensureSemantics();
        tester.view
          ..physicalSize = const Size(360, 740)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MukihyllyApp(
            repository: fakeRepository(catalog: fixtureCatalog()),
            collection: fakeCollection(
              settings: settings,
              entries: {
                'alpha': CollectionEntry(
                  mark: Mark.owned,
                  added: DateTime(2026, 12, 1),
                ),
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.longPress(find.text('Alpha Mug'));
        await tester.pumpAndSettle();
        expect(find.text(Strings.menuMoveToWishlist), findsOneWidget);
        await expectAccessible(tester, contrast: size == UiSize.normal);
        handle.dispose();
      });

      testWidgets('the Owned since sheet, $tag', (tester) async {
        final handle = tester.ensureSemantics();
        tester.view
          ..physicalSize = const Size(360, 740)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MukihyllyApp(
            repository: fakeRepository(catalog: fixtureCatalog()),
            collection: fakeCollection(
              settings: settings,
              entries: {
                'alpha': CollectionEntry(
                  mark: Mark.owned,
                  added: DateTime(2026, 12, 1),
                ),
              },
            ),
          ),
        );
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pushReplacementNamed(AppRoutes.mug('alpha'));
        await tester.pumpAndSettle();
        final change = find.byKey(const ValueKey('owned-since-edit'));
        await tester.ensureVisible(change);
        await tester.pumpAndSettle();
        await tester.tap(change);
        await tester.pumpAndSettle();
        expect(find.text(Strings.ownedSheetTitle), findsOneWidget);
        await expectAccessible(tester, contrast: size == UiSize.normal);
        handle.dispose();
      });

      testWidgets('the capture screen, $tag', (tester) async {
        final handle = tester.ensureSemantics();
        tester.view
          ..physicalSize = const Size(360, 740)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme == ThemeSetting.dark ? AppTheme.dark : AppTheme.light,
            home: CaptureScreen(
              gateway: FakeCameraGateway(),
              openingText: Strings.captureOpening,
              hintText: Strings.captureHint,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectAccessible(tester, contrast: size == UiSize.normal);
        handle.dispose();
      });
    }
  }

  // The scan screens use a fixed phone and the light theme.
  testWidgets('the live scan view', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpScan(
      tester,
      matcher: ScriptedMatcher([
        unsure(['beta']),
      ]),
    );
    expect(find.text(Strings.scanHint), findsOneWidget);
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('the scan list of likely mugs', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpScan(
      tester,
      matcher: ScriptedMatcher([
        unsure(['beta', 'alpha', 'gamma']),
      ]),
    );
    await shoot(tester);
    expect(choice('alpha'), findsOneWidget);
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('the live scan list with the own-photo tick', (tester) async {
    final handle = tester.ensureSemantics();
    final rig = await live.openLive(tester, [
      live.always(live.matched(live.run('alpha'))),
    ]);
    await rig.feed(tester, 1600);
    await tester.tap(live.more);
    await tester.pumpAndSettle();
    await tester.tap(live.ownToggle);
    await tester.pumpAndSettle();
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('the live scan strip of likely mugs', (tester) async {
    final handle = tester.ensureSemantics();
    final rig = await live.openLive(tester, [
      live.always(live.matched(unsure(['alpha', 'beta', 'gamma']))),
    ]);
    await rig.feed(tester, 2000);
    expect(live.strip, findsOneWidget);
    await expectAccessible(tester);
    handle.dispose();
  });
}
