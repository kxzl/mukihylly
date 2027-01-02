import 'dart:async';
import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_platform.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/folder_copy.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';
import 'package:mukihylly/ui/backup_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/settings/backup_actions.dart';
import 'package:mukihylly/ui/widgets/backup_reminder.dart';
import 'package:mukihylly/ui/widgets/toggle_mark.dart';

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
    this.late,
  }) : super(
         documents: () async => Directory.systemTemp,
         temp: () async => Directory.systemTemp,
       );

  final File? picked;
  final BackupPreview preview;
  Object? inspectError;
  final Object? applyError;
  final Object? exportError;
  final bool sent;

  /// What waits from before this start of the app; taken once.
  LatePick? late;
  int saves = 0;
  Object? saveError;

  /// When set, writing the copy is slow.
  Completer<bool>? saving;
  int picks = 0;

  /// When set, the picked file is slow to arrive.
  Completer<File?>? fetch;

  @override
  Future<LatePick?> Function() get takeLate => () async {
    final pick = late;
    late = null;
    return pick;
  };

  @override
  Future<bool> exportAndSave() async {
    saves++;
    if (saveError != null) throw saveError!;
    return await saving?.future ?? true;
  }

  /// When set, bringing kept mugs back is slow.
  Completer<void>? restoring;

  @override
  Future<void> restoreSetAside(SetAsideCollection aside) =>
      restoring?.future ?? super.restoreSetAside(aside);

  /// When set, the check of the file is slow.
  Completer<void>? check;

  /// The files that were removed from the cache.
  final discarded = <String>[];

  @override
  Future<void> Function(File) get discardPicked =>
      (file) async => discarded.add(file.path);

  int inspects = 0;
  int applies = 0;
  int exports = 0;

  @override
  Future<File?> Function() get pickFile => () async {
    picks++;
    final slow = fetch;
    if (slow == null) return picked;
    fetchingCopy.value = true;
    try {
      return await slow.future;
    } finally {
      fetchingCopy.value = false;
    }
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
    await check?.future;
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
  bool onPhone = false,
  BackupPreview? preview,
  bool running = false,
  Map<String, CollectionEntry>? mugs,
}) async {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final entries =
      mugs ??
      {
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
    preview:
        preview ??
        const BackupPreview(path: 'x.mkh', mugs: 12, owned: 9, photos: 3),
  );
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
      backup: backup,
      // "Save on this phone" shows where folder copy works.
      autoCopy: running
          ? _RunningCopy(backup: backup, status: BackupStatus())
          : onPhone
          ? AutoCopyService(
              backup: backup,
              status: BackupStatus(),
              platform: const ChannelFolderCopy(),
            )
          : null,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushNamed(AppRoutes.safe);
  await tester.pumpAndSettle();
  return (store, backup);
}

/// An automatic copy that is being written.
class _RunningCopy extends AutoCopyService {
  _RunningCopy({required super.backup, required super.status})
    : super(platform: const ChannelFolderCopy());

  @override
  bool get running => true;

