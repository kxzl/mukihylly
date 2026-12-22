// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/scene_scope.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';
import 'package:mukihylly/ui/screens/missing/dotted_rule.dart';
import 'package:mukihylly/ui/screens/missing/missing_body.dart';
import 'package:mukihylly/ui/screens/overview/overview_tiles.dart';
import 'package:mukihylly/ui/screens/settings_screen.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_view.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_colophon.dart';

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

/// A label on an index tab.
Finder tabLabel(String label) =>
    find.descendant(of: find.byType(BookTabs), matching: find.text(label));

int selectedTab(WidgetTester tester) =>
    tester.widgetList<BookTabs>(find.byType(BookTabs)).first.selected;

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
        final rect = tester.getRect(tabLabel(label));
        expect(rect.left, greaterThanOrEqualTo(0), reason: label);
        expect(rect.right, lessThanOrEqualTo(360), reason: label);
      }
      // The three tabs stick out of the page stack at the foot: no strip, no
      // chips on top, the Settings ribbon in the header.
      expect(find.byType(BookTabs), findsOneWidget);
      expect(find.byType(RibbonBookmark), findsOneWidget);
      expect(find.widgetWithText(PencilChip, Strings.tabShelf), findsNothing);
      expect(tester.getRect(find.byType(BookTabs)).bottom, greaterThan(600));
    });

    testWidgets('$route at text scale 2.0 and 360 dp does not overflow', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await pumpHome(tester, route);

      expect(tester.takeException(), isNull);
      for (final label in [
        Strings.tabShelf,
        Strings.tabMissing,
        Strings.navOverview,
      ]) {
        final rect = tester.getRect(tabLabel(label));
        expect(rect.left, greaterThanOrEqualTo(0), reason: label);
        expect(rect.right, lessThanOrEqualTo(360), reason: label);
      }
    });
  }

  testWidgets('the tabs take the room at the foot of the list: Overview and '
      'Not yet owned end clear of them', (tester) async {
    await pumpHome(tester, AppRoutes.missing);
    final tabs = tester.getRect(find.byType(BookTabs));
    final inset = BookTabs.insetOf(tester.element(find.byType(MissingBody)));
    expect(inset, greaterThanOrEqualTo(tabs.height));

    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -3000),
    );
    await tester.pumpAndSettle();
    expect(
      tabs.top - tester.getRect(find.byType(DottedRule).last).bottom,
      greaterThanOrEqualTo(0),
    );
  });

  testWidgets(
    'the Overview floor ends above the tabs: its last row scrolls clear '
    'of the tabs',
    (tester) async {
      await pumpHome(tester, AppRoutes.overview);
      final tabs = find.byType(BookTabs);
      final inset = BookTabs.insetOf(
        tester.element(find.byType(OverviewTiles)),
      );
      expect(inset, greaterThan(0));

      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      final last = find.byType(SeriesRow).last;
      expect(
        tester.getRect(last).bottom,
        lessThanOrEqualTo(tester.getRect(tabs).top),
      );
    },
  );

  // Fault 19: the tabs are a strip that floats above the system bar, and the
  // list showed under it (mug names below the three tabs on a phone).
  for (final (name, bar) in [('gesture bar', 24.0), ('three buttons', 48.0)]) {
    testWidgets('no page list shows under the tabs with a $name', (
      tester,
    ) async {
      tester.view.padding = FakeViewPadding(bottom: bar);
      tester.view.viewPadding = FakeViewPadding(bottom: bar);
      for (final route in [
        AppRoutes.shelf,
        AppRoutes.missing,
        AppRoutes.overview,
      ]) {
        await pumpHome(tester, route);
        final foot = 740 - bar - BookTokens.stripFloat;
        for (final list in find.byType(CustomScrollView).evaluate()) {
          final box = list.renderObject! as RenderBox;
          expect(
            box.localToGlobal(Offset(0, box.size.height)).dy,
            lessThanOrEqualTo(foot + 0.5),
            reason: route,
          );
        }
      }
    });
  }

  // Seen on an Android emulator: "Legg til et …" at the largest settings.
  testWidgets('the shelf buttons keep every word at the largest text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    addTearDown(() => L10n.setLanguage('en'));
    final collection = fakeCollection(
      settings: const AppSettings(uiSize: UiSize.extraLarge, language: 'nb'),
      entries: {'alpha': CollectionEntry(mark: Mark.owned)},
    );
    await pumpHome(tester, AppRoutes.shelf, collection: collection);
    for (final label in [Strings.addChoiceTitle, Strings.findMug]) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text(label).first,
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: label);
    }
  });

  testWidgets('the sign is centred on the page', (tester) async {
    await pumpHome(tester, AppRoutes.shelf);
    // Wide enough that both sides of the header take the same room (the test
    // font makes the ribbon's word far wider than the real one does).
    tester.view.physicalSize = const Size(600, 800);
    await tester.pumpAndSettle();

    // Centred on the page between the gutter and the page stack.
    expect(
      tester.getCenter(find.byType(PencilSignTitle)).dx,
      closeTo((BookGutter.width + 600 - BookTokens.stackEdge) / 2, 1),
    );
  });

  testWidgets('the ribbon bookmark opens Settings', (tester) async {
    await pumpHome(tester, AppRoutes.shelf);

    await tester.tap(find.byType(RibbonBookmark));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('the tabs switch the page and say which is selected', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpHome(tester, AppRoutes.shelf);

    Finder tab(String label) => find.ancestor(
      of: tabLabel(label),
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

    await tester.tap(tabLabel(Strings.tabMissing));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(tab(Strings.tabMissing)),
      isSemantics(label: Strings.tabMissing, isSelected: true),
    );
    expect(find.text(Strings.addFirstTitle), findsNothing);
    handle.dispose();
  });

  testWidgets('a page keeps its state while another page is shown', (
    tester,
  ) async {
    await pumpHome(tester, AppRoutes.missing);
    final wish = find.widgetWithText(PencilChip, Strings.filterWishlist);
    await tester.tap(wish);
    await tester.pumpAndSettle();
    expect(find.text(Strings.wishlistEmpty), findsOneWidget);

    await tester.tap(tabLabel(Strings.navOverview));
    await tester.pumpAndSettle();
    expect(find.text(Strings.overviewOwned), findsOneWidget);
    // The hidden page does not show, take taps or speak.
    expect(find.text(Strings.wishlistEmpty), findsNothing);

    await tester.tap(tabLabel(Strings.tabMissing));
    await tester.pumpAndSettle();
    expect(find.text(Strings.wishlistEmpty), findsOneWidget);
    expect(tester.widget<PencilChip>(wish).selected, isTrue);
  });

  testWidgets('a page keeps its scroll offset while another page is shown', (
    tester,
  ) async {
    await pumpHome(tester, AppRoutes.missing);
    final list = find.byType(CustomScrollView).first;
    await tester.drag(list, const Offset(0, -300));
    await tester.pumpAndSettle();
    final scrolled = tester.getTopLeft(find.byType(DottedRule).first).dy;

    await tester.tap(tabLabel(Strings.navOverview));
    await tester.pumpAndSettle();
    await tester.tap(tabLabel(Strings.tabMissing));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(DottedRule).first).dy, scrolled);
  });

  testWidgets('a tap on a tab during a page change is not blocked: the '
      'running change lands and the next one starts', (tester) async {
    await pumpHome(tester, AppRoutes.shelf);
    await tester.tap(tabLabel(Strings.tabMissing));
    // Part-way through the change (under the 580 ms it takes): both pages
    // show their tabs, the new one is first.
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(tabLabel(Strings.navOverview).first);
    await tester.pump();
    expect(selectedTab(tester), HomeTab.overview.index);
    await tester.pumpAndSettle();
    expect(selectedTab(tester), HomeTab.overview.index);
    expect(find.text(Strings.overviewOwned), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a swipe turns the page, also from a mug, and the tabs show it '
      'as soon as the finger lets go', (tester) async {
    await pumpHome(tester, AppRoutes.shelf);
    await tester.flingFrom(const Offset(300, 400), const Offset(-150, 6), 900);
    await tester.pump();
    expect(selectedTab(tester), HomeTab.missing.index);
    await tester.pumpAndSettle();
    expect(find.text(Strings.findMug).hitTestable(), findsOneWidget);
    expect(find.byType(HomeScreen), findsOneWidget, reason: 'no mug opened');
    // Back leaves by the opening tab, as after a tap.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(selectedTab(tester), HomeTab.shelf.index);
  });

  testWidgets('a swipe on the tabs turns nothing', (tester) async {
    await pumpHome(tester, AppRoutes.missing);
    final at = tester.getCenter(tabLabel(Strings.tabMissing));
    await tester.flingFrom(at, const Offset(-150, 0), 900);
    await tester.pumpAndSettle();
    expect(selectedTab(tester), HomeTab.missing.index);
  });

  testWidgets('the tabs are built once over the pages: they stay put while '
      'a leaf turns, and every page keeps their room (art pass F9)', (
    tester,
  ) async {
    await pumpHome(tester, AppRoutes.shelf);
    final rest = tester.getRect(find.byType(BookTabs));
    await tester.tap(tabLabel(Strings.tabMissing));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    // Mid change, the pages turn inside the switcher; the tabs are not on
    // any page, and nothing that moves holds them.
    expect(find.byType(BookTabs, skipOffstage: false), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(BookTabs),
        matching: find.byType(BookTurnSwitcher),
      ),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: find.byType(BookTabs),
        matching: find.descendant(
          of: find.byType(HomeScreen),
          matching: find.byType(MotionPoseBox),
        ),
      ),
      findsNothing,
    );
    await tester.pumpAndSettle();
    for (final body in [
      find.byType(MissingBody, skipOffstage: false),
      find.byType(ShelfView, skipOffstage: false),
    ]) {
      expect(BookTabs.insetOf(tester.element(body)), closeTo(rest.height, 0.5));
    }
  });

  /// Lets Home build its hidden pages offstage (one per idle slot).
  Future<void> warmPages(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: BookMotion.warmIdle + 50));
      await tester.pump();
    }
  }

  testWidgets('hidden pages take no keyboard focus (review 131 S1)', (
    tester,
  ) async {
    await pumpHome(tester, AppRoutes.shelf);
    await warmPages(tester);
    expect(find.byType(MissingBody, skipOffstage: false), findsOneWidget);
    for (var i = 0; i < 60; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focus = FocusManager.instance.primaryFocus?.context;
      if (focus == null) continue;
      var hidden = false;
      focus.visitAncestorElements((e) {
        final w = e.widget;
        if (w is Offstage && w.offstage) hidden = true;
        return !hidden;
      });
      expect(hidden, isFalse, reason: 'Tab $i focused a hidden page');
    }
  });

  testWidgets('a warm build of a hidden page keeps the scene scroll; a '
      'page shown by a change sets it (review 131 S2)', (tester) async {
    await pumpHome(tester, AppRoutes.missing);
    final session = SceneScope.of(tester.element(find.byType(MissingBody)));
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    final scrolled = session.scroll;
    expect(scrolled, greaterThan(0));
    await warmPages(tester);
    expect(find.byType(ShelfView, skipOffstage: false), findsOneWidget);
    expect(session.scroll, scrolled);
    await tester.tap(tabLabel(Strings.tabShelf));
    await tester.pumpAndSettle();
    expect(session.scroll, 0, reason: 'the Shelf is at its top');
    await tester.tap(tabLabel(Strings.tabMissing));
    await tester.pumpAndSettle();
    expect(session.scroll, scrolled, reason: 'back on the scrolled page');
  });

  testWidgets('hidden pages do not fold under a push (review 131 S3)', (
    tester,
  ) async {
    await pumpHome(tester, AppRoutes.shelf);
    await warmPages(tester);
    final hidden = BookPage.of(
      tester.element(find.byType(MissingBody, skipOffstage: false)),
    );
    final shown = BookPage.of(tester.element(find.byType(ShelfView)));
    await tester.tap(find.byType(RibbonBookmark));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(shown.stand.value, 0, reason: 'the shown page folds');
    expect(hidden.stand.value, 1, reason: 'a hidden page stays as it is');
    await tester.pumpAndSettle();
  });

  testWidgets('the new page takes taps while the change runs', (tester) async {
    await pumpHome(tester, AppRoutes.shelf);
    await tester.tap(tabLabel(Strings.tabMissing));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.widgetWithText(PencilChip, Strings.filterWishlist));
    await tester.pump();
    expect(
      tester
          .widget<PencilChip>(
            find.widgetWithText(PencilChip, Strings.filterWishlist),
          )
          .selected,
      isTrue,
    );
    await tester.pumpAndSettle();
  });

  testWidgets('a screen reader meets the sign, then the Settings ribbon, '
      'and the tabs last', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpHome(tester, AppRoutes.missing);
    final order = <String>[];
    void walk(SemanticsNode node) {
      if (node.label.isNotEmpty) order.add(node.label);
      node.visitChildren((child) {
        walk(child);
        return true;
      });
    }

    // ignore: deprecated_member_use
    walk(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
    int at(String label) => order.indexWhere((l) => l.contains(label));
    final reason = order.join(' | ');
    final sign = order.indexOf(Strings.tabMissing);
    expect(sign, greaterThanOrEqualTo(0), reason: reason);
    expect(at(Strings.navSettings), greaterThan(sign));
    // The tabs are the last of the page.
    expect(
      order.lastIndexOf(Strings.tabShelf),
      greaterThan(at('Alpha Mug')),
      reason: reason,
    );
    expect(order.lastIndexOf(Strings.tabMissing), order.length - 2);
    expect(order.last, Strings.navOverview, reason: reason);
    // TODO(A): the page puts its header after the content (the sign and the
    // ribbon should come first, page plan section 2); a change in BookPage.
    handle.dispose();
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
      expect(selectedTab(tester), HomeTab.overview.index);

      await back(tester);
      expect(homes, findsNWidgets(2));
      expect(selectedTab(tester), HomeTab.shelf.index);

      // On the opening tab, back leaves this Home.
      await back(tester);
      expect(homes, findsOneWidget);
    });
  });

  for (final route in [AppRoutes.shelf, AppRoutes.missing]) {
    testWidgets('on $route the last row scrolls clear of the tabs', (
      tester,
    ) async {
      await pumpHome(
        tester,
        route,
        // Short, so the steps do not fit and the shelf scrolls.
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
      final list = find.byType(CustomScrollView).first;
      final tabs = tester.getRect(find.byType(BookTabs));

      await tester.fling(list, const Offset(0, -3000), 3000);
      await tester.pumpAndSettle();
      // This shelf is longer than the screen, so it ends with the colophon
      // ("Fin."): that is the last thing on the page.
      final last = route == AppRoutes.missing
          ? find.byType(DottedRule).last
          : find.byType(ShelfColophon);
      expect(tester.getRect(last).bottom, lessThanOrEqualTo(tabs.top + 0.5));
    });
  }
}
