import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../../helpers/answers.dart';
import '../../../helpers/fake_catalog.dart';

/// A service whose checks and file work are scripted. It never touches a disk,
/// a share sheet or a picker.
class FakeBackup extends BackupService {
  FakeBackup({
    required super.store,
    this.picked,
    this.preview = const BackupPreview(
      path: 'x.mkh',
      mugs: 12,
      owned: 9,
      photos: 3,
    ),
    this.inspectError,
    this.applyError,
    this.exportError,
    this.sent = true,
  }) : super(
         documents: () async => Directory.systemTemp,
         temp: () async => Directory.systemTemp,
       );

  final File? picked;
  final BackupPreview preview;
  final Object? inspectError;
  final Object? applyError;
  final Object? exportError;
  final bool sent;
  int picks = 0;
  int inspects = 0;
  int applies = 0;
  int exports = 0;

  @override
  Future<File?> Function() get pickFile => () async {
    picks++;
    return picked;
  };

  @override
  Future<bool> exportAndShare() async {
    exports++;
    if (exportError != null) throw exportError!;
    return sent;
  }

  @override
  Future<BackupPreview> inspect(File file) async {
    inspects++;
    if (inspectError != null) throw inspectError!;
    return preview;
  }

  @override
  Future<SetAsideCollection> apply(BackupPreview preview) async {
    applies++;
    if (applyError != null) throw applyError!;
    return SetAsideCollection(
      File('replaced'),
      store.value,
      DateTime(2026, 12, 22),
      until: DateTime(2027, 1, 21),
    );
  }
}

Future<(CollectionStore, FakeBackup)> pumpSettings(
  WidgetTester tester, {
  File? picked = const _Path('x.mkh'),
  Object? inspectError,
  Object? applyError,
  Object? exportError,
  bool sent = true,
  bool readOnly = false,
}) async {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final entries = {
    'a': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
    'b': CollectionEntry(mark: Mark.wishlist, added: DateTime(2026)),
  };
  final store = readOnly ? _ReadOnlyStore() : fakeCollection(entries: entries);
  final backup = FakeBackup(
    store: store,
    picked: picked,
    inspectError: inspectError,
    applyError: applyError,
    exportError: exportError,
    sent: sent,
  );
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
      backup: backup,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushNamed(AppRoutes.safe);
  await tester.pumpAndSettle();
  return (store, backup);
}

/// A session that could not read the collection.
class _ReadOnlyStore extends CollectionStore {
  _ReadOnlyStore()
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      ) {
    value = const CollectionState(loaded: true);
    addTearDown(dispose);
  }

  @override
  bool get readOnly => true;
}

/// A file that only has a path: the fake service never opens it.
class _Path implements File {
  const _Path(this.path);

  @override
  final String path;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('a session that cannot save says so before the file picker', (
    tester,
  ) async {
    final (_, backup) = await pumpSettings(tester, readOnly: true);

    await tester.tap(find.text(Strings.importTitle));
    await tester.pumpAndSettle();

    expect(backup.picks, 0);
    expect(find.text(Strings.importConfirmTitle), findsNothing);
    // On the page's restore notice and on the sticky note.
    expect(find.text(Strings.collectionReadOnly), findsNWidgets(2));
    await tester.pump(const Duration(seconds: 10));
  });