  @override
  Future<void> copyIfDue() async {}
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

/// The app started anew with [late] waiting. It stays on My mugs.
Future<(FakeBackup, BackupStatus)> pumpLate(
  WidgetTester tester,
  LatePick? late, {
  Object? inspectError,
  bool busy = false,
}) async {
  final backup = FakeBackup(
    store: fakeCollection(
      entries: {'a': CollectionEntry(mark: Mark.owned, added: DateTime(2026))},
    ),
    inspectError: inspectError,
    late: late,
  );
  backup.busy = busy;
  final status = BackupStatus();
  addTearDown(status.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: backup.store,
      backup: backup,
      backupStatus: status,
      autoCopy: AutoCopyService(backup: backup, status: status),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  return (backup, status);
}

/// Mug b is removed on My mugs, with its Undo slip up.
Future<void> _removeB(WidgetTester tester) async {
  removeMark(
    tester.element(find.byType(BackupReminderHost, skipOffstage: false)),
    'b',
  );
  await tester.pump(const Duration(seconds: 1));
  expect(find.text(Strings.undo), findsOneWidget);
}

Future<bool> _bringBack(WidgetTester tester, CollectionStore store) =>
    bringBack(
      tester.element(find.byType(PencilButton).first),
      SetAsideCollection(
        File('replaced'),
        store.value,
        DateTime(2026, 12, 22),
        until: DateTime(2027, 1, 21),
      ),
      done: Strings.undoRestoreDone,
    );

void main() {
  group('Android closed the app while a system screen was open', () {
    testWidgets('a file picked then asks the usual question first', (
      tester,
    ) async {
      final (backup, _) = await pumpLate(
        tester,
        LateOpen(() async => const _Path('late.mkh')),
      );
      expect(backup.picks, 0, reason: 'the file was chosen already');
      expect(backup.inspects, 1);
      expect(backup.applies, 0);
      expect(find.text(Strings.importConfirmTitle), findsOneWidget);
      expectAnswers(
        tester,
        red: Strings.importCancel,
        white: Strings.importReplace,
        no: Strings.importCancel,
      );
      await tester.tap(find.text(Strings.importReplace));
      await tester.pumpAndSettle();
      expect(backup.applies, 1);
      expect(find.text(Strings.importDone(9, 3)), findsOneWidget);
      await tester.tap(find.text(Strings.importKeep));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Cancel brings nothing back, and it is not asked again', (
      tester,
    ) async {
      final (backup, _) = await pumpLate(
        tester,
        LateOpen(() async => const _Path('late.mkh')),
      );
      await tester.tap(find.text(Strings.importCancel));
      await tester.pumpAndSettle();
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(Strings.importConfirmTitle), findsNothing);
      expect(backup.applies, 0);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a file that comes only when the app is back is not missed', (
      tester,
    ) async {
      final (backup, _) = await pumpLate(tester, null);
      expect(find.text(Strings.importConfirmTitle), findsNothing);
      backup.late = LateOpen(() async => const _Path('late.mkh'));
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(Strings.importConfirmTitle), findsOneWidget);
      expect(backup.applies, 0);
      await tester.pumpWidget(const SizedBox());
    });

    for (final (name, open, error, message) in [
      (
        'cannot be fetched',
        () async => throw const FileSystemException('gone'),
        null,
        () => Strings.importUnreadable,
      ),
      (
        'does not fit on the phone',
        () async => throw PlatformException(code: 'full'),
        null,
        () => Strings.phoneFull,
      ),
      (
        'is cut off',
        () async => const _Path('late.mkh'),
        const BackupException(BackupProblem.damaged),
        () => Strings.importDamaged,
      ),
    ]) {
      testWidgets('a file that $name says so, with "Try again"', (
        tester,
      ) async {
        final (backup, _) = await pumpLate(
          tester,
          LateOpen(open),
          inspectError: error,
        );
        expect(find.text(message()), findsOneWidget);
        expect(backup.applies, 0);
        await tester.tap(find.text(Strings.scanRetry));
        await tester.pump();
        expect(backup.picks, 1, reason: 'the picker opens');
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('a file picked while another job runs waits for it', (
      tester,
    ) async {
      final (backup, _) = await pumpLate(
        tester,
        LateOpen(() async => const _Path('late.mkh')),
        busy: true,
      );
      await tester.pump(const Duration(seconds: 5));
      expect(backup.inspects, 0);
      backup.busy = false;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(backup.inspects, 1);
      expect(find.text(Strings.importConfirmTitle), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a copy that was saved is told and remembered', (tester) async {
      final (_, status) = await pumpLate(tester, const LateSave(done: true));
      expect(find.text(Strings.copySaved), findsOneWidget);
      expect(status.lastBackupAt, isNotNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a copy that was not saved says so, with "Try again"', (
      tester,
    ) async {
      final (backup, status) = await pumpLate(
        tester,
        const LateSave(done: false),
      );
      expect(find.text(Strings.exportFailed), findsOneWidget);
      expect(status.lastBackupAt, isNull);
      await tester.tap(find.text(Strings.scanRetry));
      await tester.pump();
      expect(backup.saves, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a replaced copy that may be damaged says so', (tester) async {
      final (backup, status) = await pumpLate(
        tester,
        const LateSave(done: false, damaged: true),
      );
      expect(find.text(Strings.saveDamaged), findsOneWidget);
      expect(find.text(Strings.exportFailed), findsNothing);
      expect(status.lastBackupAt, isNull);
      await tester.tap(find.text(Strings.scanRetry));
      await tester.pump();
      expect(backup.saves, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a folder for the automatic copy is used; what went wrong is '
        'told', (tester) async {
      final (_, status) = await pumpLate(
        tester,
        const LateFolder(PickedFolder('content://tree/x', 'Copies')),
      );
      expect(status.folder, 'content://tree/x');
      // The folder of this test takes nothing.
      expect(find.text(Strings.copySaved), findsNothing);
      expect(find.text(Strings.copyProblemLost), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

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
    testWidgets('a copy that works takes the old "could not be made" back', (
      tester,
    ) async {
      final (_, backup) = await pumpSettings(tester, onPhone: true);
      removeMark(
        tester.element(find.byType(BackupReminderHost, skipOffstage: false)),
        'b',
      );
      await tester.pump(const Duration(seconds: 1));
      backup.saveError = PlatformException(code: 'failed');
      await tester.tap(find.text(Strings.copyOnPhone));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining(Strings.exportFailed), findsOneWidget);

      backup.saveError = null;
      await tester.tap(find.text(Strings.copyOnPhone));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.textContaining(Strings.copySaved), findsOneWidget);
      expect(find.textContaining(Strings.exportFailed), findsNothing);
      await tester.pump(const Duration(seconds: 15));
    });

    testWidgets('an automatic copy that works takes its old problem back', (
      tester,
    ) async {
      await pumpSettings(tester);
      final context = tester.element(find.byType(PencilButton).first);
      removeMark(
        tester.element(find.byType(BackupReminderHost, skipOffstage: false)),
        'b',
      );
      await tester.pump(const Duration(seconds: 1));
      tellPickFailed(context);
      BackupScope.statusOf(context)
          .noteCopyTried(problem: CopyProblem.failed);
      tellCopy(context, written: false);
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.textContaining(copyProblemText(CopyProblem.failed)),
        findsWidgets,
      );
      BackupScope.statusOf(context).noteCopyTried();

      tellCopy(context, written: true);
      await tester.pump(const Duration(seconds: 1));

      expect(find.textContaining(Strings.copySaved), findsOneWidget);
      for (final problem in CopyProblem.values) {
        expect(find.textContaining(copyProblemText(problem)), findsNothing);
      }
      await tester.pump(const Duration(seconds: 15));
    });

    for (final (end, message) in [
      ('works', () => Strings.undoRestoreDone),
      ('fails', () => Strings.restoreAsideFailed),
    ]) {
      testWidgets('the page cannot be left during a restore; that it $end is '
          'told, and no dead Undo stays', (tester) async {
        final (store, backup) = await pumpSettings(tester);
        final restoring = backup.restoring = Completer<void>();
        await _removeB(tester);
        final back = _bringBack(tester, store);
        await tester.pump();
        // Nothing can be undone while the mugs are being swapped.
        expect(find.text(Strings.undo), findsNothing);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(Strings.importWorking), findsOneWidget);
        end == 'works'
            ? restoring.complete()
            : restoring.completeError(const FileSystemException('no'));
        await tester.pumpAndSettle();

        expect(await back, end == 'works');
        expect(find.text(Strings.importWorking), findsNothing);
        expect(find.text(Strings.importTitle), findsOneWidget);
        expect(find.textContaining(message()), findsOneWidget);
        // Gone after it worked; still on offer after it did not.
        expect(
          find.text(Strings.undo),
          end == 'works' ? findsNothing : findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 15));
      });
    }

    testWidgets('a restore that works takes back that one failed', (
      tester,
    ) async {
      final (store, backup) = await pumpSettings(tester);
      await _removeB(tester);
      for (final error in const [
        FileSystemException('no'),
        FileSystemException('full', '', OSError('full', 28)),
      ]) {
        backup.restoring = Completer<void>()..future.ignore();
        final back = _bringBack(tester, store);
        backup.restoring!.completeError(error);
        await tester.pumpAndSettle();
        expect(await back, isFalse);
      }
      expect(find.textContaining(Strings.phoneFull), findsOneWidget);

      backup.restoring = Completer<void>()..complete();
      final back = _bringBack(tester, store);
      await tester.pumpAndSettle();
      expect(await back, isTrue);
      expect(find.text(Strings.undoRestoreDone), findsOneWidget);
      expect(find.textContaining(Strings.phoneFull), findsNothing);
      expect(find.textContaining(Strings.restoreAsideFailed), findsNothing);
      await tester.pump(const Duration(seconds: 15));
    });

    for (final undo in [true, false]) {
      testWidgets('a damaged file, then a good one: the first is not told any '
          'more, Undo slip $undo', (tester) async {
        final (_, backup) = await pumpSettings(
          tester,
          inspectError: const BackupException(BackupProblem.damaged),
        );
        if (undo) await _removeB(tester);
        await tester.tap(find.text(Strings.importTitle));
        await tester.pumpAndSettle();
        expect(find.textContaining(Strings.importDamaged), findsOneWidget);

        backup.inspectError = null;
        await tester.tap(find.text(Strings.importTitle));
        await tester.pumpAndSettle();
        await tester.tap(find.text(Strings.importReplace));
        await tester.pumpAndSettle();
        expect(find.text(Strings.importDoneTitle), findsOneWidget);
        expect(find.textContaining(Strings.importDamaged), findsNothing);
        await tester.tap(find.text(Strings.importKeep));
        await tester.pumpAndSettle();
        expect(find.byType(StickyNoteToast), findsNothing);
      });
    }

    testWidgets('a copy that works does not take back that a restore found the '
        'phone full', (tester) async {
      final (store, backup) = await pumpSettings(tester, onPhone: true);
      await _removeB(tester);
      backup.restoring = Completer<void>()..future.ignore();
      final back = _bringBack(tester, store);
      backup.restoring!.completeError(
        const FileSystemException('full', '', OSError('full', 28)),
      );
      await tester.pumpAndSettle();
      expect(await back, isFalse);
      await tester.tap(find.text(Strings.copyOnPhone));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining(Strings.copySaved), findsOneWidget);
      expect(find.textContaining(Strings.phoneFull), findsOneWidget);
      await tester.pump(const Duration(seconds: 15));
    });

    testWidgets('a late save that failed does not take an Undo away', (
      tester,
    ) async {
      final store = fakeCollection(
        entries: {
          'a': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
          'b': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
        },
      );
      final late = Completer<LatePick?>();
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store,
          backup: _SlowLate(store, late),
        ),
      );
      await tester.pumpAndSettle();
      removeMark(tester.element(find.byType(BackupReminderHost)), 'b');
      await tester.pump(const Duration(seconds: 1));

      late.complete(const LateSave(done: false));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.textContaining(Strings.exportFailed), findsOneWidget);
      expect(find.text(Strings.undo), findsOneWidget);
      expect(find.text(Strings.scanRetry), findsNothing);
      expect(store.undoHolds.holds('b'), isTrue);
      await tester.pump(const Duration(seconds: 15));
    });

    testWidgets('bringing a copy back takes an Undo from before away', (
      tester,
    ) async {
      final (store, backup) = await pumpSettings(tester);
      removeMark(
        tester.element(find.byType(BackupReminderHost, skipOffstage: false)),
        'b',
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(Strings.undo), findsOneWidget);

      await tester.tap(find.text(Strings.importTitle));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.importReplace));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.importKeep));
      await tester.pumpAndSettle();

      expect(backup.applies, 1);
      expect(find.text(Strings.undo), findsNothing);
      expect(store.undoHolds.holds('b'), isFalse);
    });

