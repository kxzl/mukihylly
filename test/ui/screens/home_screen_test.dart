// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/scene/scene_backdrop.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';
import 'package:mukihylly/ui/screens/overview/overview_tiles.dart';

import '../../helpers/fake_catalog.dart';

Future<void> pumpHome(
  WidgetTester tester,
  String route, {
  CollectionStore? collection,
  double height = 740,
}) async {
  tester.view.physicalSize = Size(360, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: collection ?? fakeCollection(),
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(route);
  await tester.pumpAndSettle();
}

/// A label in the nav strip (the Overview tiles use the same words).
Finder navLabel(String label) => find.descendant(
  of: find.byType(PencilNavStrip),
  matching: find.text(label),
);

void main() {
  // The test font is wider than a phone font, so this is a hard case for a
  // 360 dp screen. Nothing may overflow.
  for (final route in [
    AppRoutes.shelf,
    AppRoutes.missing,
    AppRoutes.overview,
  ]) {
    testWidgets('the full home screen $route lays out at 360 dp', (
      tester,
    ) async {
      await pumpHome(tester, route);

      expect(tester.takeException(), isNull);
      for (final label in [
        Strings.tabShelf,
        Strings.tabMissing,
        Strings.navOverview,
      ]) {
        final rect = tester.getRect(navLabel(label));
        expect(rect.left, greaterThanOrEqualTo(0), reason: label);
        expect(rect.right, lessThanOrEqualTo(360), reason: label);
      }
      // The three tabs are in the nav strip, at the foot: no chips on top.
      expect(find.byType(PencilNavStrip), findsOneWidget);
      expect(find.widgetWithText(PencilChip, Strings.tabShelf), findsNothing);
      expect(find.byTooltip(Strings.navOverview), findsNothing);
      expect(
        tester.getRect(find.byType(PencilNavStrip)).bottom,
        greaterThan(600),
      );
    });
  }

  testWidgets('the Overview reads the nav inset: its last row scrolls clear '
      'of the strip', (tester) async {
    await pumpHome(tester, AppRoutes.overview);
    final strip = find.byType(PencilNavStrip);
    final inset = HomeNavInset.of(tester.element(find.byType(OverviewTiles)));
    expect(inset, greaterThan(0));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    final last = find.byType(SeriesRow).last;
    expect(
      tester.getRect(last).bottom,
      lessThanOrEqualTo(tester.getRect(strip).top),
    );
  });

  testWidgets('Not yet owned ends clear of the strip, with air above it', (
    tester,
  ) async {
    await pumpHome(tester, AppRoutes.missing);
    final strip = tester.getRect(find.byType(PencilNavStrip));

    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    final last = find.byType(PencilCard).last;
    expect(
      strip.top - tester.getRect(last).bottom,
      greaterThanOrEqualTo(AppSpacing.l),
    );
  });

  testWidgets('the sign is centred on the page', (tester) async {
    await pumpHome(tester, AppRoutes.shelf);

    expect(tester.getCenter(find.byType(PencilSignTitle)).dx, closeTo(180, 1));
  });

  testWidgets('the nav strip switches the tab and says which is selected', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpHome(tester, AppRoutes.shelf);

    Finder tab(String label) => find.ancestor(
      of: navLabel(label),
      matching: find.byType(PencilPressable),
    );
    expect(
      tester.getSemantics(tab(Strings.tabShelf)),
      isSemantics(label: Strings.tabShelf, isButton: true, isSelected: true),
    );
    expect(
      tester.getSemantics(tab(Strings.tabMissing)),
      isSemantics(label: Strings.tabMissing, isButton: true, isSelected: false),
    );

    await tester.tap(navLabel(Strings.tabMissing));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(tab(Strings.tabMissing)),
      isSemantics(label: Strings.tabMissing, isSelected: true),
    );
    expect(find.text(Strings.emptyShelfTitle), findsNothing);
    handle.dispose();
  });

  testWidgets('a tab keeps its state while another tab is shown', (
    tester,
  ) async {
    await pumpHome(tester, AppRoutes.missing);
    final search = find.byKey(const ValueKey('missing-search'));
    await tester.enterText(
      find.descendant(of: search, matching: find.byType(EditableText)),
      'zzz',
    );
    await tester.pumpAndSettle();
    expect(find.text(Strings.noMatch), findsOneWidget);

    await tester.tap(navLabel(Strings.navOverview));
    await tester.pumpAndSettle();
    expect(find.text(Strings.overviewOwned), findsOneWidget);
    // The hidden tab does not show, take taps or speak.
    expect(find.text(Strings.noMatch), findsNothing);

    await tester.tap(navLabel(Strings.tabMissing));
    await tester.pumpAndSettle();
    expect(find.text(Strings.noMatch), findsOneWidget);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(of: search, matching: find.byType(EditableText)),
          )
          .controller
          .text,
      'zzz',
    );
  });

  group('back', () {
    Future<void> back(WidgetTester tester) async {
      final message = const JSONMethodCodec().encodeMethodCall(
        const MethodCall('popRoute'),
      );
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/navigation',
        message,
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    testWidgets('on another tab goes to the opening tab first', (tester) async {
      // The Opens-with setting is the Shelf by default.
      await pumpHome(tester, AppRoutes.shelf);
      // A second Home on top of the first, opened on another tab.
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed(AppRoutes.overview);
      await tester.pumpAndSettle();
      final homes = find.byType(HomeScreen, skipOffstage: false);
      expect(homes, findsNWidgets(2));
      int selected() =>
          tester.widget<PencilNavStrip>(find.byType(PencilNavStrip)).selected;
      expect(selected(), HomeTab.overview.index);

      await back(tester);
      expect(homes, findsNWidgets(2));
      expect(selected(), HomeTab.shelf.index);

      // On the opening tab, back leaves this Home.
      await back(tester);
      expect(homes, findsOneWidget);
    });
  });

  testWidgets('the scene slides to the offset of the tab that is shown', (
    tester,
  ) async {
    await pumpHome(tester, AppRoutes.missing);
    double scene() =>
        tester.widget<SceneBackdrop>(find.byType(SceneBackdrop)).scroll!.value;

    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    final scrolled = scene();
    expect(scrolled, greaterThan(0));

    // The Overview was never scrolled: the scene goes back to 0.
    await tester.tap(navLabel(Strings.navOverview));
    await tester.pumpAndSettle();
    expect(scene(), 0);

    // And back to where Not yet owned was left.
    await tester.tap(navLabel(Strings.tabMissing));
    await tester.pumpAndSettle();
    expect(scene(), scrolled);
  });

  for (final route in [AppRoutes.shelf, AppRoutes.missing]) {
    testWidgets('on $route the strip lies over the list, and the last row '
        'scrolls clear of it', (tester) async {
      await pumpHome(
        tester,
        route,
        // Short, so the planks do not fit and the shelf scrolls.
        height: 480,
        collection: fakeCollection(
          entries: {
            for (final id in [
              'vd-1991-lantern',
              'vd-1996-footbridge',
              'vd-1998-kettle',
              'sb-2003-tidepool',
              'sb-2005-lighthouse',
              'sb-2009-sailboat',
              'wl-2012-snowfall',
              'wl-2015-sled',
              'wl-2018-aurora',
            ])
              id: CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026, 1, 1),
              ),
          },
        ),
      );
      final list = find.byType(ListView).first;
      final strip = find.byType(PencilNavStrip);

      // No hard edge: the list runs to the foot of the body, under the strip.
      expect(
        tester.getRect(list).bottom,
        greaterThanOrEqualTo(tester.getRect(strip).bottom),
      );
      // Its bottom padding is the strip and the gaps round it.
      final padding = tester
          .widget<ListView>(list)
          .padding!
          .resolve(TextDirection.ltr);
      expect(
        padding.bottom,
        greaterThanOrEqualTo(tester.getSize(strip).height + AppSpacing.s),
      );

      // Scrolled to the end, the last card stands above the strip.
      await tester.fling(list, const Offset(0, -3000), 3000);
      await tester.pumpAndSettle();
      final cards = find.descendant(
        of: list,
        matching: route == AppRoutes.missing
            ? find.byType(PencilCard)
            : find.byType(PencilTag),
      );
      expect(
        tester.getRect(cards.last).bottom,
        lessThanOrEqualTo(tester.getRect(strip).top + 0.5),
      );
    });
  }
}
