import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/backup_reminder.dart';

import '../../../helpers/fake_catalog.dart';

CollectionState _mugs() => CollectionState(
  entries: {
    for (final m in sampleCatalog().mugs.take(2))
      m.id: CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
  },
  loaded: true,
);

/// A phone whose saved mugs cannot be read; with [olderAside], mugs set aside
/// by an earlier trouble that can be.
Future<CollectionStore> _start({
  bool badFile = true,
  bool olderAside = false,
}) async {
  final dir = Directory.systemTemp.createTempSync('kept_bad');
  addTearDown(() => dir.deleteSync(recursive: true));
  if (badFile) {
    File('${dir.path}/user_data.json').writeAsStringSync('not mugs');
  }
  if (olderAside) {
    File('${dir.path}/set_aside/user_data.json.bad')
      ..createSync(recursive: true)
      ..writeAsStringSync(CollectionStore.encode(_mugs()))
      ..setLastModifiedSync(DateTime(2026, 11));
  }
  final store = CollectionStore(
    file: CollectionFile(() async => dir),
    saveDelay: const Duration(days: 1),
  );
  addTearDown(store.dispose);
  await store.load();
  return store;
}

Future<void> _app(
  WidgetTester tester,
  CollectionStore store, [
  BackupStatus? status,
]) async {
  tester.view
    ..physicalSize = const Size(800, 4000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
      backupStatus: status,
    ),
  );
  await tester.pump(BackupReminderHost.defaultDelay);
  await _settle(tester);
}

/// Lets the reads of the set-aside folder finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Finder _onBack(String label) => find.descendant(
  of: find.byKey(const ValueKey('unread-back')),
  matching: find.text(label),
);

void main() {
  test(
    'unread until something takes their place; Undo brings it back',
    () async {
      final store = await _start();
      expect(store.keptBadFile, isTrue);
      final replaced = await store.replaceAll(_mugs());
      expect(store.keptBadFile, isFalse);
      await store.restoreSetAside(replaced);
      expect(store.keptBadFile, isTrue);
      // And back to the copy.
      await store.restoreSetAside((await store.undoable()).single);
      expect(store.keptBadFile, isFalse);
    },
  );

  testWidgets('Settings stops saying it after a copy, and says it again after '
      'Undo', (tester) async {
    final store = (await tester.runAsync(_start))!;
    // The card was put away already: nothing but the mugs change.
    final status = BackupStatus();
    await _app(tester, store, status);
    status.setUnreadNotice(false);
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(AppRoutes.settings);
    await _settle(tester);
    final said = find.textContaining(Strings.collectionSetAside);
    expect(said, findsOneWidget);

    final replaced = (await tester.runAsync(() => store.replaceAll(_mugs())))!;
    await _settle(tester);
    expect(said, findsNothing);

    await tester.runAsync(() => store.restoreSetAside(replaced));
    await _settle(tester);
    expect(said, findsOneWidget);
  });

  testWidgets('the card offers the mugs kept aside when they are the newest', (
    tester,
  ) async {
    final store = (await tester.runAsync(
      () => _start(badFile: false, olderAside: true),
    ))!;
    await _app(tester, store, BackupStatus()..setUnreadNotice(true));
    expect(_onBack(Strings.restoreAsideTitle), findsOneWidget);
  });

  testWidgets('the card does not offer a set older than the unread one', (
    tester,
  ) async {
    final store = (await tester.runAsync(() => _start(olderAside: true)))!;
    await _app(tester, store);
    expect(_onBack(Strings.importTitle), findsOneWidget);
    // Settings still has it.
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(AppRoutes.safe);
    await _settle(tester);
    expect(find.byKey(const ValueKey('restore-aside')), findsOneWidget);
  });
}