    testWidgets('a pick dropped by leaving the page does not take an Undo away', (
      tester,
    ) async {
      final (store, backup) = await pumpSettings(tester);
      final fetch = backup.fetch = Completer<File?>();
      await tester.tap(find.text(Strings.importTitle));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      removeMark(tester.element(find.byType(BackupReminderHost)), 'b');
      await tester.pump(const Duration(seconds: 1));

      fetch.complete(const _Path('x.mkh'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.textContaining(Strings.importLeft), findsOneWidget);
      expect(find.text(Strings.undo), findsOneWidget);
      expect(find.text(Strings.scanRetry), findsNothing);
      expect(store.undoHolds.holds('b'), isTrue);
      await tester.pump(const Duration(seconds: 15));
    });

    for (final (end, message) in [
      ('saved', () => Strings.copySaved),
      ('failed', () => Strings.exportFailed),
    ]) {
      testWidgets('a save that ends "$end" does not take an Undo away', (
        tester,
      ) async {
        final (store, backup) = await pumpSettings(tester, onPhone: true);
        final saving = backup.saving = Completer<bool>();
        await tester.tap(find.text(Strings.copyOnPhone));
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        removeMark(tester.element(find.byType(BackupReminderHost)), 'b');
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(Strings.undo), findsOneWidget);

        end == 'saved'
            ? saving.complete(true)
            : saving.completeError(PlatformException(code: end));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        // Printed under the Undo slip, whose photo stays held.
        expect(find.textContaining(message()), findsOneWidget);
        expect(find.text(Strings.undo), findsOneWidget);
        expect(store.undoHolds.holds('b'), isTrue);
        await tester.pump(const Duration(seconds: 15));
      });
    }

