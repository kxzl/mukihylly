// What a screen reader says, and in which order: the title first, then the
// page, then the tabs; a mug says its name and that it is owned; the fields
// of the mug page say what they are.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';

/// The labels a screen reader reaches by swiping forward, in order.
Future<List<String>> spokenOrder(WidgetTester tester, String route) async {
  tester.view
    ..physicalSize = const Size(360, 740)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: fakeCollection(
        entries: {
          'vd-1991-lantern': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 1),
            duplicates: 1,
          ),
        },
      ),
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(route);
  await tester.pumpAndSettle();
  return [
    for (final node in tester.semantics.simulatedAccessibilityTraversal())
      node.label,
  ];
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('the shelf: title, mugs, then the tabs', (tester) async {
    final handle = tester.ensureSemantics();
    final spoken = await spokenOrder(tester, AppRoutes.shelf);
    final title = spoken.indexOf(Strings.tabShelf);
    final mug = spoken.indexWhere((l) => l.startsWith('Lantern Valley'));
    final tabs = spoken.indexOf(Strings.navOverview);
    expect(title, isNonNegative, reason: '$spoken');
    expect(mug, greaterThan(title), reason: '$spoken');
    expect(tabs, greaterThan(mug), reason: '$spoken');
    // The mug says its name, that it is owned, and its copies.
    expect(spoken, contains(Strings.shelfMugOwnedCopies('Lantern Valley', 2)));
    handle.dispose();
  });

  testWidgets('a mug page: Back and the title come first, fields speak once', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final spoken = await spokenOrder(tester, AppRoutes.mug('vd-1991-lantern'));
    final back = spoken.indexOf(Strings.back);
    final title = spoken.indexOf('Lantern Valley');
    final year = spoken.indexOf(Strings.detailYear);
    expect(back, isNonNegative, reason: '$spoken');
    expect(title, isNonNegative, reason: '$spoken');
    expect(back, lessThan(year), reason: '$spoken');
    expect(title, lessThan(year), reason: '$spoken');
    // A field says what it is once: its printed label is not read as well.
    expect(
      spoken.where((l) => l == Strings.detailValue),
      hasLength(1),
      reason: '$spoken',
    );
    expect(
      spoken.where((l) => l.startsWith(Strings.detailNote)),
      hasLength(1),
      reason: '$spoken',
    );
    handle.dispose();
  });
}
