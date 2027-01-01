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
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/backup_reminder.dart';

import '../../../helpers/answers.dart';
import '../../../helpers/fake_catalog.dart';
import '../../../helpers/wait_for.dart';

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
  bool full = false;

  @override
  bool get moveFailed => full;

  @override
  bool get readOnly => unreadable;

  @override
  Future<SetAsideCollection?> newestSetAside() async => aside;

  @override
  Future<List<SetAsideCollection>> undoable() async => const [];

  @override
  Future<void> restoreSetAside(SetAsideCollection a) async {
    restores++;
    value = CollectionState(entries: a.state.entries, loaded: true);
    aside = null;
  }
}

/// A collection file on a phone with no space left.
class _FullPhone extends CollectionFile {
  _FullPhone() : super(() async => Directory.systemTemp);

  @override
  Future<void> write(String text) async =>
      throw const FileSystemException('disk full');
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
  bool moveFailed = false,
}) async {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = _AsideStore(aside)
    ..value = const CollectionState(loaded: true)
    ..unreadable = readOnly
    ..full = moveFailed;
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
      .pushNamed(AppRoutes.safe);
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
      find.text(
        Strings.restoreAsideState(DateTime(2026, 12, 15), 2, wanted: 1),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text(Strings.restoreAsideTitle));
    await tester.pumpAndSettle();
    expect(find.text(Strings.restoreAsideBody(2, wanted: 1)), findsOneWidget);
    final (red, white) = store.value.entries.isEmpty
        ? (Strings.importReplace, Strings.importCancel)
        : (Strings.importCancel, Strings.importReplace);
    expectAnswers(tester, red: red, white: white, no: Strings.importCancel);
    // Cancel changes nothing.
    await tester.tap(find.text(Strings.importCancel));
    await tester.pumpAndSettle();
    expect(store.restores, 0);

    await tester.tap(find.text(Strings.restoreAsideTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.importReplace));
    // The service looks at real files before it asks the store.
    await pumpUntil(tester, () => store.restores == 1);
    await tester.pumpAndSettle();

    expect(store.restores, 1);
    expect(store.value.entries.length, 3);
    expect(find.text(Strings.restoreAsideTitle), findsNothing);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('an Undo from before the swap is gone when it says done', (
    tester,
  ) async {
    final store = await _pump(tester, _aside());
    StickyNoteToast.show(
      tester.element(find.byType(Text).first),
      message: Strings.toastRemovedOwned,
      actionLabel: Strings.undo,
      onAction: () {},
      keep: true,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.restoreAsideTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.importReplace));
    await pumpUntil(tester, () => store.restores == 1);
    await tester.pumpAndSettle();
    expect(find.text(Strings.restoreAsideDone), findsOneWidget);
    expect(find.text(Strings.undo), findsNothing);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a read-only session says so in Settings', (tester) async {
    await _pump(tester, null, readOnly: true);
    expect(find.text(Strings.collectionReadOnly), findsOneWidget);
  });

  testWidgets('a session with no room to move files says so', (tester) async {
    final store = await _pump(tester, null, readOnly: true, moveFailed: true);
    expect(store.moveFailed, isTrue);
    expect(find.text(Strings.collectionMoveFailed), findsOneWidget);
    expect(find.text(Strings.collectionReadOnly), findsNothing);
  });

  testWidgets('the restore text does not promise to repair damage', (
    tester,
  ) async {
    expect(Strings.restoreAsideBody(3), isNot(contains('could not be read')));
  });

  testWidgets('home says once that a change was not saved', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = CollectionStore(
      file: _FullPhone(),
      saveDelay: const Duration(milliseconds: 500),
    )..value = const CollectionState(loaded: true);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
      ),
    );
    await tester.pump();
    // It fails as the app goes away: the note waits until the user is back.
    store.mark('a', Mark.owned);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.saveFailed.value, isTrue);
    expect(find.text(Strings.saveFailed), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(Strings.saveFailed), findsOneWidget);

    await tester.pump(BackupReminderHost.noticeHold);
    await tester.pumpAndSettle();
    expect(find.text(Strings.saveFailed), findsNothing);

    // The next failures in this session are silent.
    store.mark('b', Mark.owned);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(Strings.saveFailed), findsNothing);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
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