  group('Export my collection', () {
    testWidgets('writes the backup and shares it', (tester) async {
      final (_, backup) = await pumpSettings(tester);

      await tester.tap(find.text(Strings.copyNow));
      await tester.pump();

      expect(backup.exports, 1);
      expect(find.text(Strings.exportFailed), findsNothing);
      await tester.pump();
      expect(find.text(Strings.copyMade), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a closed share sheet is not called a copy', (tester) async {
      await pumpSettings(tester, sent: false);

      await tester.tap(find.text(Strings.copyNow));
      await tester.pump();
      await tester.pump();

      expect(find.text(Strings.copyNotSent), findsOneWidget);
      expect(find.text(Strings.copyMade), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('says so when the file cannot be made', (tester) async {
      final (_, backup) = await pumpSettings(
        tester,
        exportError: const FileSystemException('disk full'),
      );

      await tester.tap(find.text(Strings.copyNow));
      await tester.pump();
      await tester.pump();

      expect(backup.exports, 1);
      expect(find.text(Strings.exportFailed), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a service error with a reason shows that reason', (
      tester,
    ) async {
      await pumpSettings(
        tester,
        exportError: const BackupException(BackupProblem.unreadable),
      );
      await tester.tap(find.text(Strings.copyNow));
      await tester.pump();
      await tester.pump();
      expect(find.text(Strings.importUnreadable), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });
  });

  group('Import a backup', () {
    testWidgets('asks first, with the counts, and Cancel changes nothing', (
      tester,
    ) async {
      final (store, backup) = await pumpSettings(tester);
      final before = store.value;

      await tester.tap(find.text(Strings.importTitle));
      await tester.pumpAndSettle();

      expect(find.text(Strings.importConfirmTitle), findsOneWidget);
      // A sticky note with two kit buttons, not a Material dialog.
      expect(find.byType(PencilNoteDialog), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(PencilButton), findsAtLeastNWidgets(2));
      expect(find.text(Strings.importConfirmBody), findsOneWidget);
      expect(find.text(Strings.importFileHas(9, 0, 3)), findsOneWidget);
      expect(find.text(Strings.importYouHave(1, 1)), findsOneWidget);
      expectAnswers(
        tester,
        red: Strings.importCancel,
        white: Strings.importReplace,
        no: Strings.importCancel,
      );
      // Nothing is replaced while the dialog is up.
      expect(backup.applies, 0);

      await tester.tap(find.text(Strings.importCancel));
      await tester.pumpAndSettle();

      expect(find.text(Strings.importConfirmTitle), findsNothing);
      expect(backup.applies, 0);
      expect(store.value, same(before));
    });

    testWidgets('Back and a tap outside do not replace anything', (
      tester,
    ) async {
      final (store, backup) = await pumpSettings(tester);
      final before = store.value;

      await tester.tap(find.text(Strings.importTitle));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text(Strings.importConfirmTitle), findsNothing);
      expect(backup.applies, 0);
      expect(store.value, same(before));

      // A tap outside is a Cancel too.
      await tester.tap(find.text(Strings.importTitle));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(find.text(Strings.importConfirmTitle), findsNothing);
      expect(backup.applies, 0);
      expect(store.value, same(before));
    });

    testWidgets('Replace restores and says what came back', (tester) async {
      final (_, backup) = await pumpSettings(tester);

      await tester.tap(find.text(Strings.importTitle));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.importReplace));
      await tester.pumpAndSettle();

      expect(backup.applies, 1);
      expect(find.text(Strings.importConfirmTitle), findsNothing);
      expect(find.text(Strings.importDone(9, 3)), findsOneWidget);
      expect(
        find.text(Strings.importUndoKept(DateTime(2027, 1, 21))),
        findsOneWidget,
      );
      // It has no clock: a slow reader finds it as it was.
      await tester.pump(const Duration(minutes: 10));
      expect(find.text(Strings.undo), findsOneWidget);
      await tester.tap(find.text(Strings.importKeep));
      await tester.pumpAndSettle();
      expect(find.text(Strings.importDoneTitle), findsNothing);
    });

    testWidgets('closing the file picker does nothing', (tester) async {
      final (_, backup) = await pumpSettings(tester, picked: null);

      await tester.tap(find.text(Strings.importTitle));
      await tester.pumpAndSettle();

      expect(backup.picks, 1);
      expect(backup.inspects, 0);
      expect(find.text(Strings.importConfirmTitle), findsNothing);
    });

    for (final problem in BackupProblem.values) {
      testWidgets('a $problem file shows a message and no dialog', (
        tester,
      ) async {
        final (_, backup) = await pumpSettings(
          tester,
          inspectError: BackupException(problem),
        );

        await tester.tap(find.text(Strings.importTitle));
        await tester.pump();
        await tester.pump();

        final message = switch (problem) {
          BackupProblem.notAPack => Strings.importNotAPack,
          BackupProblem.noCollection => Strings.importNoCollection,
          BackupProblem.badCollection => Strings.importBadCollection,
          BackupProblem.newerVersion => Strings.importNewer,
          BackupProblem.unreadable => Strings.importUnreadable,
          BackupProblem.notReplaced => Strings.importFailed,
          BackupProblem.phoneFull => Strings.phoneFull,
        };
        expect(find.text(message), findsOneWidget);
        expect(find.text(Strings.importConfirmTitle), findsNothing);
        expect(backup.applies, 0);
        await tester.pump(const Duration(seconds: 6));
      });
    }

    testWidgets('a restore that fails says the collection is unchanged', (
      tester,
    ) async {
      final (_, backup) = await pumpSettings(
        tester,
        applyError: StateError('boom'),
      );

      await tester.tap(find.text(Strings.importTitle));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.importReplace));
      await tester.pumpAndSettle();

      expect(backup.applies, 1);
      expect(find.text(Strings.importFailed), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a problem found while restoring shows its message', (
      tester,
    ) async {
      await pumpSettings(
        tester,
        applyError: const BackupException(BackupProblem.newerVersion),
      );

      await tester.tap(find.text(Strings.importTitle));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.importReplace));
      await tester.pumpAndSettle();

      expect(find.text(Strings.importNewer), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });
  });

  group('with the real service on real files', () {
    late Directory root;

    setUp(() => root = Directory.systemTemp.createTempSync('backup_ui'));
    tearDown(() => root.deleteSync(recursive: true));

    testWidgets('Cancel leaves the collection and the photos alone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final photos = Directory('${root.path}/documents/photos')
        ..createSync(recursive: true);
      File('${photos.path}/mine.png').writeAsBytesSync([1, 2, 3]);
      final backupFile = File('${root.path}/in.mkh');
      await tester.runAsync(
        () =>
            (PackWriter()
                  ..addBytes(
                    'collection.json',
                    utf8.encode(jsonEncode({'schema': 1, 'entries': {}})),
                  )
                  ..addBytes('photos/theirs.png', [9]))
                .writeTo(backupFile),
      );

      final store = fakeCollection(
        entries: {
          'a': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
        },
      );
      final discarded = <String>[];
      final service = BackupService(
        store: store,
        documents: () async => Directory('${root.path}/documents'),
        temp: () async => Directory('${root.path}/temp'),
        pickFile: () async => backupFile,
        discardPicked: (file) async => discarded.add(file.path),
      );
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store,
          backup: service,
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed(AppRoutes.safe);
      await tester.pumpAndSettle();

      await tester.tap(find.text(Strings.importTitle));
      // The file is checked in an isolate, which needs real time: poll until
      // the dialog is up.
      final clock = Stopwatch()..start();
      while (find.text(Strings.importConfirmTitle).evaluate().isEmpty &&
          clock.elapsed < const Duration(seconds: 20)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text(Strings.importConfirmTitle), findsOneWidget);
      expect(find.text(Strings.importFileHas(0, 0, 1)), findsOneWidget);

      await tester.tap(find.text(Strings.importCancel));
      await tester.pumpAndSettle();

      expect(discarded, [backupFile.path]);
      expect(store.value.entries.keys, ['a']);
      expect(photos.listSync().map((e) => e.uri.pathSegments.last), [
        'mine.png',
      ]);
      expect(
        Directory('${root.path}/documents/photos.import').existsSync(),
        isFalse,
      );
    });
  });
}
