import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/backup_reminder.dart';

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
  bool unreadable = false;

  @override
  bool get readOnly => unreadable;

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
  SetAsideCollection? aside, {
  bool readOnly = false,
}) async {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = _AsideStore(aside)
    ..value = const CollectionState(loaded: true)
    ..unreadable = readOnly;
  addTearDown(store.dispose);
  final documents = Directory.systemTemp.createTempSync('restore_aside');
  addTearDown(() => documents.deleteSync(recursive: true));
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
      backup: BackupService(
        store: store,
        documents: () async => documents,
        temp: () async => documents,
      ),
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
    // The service looks at real files before it asks the store.
    for (var i = 0; i < 200 && store.restores == 0; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(store.restores, 1);
    expect(store.value.entries.length, 3);
    expect(find.text(Strings.restoreAsideTitle), findsNothing);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a read-only session says so in Settings', (tester) async {
    await _pump(tester, null, readOnly: true);
    expect(find.text(Strings.collectionReadOnly), findsOneWidget);
  });

  testWidgets('the restore text does not promise to repair damage', (
    tester,
  ) async {
    expect(Strings.restoreAsideBody(3), isNot(contains('could not be read')));
  });

  testWidgets('home shows the read-only notice after the start', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = _AsideStore(null)
      ..value = const CollectionState(loaded: true)
      ..unreadable = true;
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
      ),
    );
    await tester.pump(BackupReminderHost.defaultDelay);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(Strings.collectionReadOnly), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 20));
  });
}
