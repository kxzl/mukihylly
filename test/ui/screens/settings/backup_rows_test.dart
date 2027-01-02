import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_platform.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_size.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/folder_copy.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/settings/backup_rows.dart';
import 'package:mukihylly/ui/widgets/backup_reminder.dart';

import '../../../helpers/fake_catalog.dart';

/// A backup service that only counts: no disk, no share sheet.
class CountingBackup extends BackupService {
  CountingBackup({required super.store, super.status})
    : super(
        documents: () async => Directory.systemTemp,
        temp: () async => Directory.systemTemp,
      );

  int exports = 0;
  int saves = 0;

  /// What the "save as" screen answers.
  bool saved = true;

  @override
  Future<bool> exportAndSave() async {
    saves++;
    return saved;
  }

  @override
  Future<bool> exportAndShare() async {
    exports++;
    status?.noteFileMade();
    return true;
  }
}

class _Picker extends FolderCopyPlatform {
  const _Picker();

  @override
  bool get supported => true;

  @override
  Future<PickedFolder?> pickFolder() async => null;

  @override
  Future<bool> stillAllowed(String uri) async => true;

  @override
  Future<List<String>> list(String uri) async => const [];

  @override
  Future<void> write(String uri, String name, String path) async {}

  @override
  Future<void> delete(String uri, String name) async {}

  @override
  Future<void> release(String uri) async {}
}

/// An automatic copy that does not touch a disk: picking a folder sets it and
/// a copy sets the date, or sets [fail].
class StubCopy extends AutoCopyService {
  StubCopy({required super.backup, required super.status})
    : super(platform: const _Picker());

  int chooses = 0;
  int copies = 0;
  int offs = 0;
  CopyProblem? fail;

  /// The picker is cancelled.
  bool cancel = false;

  /// The folder picker does not work.
  bool pickFails = false;

  /// The copy is skipped: another one or an export runs.
  bool skip = false;

  @override
  Future<bool?> choose() async {
    chooses++;
    if (cancel) return null;
    if (pickFails) throw const FolderCopyException(CopyProblem.failed);
    status.setFolder('content://tree/x', 'Mukihylly copies');
    return _copy();
  }

  @override
  Future<bool> copyNow() async {
    copies++;
    return _copy();
  }

  bool _copy() {
    if (skip) return false;
    status.noteCopyTried(problem: fail);
    return fail == null;
  }

  @override
  Future<void> turnOff() async {
    offs++;
    status.clearFolder();
  }
}

class Rig {
  Rig(this.store, this.status, this.backup, this.copy);

  final CollectionStore store;
  final BackupStatus status;
  final CountingBackup backup;
  final StubCopy copy;
}

/// A collection that could not be read, in one of the ways Settings tells.
class _StateStore extends CollectionStore {
  _StateStore({this.unreadable = false, this.full = false, this.aside = false})
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      ) {
    value = const CollectionState(loaded: true);
    addTearDown(dispose);
  }

  final bool unreadable;
  final bool full;
  final bool aside;

  @override
  bool get readOnly => unreadable;

  @override
  bool get moveFailed => full;

  @override
  bool get keptBadFile => aside;
}