    for (final (button, label) in [
      ('Save a copy now', () => Strings.copyNow),
      ('Bring a copy back', () => Strings.importTitle),
    ]) {
      testWidgets('"$button" while the own copy is saved says to wait', (
        tester,
      ) async {
        final (_, backup) = await pumpSettings(tester, onPhone: true);
        final saving = backup.saving = Completer<bool>();
        await tester.tap(find.text(Strings.copyOnPhone));
        await tester.pump();

        await tester.tap(find.text(label()));
        await tester.pump();

        expect(find.text(Strings.copyBusy), findsOneWidget);
        expect(backup.exports + backup.picks, 0);
        saving.complete(true);
        await tester.pump();
        await tester.pump(const Duration(seconds: 11));
      });
    }

    testWidgets('Undo while the own copy is saved says to wait, not "failed"', (
      tester,
    ) async {
      final (store, backup) = await pumpSettings(tester);
      backup.busy = true;
      final aside = SetAsideCollection(
        File('replaced'),
        store.value,
        DateTime(2026, 12, 22),
        until: DateTime(2027, 1, 21),
      );

      final back = await bringBack(
        tester.element(find.byType(PencilButton).first),
        aside,
        done: Strings.undoRestoreDone,
      );
      await tester.pump();

      expect(back, isFalse);
      expect(find.text(Strings.copyBusy), findsOneWidget);
      expect(find.text(Strings.restoreAsideFailed), findsNothing);
      await tester.pump(const Duration(seconds: 11));
    });

