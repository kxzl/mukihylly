import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../../helpers/fake_catalog.dart';

/// A store with a scripted set-aside collection and no disk work.
class _AsideStore extends CollectionStore {
  _AsideStore(this.aside)
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      );

  SetAsideCollection? aside;
  int restores = 0;

  @override
  Future<SetAsideCollection?> newestSetAside() async => aside;

  @override
  Future<void> restoreSetAside(SetAsideCollection a) async {
    restores++;
    value = CollectionState(entries: a.state.entries, loaded: true);
    aside = null;
  }
}

SetAsideCollection _aside() => SetAsideCollection(
  File('unused'),
  CollectionState(
    entries: {
      'a': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
      'b': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
      'c': CollectionEntry(mark: Mark.wishlist, added: DateTime(2026)),
    },
    loaded: true,
  ),
  DateTime(2026, 12, 15),
);

Future<_AsideStore> _pump(
  WidgetTester tester,
  SetAsideCollection? aside,
) async {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = _AsideStore(aside)..value = const CollectionState(loaded: true);
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushNamed(AppRoutes.settings);
  await tester.pumpAndSettle();
  return store;
}

void main() {
  testWidgets('no row when nothing was set aside', (tester) async {
    await _pump(tester, null);
    expect(find.text(Strings.restoreAsideTitle), findsNothing);
    expect(find.text(Strings.importTitle), findsOneWidget);
  });

  testWidgets('the row shows the date and count, asks, then restores', (
    tester,
  ) async {
    final store = await _pump(tester, _aside());
    expect(find.text(Strings.restoreAsideTitle), findsOneWidget);
    expect(
      find.text(Strings.restoreAsideState(DateTime(2026, 12, 15), 3)),
      findsOneWidget,
    );

    await tester.tap(find.text(Strings.restoreAsideTitle));
    await tester.pumpAndSettle();
    expect(find.text(Strings.restoreAsideBody(3)), findsOneWidget);
    // Cancel changes nothing.
    await tester.tap(find.text(Strings.importCancel));
    await tester.pumpAndSettle();
    expect(store.restores, 0);

    await tester.tap(find.text(Strings.restoreAsideTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.importReplace));
    await tester.pumpAndSettle();

    expect(store.restores, 1);
    expect(store.value.entries.length, 3);
    expect(find.text(Strings.restoreAsideTitle), findsNothing);
    await tester.pump(const Duration(seconds: 6));
  });
}
