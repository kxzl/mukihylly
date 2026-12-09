// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../helpers/fake_catalog.dart';

Future<void> pumpHome(WidgetTester tester, String route) async {
  tester.view.physicalSize = const Size(360, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: fakeCollection(),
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
      isSemantics(
        label: Strings.tabShelf,
        isButton: true,
        isSelected: true,
      ),
    );
    expect(
      tester.getSemantics(tab(Strings.tabMissing)),
      isSemantics(
        label: Strings.tabMissing,
        isButton: true,
        isSelected: false,
      ),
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
}