    testWidgets('a save that ends as a new page opens is not called failed', (
      tester,
    ) async {
      final (_, backup) = await pumpSettings(tester, onPhone: true);
      final saving = backup.saving = Completer<bool>();
      await tester.tap(find.text(Strings.copyOnPhone));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Pushed and not built yet when the save ends.
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed(AppRoutes.safe);
      saving.complete(true);
      await tester.pumpAndSettle();

      expect(find.text(Strings.exportFailed), findsNothing);
      expect(find.text(Strings.copySaved), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 11));
    });

    testWidgets('a late save covers nothing marked while it was waited for', (
      tester,
    ) async {
      final store = fakeCollection(
        entries: {'a': CollectionEntry(mark: Mark.owned, added: DateTime(2026))},
      );
      final status = BackupStatus();
      addTearDown(status.dispose);
      final late = Completer<LatePick?>();
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store,
          backup: _SlowLate(store, late),
          backupStatus: status,
        ),
      );
      await tester.pumpAndSettle();
      store.mark('b', Mark.owned);
      expect(status.unsaved, 1);

      late.complete(const LateSave(done: true));
      await tester.pump();
      await tester.pump(const Duration(seconds: 15));

      expect(status.unsaved, 1);
      expect(status.lastFileAt, isNotNull);
    });

    for (final (end, message) in [
      ('damaged', () => Strings.saveDamaged),
      ('failed', () => Strings.exportFailed),
      ('saved', () => Strings.copySaved),
    ]) {
      testWidgets('a save that ends "$end" after the page was left says so', (
        tester,
      ) async {
        final (_, backup) = await pumpSettings(tester, onPhone: true);
        final saving = backup.saving = Completer<bool>();

        await tester.tap(find.text(Strings.copyOnPhone));
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(message()), findsNothing);

        end == 'saved'
            ? saving.complete(true)
            : saving.completeError(PlatformException(code: end));
        await tester.pumpAndSettle();

        expect(find.text(message()), findsOneWidget);
        expect(backup.busy, isFalse);
        await tester.pump(const Duration(seconds: 11));
      });
    }

    for (final (button, label) in [
      ('Save a copy now', () => Strings.copyNow),
      ('Save on this phone', () => Strings.copyOnPhone),
    ]) {
      testWidgets('"$button" during an automatic copy says to wait', (
        tester,
      ) async {
        final (_, backup) = await pumpSettings(tester, running: true);
        backup.busy = true;

        await tester.tap(find.text(label()));
        await tester.pump();

        expect(find.text(Strings.copyBusy), findsOneWidget);
        expect(backup.exports + backup.saves, 0);
        await tester.pump(const Duration(seconds: 11));
      });
    }

    for (final (code, message) in [
      ('damaged', () => Strings.saveDamaged),
      ('failed', () => Strings.exportFailed),
    ]) {
      testWidgets('"Save on this phone" that ends "$code" says so', (
        tester,
      ) async {
        final (_, backup) = await pumpSettings(tester, onPhone: true);
        backup.saveError = PlatformException(code: code);

        await tester.tap(find.text(Strings.copyOnPhone));
        await tester.pumpAndSettle();

        expect(backup.saves, 1);
        expect(find.text(message()), findsOneWidget);
        expect(find.text(Strings.copySaved), findsNothing);
        expect(backup.busy, isFalse);
        await tester.pump(const Duration(seconds: 11));
      });
    }

    testWidgets('a question over the working note stays open, and the note '
        'goes with its result', (tester) async {
      final (store, backup) = await pumpSettings(tester);
      final restoring = backup.restoring = Completer<void>();
      bool? back;
      unawaited(_bringBack(tester, store).then((b) => back = b));
      await tester.pump(const Duration(seconds: 1));
      unawaited(
        showPencilDialog<void>(
          tester.element(find.byType(PencilButton).first),
          builder: (_) => const PencilNoteDialog(title: 'On top'),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      restoring.completeError(const FileSystemException('no'));
      await tester.pumpAndSettle();

      expect(find.text('On top'), findsOneWidget);
      expect(find.text(Strings.importWorking), findsNothing);
      expect(back, isFalse);
      expect(
        find.textContaining(Strings.restoreAsideFailed),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 15));
    });

    for (final late in [false, true]) {
      testWidgets('that a copy may be damaged stays when another works'
          '${late ? ', told after a restart' : ''}', (tester) async {
        final (_, backup) = await pumpSettings(tester, onPhone: true);
        await _removeB(tester);
        final context = tester.element(find.byType(PencilButton).first);
        if (late) {
          backup.late = const LateSave(done: false, damaged: true);
          await finishLatePick(context);
        } else {
          backup.saveError = PlatformException(code: 'damaged');
          await exportBackup(context, onPhone: true);
        }
        await tester.pump(const Duration(seconds: 1));
        expect(find.textContaining(Strings.saveDamaged), findsOneWidget);

        await exportBackup(context);
        await tester.pump(const Duration(seconds: 1));

        expect(backup.exports, 1);
        expect(find.textContaining(Strings.saveDamaged), findsOneWidget);
        await tester.pump(const Duration(seconds: 15));
      });
    }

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

  group('a copy that cannot be made', () {
    for (final (button, label) in [
      ('Save a copy now', () => Strings.copyNow),
      ('Save on this phone', () => Strings.copyOnPhone),
    ]) {
      for (final (name, code, message) in [
        ('on a full phone', 28, () => Strings.phoneFull),
        ('for another file error', 13, () => Strings.exportFailed),
      ]) {
        testWidgets('"$button" $name says so', (tester) async {
          tester.view.physicalSize = const Size(800, 4000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final store = fakeCollection(
            entries: {
              'a': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
            },
          );
          final status = BackupStatus()..noteFileMade();
          addTearDown(status.dispose);
          final before = status.lastBackupAt;
          // The real service, with a temp folder that cannot be had.
          final service = BackupService(
            store: store,
            documents: () async => Directory.systemTemp,
            temp: () async =>
                throw FileSystemException('temp', null, OSError('error', code)),
            takeLate: () async => null,
            status: status,
          );
          await tester.pumpWidget(
            MukihyllyApp(
              repository: fakeRepository(catalog: sampleCatalog()),
              collection: store,
              backup: service,
              backupStatus: status,
              // "Save on this phone" shows where folder copy works.
              autoCopy: AutoCopyService(
                backup: service,
                status: status,
                platform: const ChannelFolderCopy(),
              ),
            ),
          );
          tester
              .state<NavigatorState>(find.byType(Navigator))
              .pushNamed(AppRoutes.safe);
          await tester.pumpAndSettle();

          await tester.tap(find.text(label()));
          await tester.pump();
          await tester.pump();

          expect(find.text(message()), findsOneWidget);
          expect(find.text(Strings.importUnreadable), findsNothing);
          expect(status.lastBackupAt, before);
          expect(service.busy, isFalse);
          await tester.pump(const Duration(seconds: 6));
        });
      }
    }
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

    for (final (here, mugs) in [
      ('no mugs', <String, CollectionEntry>{}),
      ('mugs', null),
    ]) {
      testWidgets('a copy of only wishlist mugs, onto a phone with $here, '
          'names them', (tester) async {
        await pumpSettings(
          tester,
          mugs: mugs,
          preview: const BackupPreview(
            path: 'x.mkh',
            mugs: 5,
            owned: 0,
            wanted: 5,
            photos: 0,
          ),
        );

        await tester.tap(find.text(Strings.importTitle));
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(
            mugs == null ? Strings.importReplace : Strings.switchBackYes,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining(
            'Your mugs are back: ${Strings.mugsHeld(0, 5)}',
          ),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 30));
      });
    }

    testWidgets('a slow file is told about, and a second tap says to wait', (
      tester,
    ) async {
      final (_, backup) = await pumpSettings(tester);
      backup.fetch = Completer<File?>();

      await tester.tap(find.text(Strings.importTitle));
      await tester.pump();
      await tester.pump(const Duration(seconds: 30));
      expect(find.text(Strings.fetchingCopy), findsOneWidget);

      await tester.tap(find.text(Strings.importTitle));
      await tester.pumpAndSettle();
      expect(find.text(Strings.fetchingCopyWait), findsOneWidget);
      expect(backup.picks, 1);

      backup.fetch!.complete(const _Path('x.mkh'));
      await tester.pumpAndSettle();
      expect(find.text(Strings.fetchingCopy), findsNothing);
      expect(find.text(Strings.fetchingCopyWait), findsNothing);
      expect(find.text(Strings.importConfirmTitle), findsOneWidget);
    });

    testWidgets(
      'a file that never arrives is given up, and copies work again',
      (tester) async {
        final (_, backup) = await pumpSettings(tester);
        backup.fetch = Completer<File?>();

        await tester.tap(find.text(Strings.importTitle));
        await tester.pump();
        backup.fetch!.completeError(PlatformException(code: 'stalled'));
        await tester.pumpAndSettle();

        expect(find.text(Strings.fetchStalled), findsOneWidget);
        expect(find.text(Strings.fetchingCopy), findsNothing);
        expect(backup.busy, isFalse);
        await tester.pump(const Duration(seconds: 11));
      },
    );

    testWidgets('a phone with no room for the file says it is full', (
      tester,
    ) async {
      final (store, backup) = await pumpSettings(tester);
      final before = store.value;
      backup.fetch = Completer<File?>();

      await tester.tap(find.text(Strings.importTitle));
      await tester.pump();
      backup.fetch!.completeError(PlatformException(code: 'full'));
      await tester.pumpAndSettle();

      expect(find.text(Strings.phoneFull), findsOneWidget);
      expect(find.text(Strings.importUnreadable), findsNothing);
      expect(find.text(Strings.scanRetry), findsNothing);
      expect(backup.inspects, 0);
      expect(backup.busy, isFalse);
      expect(store.value, before);
      await tester.pump(const Duration(seconds: 11));
    });

    for (final slow in ['fetch', 'check']) {
      testWidgets('leaving the page during a slow $slow says so', (
        tester,
      ) async {
        final (store, backup) = await pumpSettings(tester);
        final before = store.value;
        final fetch = Completer<File?>();
        final check = Completer<void>();
        if (slow == 'fetch') backup.fetch = fetch;
        if (slow == 'check') backup.check = check;

        await tester.tap(find.text(Strings.importTitle));
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(Strings.importLeft), findsNothing);

        slow == 'fetch'
            ? fetch.complete(const _Path('x.mkh'))
            : check.complete();
        await tester.pumpAndSettle();

        expect(find.text(Strings.importLeft), findsOneWidget);
        expect(find.text(Strings.importConfirmTitle), findsNothing);
        expect(backup.applies, 0);
        expect(store.value, same(before));
        expect(backup.discarded, ['x.mkh']);
        expect(backup.busy, isFalse);

        backup.fetch = null;
        backup.check = null;
        await tester.tap(find.text(Strings.scanRetry));
        await tester.pumpAndSettle();
        expect(backup.picks, 2);
        expect(find.text(Strings.importConfirmTitle), findsOneWidget);
      });
    }

    testWidgets('a picker closed after the page was left says nothing', (
      tester,
    ) async {
      final (_, backup) = await pumpSettings(tester);
      backup.fetch = Completer<File?>();

      await tester.tap(find.text(Strings.importTitle));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      backup.fetch!.complete(null);
      await tester.pumpAndSettle();

      expect(find.text(Strings.importLeft), findsNothing);
      expect(backup.busy, isFalse);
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
          BackupProblem.damaged => Strings.importDamaged,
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

/// What waits from before this start arrives when [late] completes.
class _SlowLate extends BackupService {
  _SlowLate(CollectionStore store, Completer<LatePick?> late)
    : super(
        store: store,
        documents: () async => Directory.systemTemp,
        temp: () async => Directory.systemTemp,
        takeLate: () => late.future,
      );
}
