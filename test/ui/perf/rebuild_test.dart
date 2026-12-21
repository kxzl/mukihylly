// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';

/// Runs [act], draws one frame, and counts the elements Flutter rebuilt in it,
/// by the type of their widget.
Future<Map<String, int>> rebuildsOf(
  WidgetTester tester,
  void Function() act,
) async {
  final counts = <String, int>{};
  debugOnRebuildDirtyWidget = (element, builtOnce) => counts.update(
    element.widget.runtimeType.toString(),
    (n) => n + 1,
    ifAbsent: () => 1,
  );
  try {
    act();
    await tester.pump();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return counts;
}

void main() {
  setUpAll(loadBundledFonts);

  late Catalog catalog;
  late CollectionStore store;

  Future<void> openShelf(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    catalog = sampleCatalog();
    store = fakeCollection(
      entries: {
        for (final mug in catalog.mugs.take(9))
          mug.id: CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 1),
          ),
      },
    );
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: catalog),
        collection: store,
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(AppRoutes.shelf);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
  }

  testWidgets('a mark does not rebuild the MaterialApp shell', (tester) async {
    await openShelf(tester);
    final counts = await rebuildsOf(
      tester,
      () => store.mark(catalog.mugs[9].id, Mark.owned),
    );
    expect(counts['MaterialApp'], isNull);
    expect(counts['WidgetsApp'], isNull);
    expect(counts['Navigator'], isNull);
    // The shelf itself still shows the new mug.
    expect(counts['ShelfView'], 1);
  });

  testWidgets('a setting the shell does not read does not rebuild it', (
    tester,
  ) async {
    await openShelf(tester);
    final counts = await rebuildsOf(
      tester,
      () => store.updateSettings((s) => s.copyWith(sort: SortOrder.name)),
    );
    expect(counts['MaterialApp'], isNull);
  });

  testWidgets('theme, motion, text size and language still rebuild it', (
    tester,
  ) async {
    await openShelf(tester);
    for (final change in <AppSettings Function(AppSettings)>[
      (s) => s.copyWith(theme: ThemeSetting.dark),
      (s) => s.copyWith(motion: MotionSetting.reduced),
      (s) => s.copyWith(uiSize: UiSize.extraLarge),
      (s) => s.copyWith(language: 'nb'),
    ]) {
      final counts = await rebuildsOf(
        tester,
        () => store.updateSettings(change),
      );
      expect(counts['MaterialApp'], 1);
    }
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
  });
}