Future<Rig> pump(
  WidgetTester tester, {
  BackupStatus? status,
  BackupSize size = BackupSize.empty,
  bool supported = true,
  String route = AppRoutes.safe,
  Map<String, CollectionEntry>? entries,
  CollectionStore? collection,
}) async {
  tester.view.physicalSize = const Size(800, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store =
      collection ??
      fakeCollection(
        entries:
            entries ??
            {'a': CollectionEntry(mark: Mark.owned, added: DateTime(2026))},
      );
  final st = status ?? BackupStatus();
  final backup = CountingBackup(store: store, status: st);
  final copy = StubCopy(backup: backup, status: st);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
      backup: backup,
      backupStatus: st,
      autoCopy: supported ? copy : AutoCopyService(backup: backup, status: st),
      measureBackupSize: () async => size,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(route);
  await tester.pumpAndSettle();
  return Rig(store, st, backup, copy);
}

/// A status with a state file already read.
Future<BackupStatus> statusWith(WidgetTester tester, String json) async {
  final dir = Directory.systemTemp.createTempSync('rows');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File('${dir.path}/backup_state.json')..writeAsStringSync(json);
  final status = BackupStatus(file: file);
  await tester.runAsync(status.load);
  return status;
}

/// A chip of the reminder row (other rows have On and Off chips too).
Finder inRemindRow(String label) =>
    find.descendant(of: find.byType(RemindRow), matching: find.text(label));

void main() {
  tearDown(() => L10n.setLanguage('en'));

  group('Settings, Backup', () {
    testWidgets('a folder that cannot be picked is told once', (tester) async {
      final rig = await pump(tester);
      rig.copy.pickFails = true;

      await tester.tap(find.text(Strings.copyPick));
      await tester.pumpAndSettle();

      expect(find.text(Strings.copyProblemLost), findsOneWidget);
      expect(find.text(Strings.copyProblemFailed), findsNothing);
      expect(rig.status.problem, isNull);
      await tester.pump(const Duration(seconds: 11));
    });

    testWidgets('says who has the mugs, and who cannot help', (tester) async {
      await pump(tester);

      expect(find.text(Strings.backupStaysBody), findsOneWidget);
      expect(find.text(Strings.backupAndroidNote), findsOneWidget);
    });

    testWidgets('says the last copy: never, then its date', (tester) async {
      final rig = await pump(tester);
      expect(find.text(Strings.onlyOnPhone), findsOneWidget);
      expect(find.text(Strings.lastCopyNever), findsOneWidget);

      await tester.tap(find.widgetWithText(PencilButton, Strings.copyNow));
      await tester.pump();
      await tester.pump();

      expect(rig.backup.exports, 1);
      expect(find.text(Strings.onlyOnPhone), findsNothing);
      expect(
        find.text(Strings.lastCopyOn(rig.status.lastFileAt!)),
        findsOneWidget,
      );
      expect(find.text(Strings.changesSinceCopy), findsNothing);
      await tester.pump(const Duration(seconds: 6));

      rig.store.toggle('b', Mark.owned);
      await tester.pump();
      expect(find.text(Strings.changesSinceCopy), findsOneWidget);
    });

    testWidgets('the size row shows the size and no warning when small', (
      tester,
    ) async {
      await pump(
        tester,
        size: const BackupSize(bytes: 4200000, photos: 200, legacyPhotos: 0),
      );

      expect(find.text(Strings.sizeTitle), findsOneWidget);
      expect(find.text(Strings.sizeState('4.2 MB')), findsOneWidget);
      expect(find.text(Strings.sizeLarge), findsNothing);
    });

    testWidgets('over 20 MB it warns, and names old-format photos', (
      tester,
    ) async {
      await pump(
        tester,
        size: const BackupSize(bytes: 23000000, photos: 120, legacyPhotos: 5),
      );

      expect(find.text(Strings.sizeLarge), findsOneWidget);
      expect(
        find.textContaining(Strings.sizeLegacy(5)),
        findsOneWidget,
        reason: 'the old PNG photos are named',
      );
    });

    testWidgets('the reminder switch turns the reminders off and on', (
      tester,
    ) async {
      final rig = await pump(tester);
      expect(find.text(Strings.remindOnState), findsOneWidget);

      await tester.tap(inRemindRow(Strings.remindOff));
      await tester.pump();
      expect(rig.status.remindersOff, isTrue);
      expect(find.text(Strings.remindOffState), findsOneWidget);

      await tester.tap(inRemindRow(Strings.remindOn));
      await tester.pump();
      expect(rig.status.remindersOff, isFalse);
    });

    test('step 3 says where the button is on the new phone', () {
      addTearDown(() => L10n.setLanguage('en'));
      for (final code in L10n.supported) {
        L10n.setLanguage(code);
        for (final name in [
          Strings.settingsTitle,
          Strings.safeTitle,
          Strings.newPhoneTitle,
          Strings.newPhoneGet,
        ]) {
          expect(Strings.newPhoneStep3, contains(name), reason: code);
        }
      }
    });

    testWidgets('the new phone page has three steps and two buttons', (
      tester,
    ) async {
      final rig = await pump(tester);

      await tester.tap(find.text(Strings.newPhoneTitle));
      await tester.pumpAndSettle();

      for (final (i, step) in [
        Strings.newPhoneStep1,
        Strings.newPhoneStep2,
        Strings.newPhoneStep3,
      ].indexed) {
        expect(find.text('${i + 1}. $step'), findsOneWidget);
      }
      expect(find.text(Strings.newPhoneKeep), findsOneWidget);
      expect(
        find.widgetWithText(PencilButton, Strings.newPhoneGet),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(PencilButton, Strings.newPhoneSend));
      await tester.pump();
      await tester.pump();
      expect(rig.backup.exports, 1);
      await tester.pump(const Duration(seconds: 6));
    });
  });

  group('with no mug', () {
    testWidgets('nothing is shared or recorded, and it says why', (
      tester,
    ) async {
      final rig = await pump(tester, entries: const {});

      await tester.tap(find.text(Strings.copyNow));
      await tester.pump();
      await tester.pump();

      expect(rig.backup.exports, 0);
      expect(rig.status.lastBackupAt, isNull);
      expect(find.text(Strings.copyNothingYet), findsOneWidget);
      expect(find.text(Strings.copyMade), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    });
  });

  group('the Settings line of Keep my mugs safe', () {
    for (final problem in CopyProblem.values) {
      testWidgets('says that the automatic copy fails ($problem)', (
        tester,
      ) async {
        final status = BackupStatus()
          ..noteFileMade()
          ..setFolder('content://tree/x', 'Drive')
          ..noteCopyTried(problem: problem);
        await pump(tester, status: status, route: AppRoutes.settings);

        expect(
          find.text(
            problem == CopyProblem.lost
                ? Strings.copyProblemLost
                : Strings.copyProblemFailed,
          ),
          findsOneWidget,
        );
        expect(
          find.text(Strings.lastCopyOn(status.lastBackupAt!)),
          findsNothing,
        );
      });
    }

    for (final (name, store, text) in [
      (
        'unreadable',
        () => _StateStore(unreadable: true),
        () => Strings.collectionReadOnly,
      ),
      (
        'files not moved',
        () => _StateStore(unreadable: true, full: true),
        () => Strings.collectionMoveFailed,
      ),
      (
        'set aside',
        () => _StateStore(aside: true),
        () => Strings.collectionSetAside,
      ),
    ]) {
      testWidgets('says that the mugs could not be read: $name', (
        tester,
      ) async {
        await pump(tester, collection: store(), route: AppRoutes.settings);

        expect(find.text(text()), findsOneWidget);
        expect(find.text(Strings.lastCopyNever), findsNothing);
      });
    }

    for (final problem in CopyProblem.values) {
      testWidgets(
        'a set-aside notice does not hide a failing copy ($problem)',
        (tester) async {
          final status = BackupStatus()
            ..setFolder('content://tree/x', 'Drive')
            ..noteCopyTried(problem: problem);
          await pump(
            tester,
            status: status,
            collection: _StateStore(aside: true),
            route: AppRoutes.settings,
          );

          final failing = problem == CopyProblem.lost
              ? Strings.copyProblemLost
              : Strings.copyProblemFailed;
          expect(
            find.text('${Strings.collectionSetAside}\n$failing'),
            findsOneWidget,
          );
        },
      );
    }
  });

  group('Save a copy now when the mugs could not be read', () {
    for (final (name, full, text) in [
      ('unreadable', false, () => Strings.collectionReadOnly),
      ('files not moved', true, () => Strings.collectionMoveFailed),
    ]) {
      testWidgets('says why, not that a file is bad: $name', (tester) async {
        final rig = await pump(
          tester,
          collection: _StateStore(unreadable: true, full: full),
        );
        final before = find.text(text()).evaluate().length;

        await tester.tap(find.text(Strings.copyNow));
        await tester.pump();
        await tester.pump();

        expect(rig.backup.exports, 0);
        // The note says it, on top of the notice that is already there.
        expect(find.text(text()), findsNWidgets(before + 1));
        expect(find.text(Strings.importUnreadable), findsNothing);
        expect(find.text(Strings.copyNothingYet), findsNothing);
        await tester.pump(const Duration(seconds: 6));
      });
    }
  });

  group('Save on this phone', () {
    final button = find.byKey(const ValueKey('copy-on-phone'));

    testWidgets('saves to a place, not to the share sheet', (tester) async {
      final rig = await pump(tester);
      expect(find.text(Strings.copyOnPhone), findsOneWidget);

      await tester.tap(button);
      await tester.pump();

      expect(rig.backup.saves, 1);
      expect(rig.backup.exports, 0);
      expect(find.text(Strings.copySaved), findsOneWidget);
      await tester.pump(const Duration(seconds: 20));
    });

    testWidgets('left without saving says no copy was saved', (tester) async {
      final rig = await pump(tester);
      rig.backup.saved = false;
      await tester.tap(button);
      await tester.pump();
      expect(find.text(Strings.copyNotSent), findsOneWidget);
      await tester.pump(const Duration(seconds: 20));
    });

    testWidgets('is not offered where the phone cannot', (tester) async {
      await pump(tester, supported: false);
      expect(button, findsNothing);
    });

    test('asks Android for a place, with the name of the file', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('no.slob.mukihylly/folder_copy');
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      expect(await saveBackupFile(File('/tmp/x/mugs.mukibackup')), isTrue);
      expect(calls.single.method, 'saveFile');
      expect(calls.single.arguments, {
        'name': 'mugs.mukibackup',
        'path': '/tmp/x/mugs.mukibackup',
      });
    });
  });

  group('Save a copy automatically', () {
    testWidgets('is hidden on a phone that cannot do it', (tester) async {
      await pump(tester, supported: false);

      expect(find.text(Strings.copyTitle), findsNothing);
    });

    testWidgets('off: says what it does and offers a folder', (tester) async {
      final rig = await pump(tester);

      expect(find.text(Strings.copyTitle), findsOneWidget);
      expect(find.text(Strings.copyBody), findsOneWidget);
      expect(find.text(Strings.copyFolderNow), findsNothing);

      await tester.tap(find.text(Strings.copyPick));
      await tester.pump();
      await tester.pump();

      expect(rig.copy.chooses, 1);
      expect(find.text(Strings.copyBody), findsNothing);
      expect(
        find.textContaining(Strings.copyFolder('Mukihylly copies')),
        findsOneWidget,
      );
      expect(find.textContaining('Last copy:'), findsWidgets);
      expect(find.text(Strings.copySaved), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('on: save now, pick another, turn off', (tester) async {
      final rig = await pump(tester);
      await tester.tap(find.text(Strings.copyPick));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));

      await tester.tap(find.text(Strings.copyFolderNow));
      await tester.pump();
      await tester.pump();
      expect(rig.copy.copies, 1);
      await tester.pump(const Duration(seconds: 6));

      await tester.tap(find.text(Strings.copyChange));
      await tester.pump();
      await tester.pump();
      expect(rig.copy.chooses, 2);
      await tester.pump(const Duration(seconds: 6));

      await tester.tap(find.text(Strings.copyTurnOff));
      await tester.pump();
      await tester.pump();
      expect(rig.copy.offs, 1);
      expect(find.text(Strings.copyBody), findsOneWidget);
    });

    testWidgets('a cancelled picker says nothing', (tester) async {
      final rig = await pump(tester);
      rig.copy.cancel = true;

      await tester.tap(find.text(Strings.copyPick));
      await tester.pump();
      await tester.pump();

      expect(find.text(Strings.copySaved), findsNothing);
      expect(find.text(Strings.copyProblemFailed), findsNothing);
    });

    testWidgets('a skipped copy is not called saved', (tester) async {
      final rig = await pump(tester);
      rig.copy.skip = true;

      await tester.tap(find.text(Strings.copyPick));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text(Strings.copyFolderNow));
      await tester.pump();
      await tester.pump();

      expect(rig.copy.copies, 1);
      expect(find.text(Strings.copySaved), findsNothing);
      expect(find.text(Strings.copyNotNow), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('an empty shelf is said in one line', (tester) async {
      final rig = await pump(tester, entries: {});
      rig.copy.skip = true;

      await tester.tap(find.text(Strings.copyPick));
      await tester.pump();
      await tester.pump();

      expect(find.text(Strings.copyNothingYet), findsOneWidget);
      expect(find.text(Strings.copySaved), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a lost folder is said calmly, with a way to pick again', (
      tester,
    ) async {
      final rig = await pump(tester);
      rig.copy.fail = CopyProblem.lost;

      await tester.tap(find.text(Strings.copyPick));
      await tester.pump();
      await tester.pump();

      expect(find.text(Strings.copyProblemLost), findsWidgets);
      expect(find.text(Strings.copyChange), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });
  });

  group('the reminder note', () {
    const overdue =
        '{"lastFileAt":"2026-10-01T10:00:00.000","unsaved":14,"remindersOff":false}';

    testWidgets('comes after a pause, once, with a Back up now button', (
      tester,
    ) async {
      final status = await statusWith(tester, overdue);
      final rig = await pump(tester, status: status, route: AppRoutes.shelf);
      expect(find.text(Strings.remindChanges(14)), findsNothing);

      await tester.pump(BackupReminderHost.defaultDelay);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(Strings.remindChanges(14)), findsOneWidget);
      expect(find.text(Strings.remindAction), findsOneWidget);
      expect(
        status.remindAfter,
        isNotNull,
        reason: 'no second note for a while',
      );

      await tester.tap(find.text(Strings.remindAction));
      await tester.pump();
      expect(rig.backup.exports, 1);
      expect(status.unsaved, 0, reason: 'a file was made');
      await tester.pumpAndSettle(const Duration(seconds: 12));
    });

    testWidgets('does not come when the user turned reminders off', (
      tester,
    ) async {
      final status = await statusWith(
        tester,
        '{"lastFileAt":"2026-10-01T10:00:00.000","unsaved":14,"remindersOff":true}',
      );
      await pump(tester, status: status, route: AppRoutes.shelf);

      await tester.pump(BackupReminderHost.defaultDelay);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(Strings.remindChanges(14)), findsNothing);
      expect(find.text(Strings.remindAction), findsNothing);
      expect(status.remindAfter, isNull);
    });

    testWidgets('says when the automatic copy stopped, once', (tester) async {
      final status = await statusWith(
        tester,
        '{"folder":"content://tree/x","problem":"failed",'
        '"lastTryAt":"${DateTime.now().toIso8601String()}",'
        '"failingSince":"2026-10-01T10:00:00.000"}',
      );
      await pump(tester, status: status, route: AppRoutes.shelf);

      await tester.pump(BackupReminderHost.defaultDelay);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(Strings.remindCopyStopped), findsOneWidget);
      expect(status.copyWarnedAt, isNotNull);
      expect(find.text(Strings.remindAction), findsNothing);
      await tester.tap(find.text(Strings.collectionNoticeAction));
      await tester.pumpAndSettle(const Duration(seconds: 12));
      expect(find.text(Strings.copyTitle), findsWidgets);
    });

    testWidgets('does not come when nothing is due', (tester) async {
      final status = await statusWith(tester, '{}');
      await pump(tester, status: status, route: AppRoutes.shelf);

      await tester.pump(BackupReminderHost.defaultDelay);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(Strings.remindAction), findsNothing);
    });

    testWidgets('ten mugs and no backup: the first-backup note', (
      tester,
    ) async {
      final status = await statusWith(tester, '{}');
      final entries = {
        for (var i = 0; i < 10; i++)
          'm$i': CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
      };
      await pump(
        tester,
        status: status,
        route: AppRoutes.shelf,
        entries: entries,
      );

      await tester.pump(BackupReminderHost.defaultDelay);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(Strings.remindNever(10)), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 12));
    });
  });

  group('the new texts', () {
    test('are whole, named in every language and free of em-dashes', () {
      final english = <String>{};
      for (final code in L10n.supported) {
        L10n.setLanguage(code);
        final texts = [
          Strings.safeTitle,
          Strings.backupStaysBody,
          Strings.backupAndroidNote,
          Strings.lastCopyOn(DateTime(2026, 12, 19)),
          Strings.copyTitle,
          Strings.copyBody,
          Strings.copyLast(DateTime(2026, 12, 19)),
          Strings.copyFolder('Drive'),
          Strings.copyNever,
          Strings.copyProblemLost,
          Strings.copyProblemFailed,
          Strings.copyPick,
          Strings.copyChange,
          Strings.copyNow,
          Strings.copyTurnOff,
          Strings.copySaved,
          Strings.copyNothingYet,
          Strings.copyNotNow,
          Strings.remindCopyStopped,
          Strings.copyWorking,
          Strings.sizeTitle,
          Strings.sizeState('4.2 MB'),
          Strings.sizeLarge,
          Strings.sizeLegacy(3),
          Strings.remindTitle,
          Strings.remindOnState,
          Strings.remindOffState,
          Strings.remindOn,
          Strings.remindOff,
          Strings.remindChanges(12),
          Strings.remindMonth(DateTime(2026, 11, 14)),
          Strings.remindNever(10),
          Strings.remindAction,
          Strings.newPhoneTitle,
          Strings.newPhoneState,
          Strings.newPhoneStep1,
          Strings.newPhoneStep2,
          Strings.newPhoneStep3,
          Strings.newPhoneSend,
          Strings.newPhoneGet,
          Strings.newPhoneKeep,
          Strings.orderTitle,
          Strings.myMugsState,
          Strings.picturesPageState,
          Strings.onlyOnPhone,
          Strings.lastCopyNever,
          Strings.changesSinceCopy,
          Strings.copyMade,
          Strings.copyNotSent,
          Strings.copyFolderNow,
          Strings.aboutNoData,
          Strings.aboutNoGuarantee,
        ];
        for (final t in texts) {
          expect(t, isNotEmpty, reason: code);
          expect(t, isNot(contains('{')), reason: '$code: $t');
          expect(t, isNot(contains('—')), reason: '$code: $t');
        }
        expect(Strings.remindChanges(12), contains('12'), reason: code);
        expect(Strings.remindNever(10), contains('10'), reason: code);
        expect(Strings.sizeState('4.2 MB'), contains('4.2 MB'), reason: code);
        expect(Strings.copyFolder('Drive'), contains('Drive'), reason: code);
        if (code == 'en') {
          english.addAll(texts);
        } else {
          // Not left in English: a translation exists for every new text.
          L10n.setLanguage('en');
          final en = [
            Strings.safeTitle,
            Strings.copyBody,
            Strings.remindAction,
            Strings.aboutNoGuarantee,
          ];
          L10n.setLanguage(code);
          for (final (i, t) in [
            Strings.safeTitle,
            Strings.copyBody,
            Strings.remindAction,
            Strings.aboutNoGuarantee,
          ].indexed) {
            expect(t, isNot(en[i]), reason: code);
          }
        }
      }
      expect(english, isNotEmpty);
    });

    test('the no-guarantee note says a small group of fans', () {
      expect(Strings.aboutNoGuarantee, contains('small group of fans'));
      expect(
        Strings.aboutNoGuarantee.toLowerCase(),
        isNot(contains('volunteer')),
      );
      expect(Strings.aboutNoGuarantee, contains('no guarantees'));
      expect(Strings.aboutNoGuarantee, contains('no promised uptime'));
      expect(Strings.aboutNoData, contains('We collect nothing'));
    });
  });
}
