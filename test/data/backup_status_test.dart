import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../helpers/fake_catalog.dart';

DateTime day(int m, int d, [int y = 2026]) => DateTime(y, m, d, 12);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('backup_status'));
  tearDown(() => dir.deleteSync(recursive: true));

  File stateFile() => File('${dir.path}/${BackupStatus.fileName}');

  group('counting changes', () {
    test('a mark, a value, a note and a copy count; settings do not', () {
      final store = fakeCollection();
      final status = BackupStatus()..watch(store);
      addTearDown(status.dispose);

      store.mark('a', Mark.owned);
      store.setValue('a', 12);
      store.setNote('a', 'chipped');
      store.setDuplicates('a', 2);
      expect(status.unsaved, 4);
      expect(status.uncopied, 4);

      store.updateSettings((s) => s.copyWith(theme: ThemeSetting.dark));
      expect(status.unsaved, 4);
    });

    test('the quiet PNG to WebP move of a photo is not a change', () {
      final store = fakeCollection();
      final status = BackupStatus()..watch(store);
      addTearDown(status.dispose);
      store.mark('a', Mark.owned);
      store.setPhoto('a', 'photos/a.png', at: 1);
      final before = status.unsaved;

      expect(store.movePhoto('a', 'photos/a.png', 'photos/a.webp'), isTrue);

      expect(status.unsaved, before);
    });

    test('an import counts, a no-op does not', () async {
      final store = fakeCollection();
      final status = BackupStatus()..watch(store);
      addTearDown(status.dispose);

      store.mark('a', Mark.owned);
      store.mark('a', Mark.owned); // already owned: nothing changes
      store.unmark('missing'); // nothing to remove
      expect(status.unsaved, 1);

      await store.replaceAll(const CollectionState(loaded: true));
      expect(status.unsaved, 2);
    });
  });

  group('events', () {
    test('a backup file resets the unsaved changes, not the uncopied', () {
      final store = fakeCollection();
      final status = BackupStatus(now: () => day(12, 19))..watch(store);
      addTearDown(status.dispose);
      store.mark('a', Mark.owned);

      status.noteFileMade();

      expect(status.lastFileAt, day(12, 19));
      expect(status.unsaved, 0);
      expect(status.uncopied, 1);
      expect(status.lastBackupAt, day(12, 19));
    });

    test('a copy that worked resets both; a failed one keeps them', () {
      final store = fakeCollection();
      var now = day(12, 19);
      final status = BackupStatus(now: () => now)..watch(store);
      addTearDown(status.dispose);
      store.mark('a', Mark.owned);

      status.noteCopyTried(problem: CopyProblem.lost);
      expect(status.problem, CopyProblem.lost);
      expect(status.lastCopyAt, isNull);
      expect(status.lastTryAt, day(12, 19));
      expect(status.uncopied, 1);

      now = day(12, 20);
      status.noteCopyTried();
      expect(status.problem, isNull);
      expect(status.lastCopyAt, day(12, 20));
      expect(status.unsaved, 0);
      expect(status.uncopied, 0);
    });

    test('choosing a folder clears an old problem, turning off forgets it', () {
      final status = BackupStatus()..noteCopyTried(problem: CopyProblem.lost);

      status.setFolder('content://tree/x', 'Mukihylly');
      expect(status.copyOn, isTrue);
      expect(status.folderName, 'Mukihylly');
      expect(status.problem, isNull);

      status.clearFolder();
      expect(status.copyOn, isFalse);
      expect(status.folder, isNull);
    });
  });

  group('the file', () {
    test('a counted change is on disk without waiting for a pause', () async {
      final store = fakeCollection();
      final first = BackupStatus(
        file: stateFile(),
        saveDelay: const Duration(milliseconds: 10),
      );
      addTearDown(first.dispose);
      await first.load();
      first.watch(store);
      store.mark('a', Mark.owned);
      // Nothing calls save(): the app dies while it is in front.
      await Future<void>.delayed(const Duration(milliseconds: 300));

      final second = BackupStatus(file: stateFile());
      addTearDown(second.dispose);
      await second.load();
      expect(second.unsaved, 1);
      expect(second.uncopied, 1);
    });

    test('an old pick error with no folder goes at the next start', () async {
      stateFile().writeAsStringSync(
        '{"problem":"failed","lastTryAt":"2026-12-30T10:00:00.000",'
        '"failingSince":"2026-12-30T10:00:00.000"}',
      );
      final status = BackupStatus(file: stateFile());
      addTearDown(status.dispose);
      await status.load();
      expect(status.folder, isNull);
      expect(status.problem, isNull);
      expect(status.failingSince, isNull);
      expect(status.lastTryAt, isNull);
    });

    test('typing is written once in a while, not at each key', () async {
      final store = fakeCollection();
      store.mark('a', Mark.owned);
      final status = BackupStatus(
        file: stateFile(),
        saveDelay: const Duration(milliseconds: 300),
      );
      addTearDown(status.dispose);
      await status.load();
      status.watch(store);

      store.setNote('a', 'c');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(stateFile().existsSync(), isFalse);

      // Keys that keep coming do not put the write off.
      for (var i = 2; i <= 10; i++) {
        store.setNote('a', 'c' * i);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(stateFile().existsSync(), isTrue);
    });

    test('what happened is read back after a restart', () async {
      final store = fakeCollection();
      final first = BackupStatus(file: stateFile(), now: () => day(12, 19));
      await first.load();
      first.watch(store);
      store.mark('a', Mark.owned);
      first.setFolder('content://tree/x', 'Drive');
      first.noteCopyTried(problem: CopyProblem.failed);
      first.setRemindersOff(true);
      first.remindLater(const Duration(days: 14));
      await first.save();
      first.dispose();

      final second = BackupStatus(file: stateFile());
      addTearDown(second.dispose);
      await second.load();

      expect(second.loaded, isTrue);
      expect(second.folder, 'content://tree/x');
      expect(second.folderName, 'Drive');
      expect(second.problem, CopyProblem.failed);
      expect(second.lastTryAt, day(12, 19));
      expect(second.unsaved, 1);
      expect(second.remindersOff, isTrue);
      expect(second.remindAfter, day(12, 19).add(const Duration(days: 14)));
    });

    test('a missing or broken file means never', () async {
      final missing = BackupStatus(file: stateFile());
      await missing.load();
      expect(missing.loaded, isTrue);
      expect(missing.lastBackupAt, isNull);
      expect(missing.copyOn, isFalse);

      stateFile().writeAsStringSync('{not json');
      final broken = BackupStatus(file: stateFile());
      await broken.load();
      expect(broken.loaded, isTrue);
      expect(broken.lastBackupAt, isNull);

      stateFile().writeAsStringSync(
        '{"unsaved":-4,"lastFileAt":5,"problem":"nonsense","folder":""}',
      );
      final odd = BackupStatus(file: stateFile());
      await odd.load();
      expect(odd.unsaved, 0);
      expect(odd.lastFileAt, isNull);
      expect(odd.problem, isNull);
      expect(odd.copyOn, isFalse);
    });

    test('changes made before the file was read are kept', () async {
      stateFile().writeAsStringSync('{"unsaved":3,"uncopied":5}');
      final store = fakeCollection();
      final status = BackupStatus(file: stateFile())..watch(store);
      addTearDown(status.dispose);
      store.mark('a', Mark.owned);

      await status.load();

      expect(status.unsaved, 4);
      expect(status.uncopied, 6);
    });

    test(
      'is not in the Auto Backup rules, so a restored phone starts at never',
      () {
        for (final f in [
          'android/app/src/main/res/xml/backup_rules.xml',
          'android/app/src/main/res/xml/data_extraction_rules.xml',
        ]) {
          expect(File(f).readAsStringSync(), isNot(contains('backup_state')));
        }
      },
    );
  });

  group('the reminder', () {
    BackupStatus loaded({
      DateTime? file,
      DateTime? copy,
      int unsaved = 0,
      bool folder = false,
      bool off = false,
      CopyProblem? problem,
      DateTime Function()? clock,
    }) {
      stateFile().writeAsStringSync(
        '{"lastFileAt":${file == null ? 'null' : '"${file.toIso8601String()}"'},'
        '"lastCopyAt":${copy == null ? 'null' : '"${copy.toIso8601String()}"'},'
        '"unsaved":$unsaved,"remindersOff":$off,'
        '"folder":${folder ? '"content://x"' : 'null'},'
        '"problem":${problem == null ? 'null' : '"${problem.name}"'}}',
      );
      return BackupStatus(file: stateFile(), now: clock);
    }

    Future<ReminderDue?> due(
      BackupStatus status, {
      int mugs = 3,
      DateTime? now,
    }) async {
      await status.load();
      return BackupReminder.evaluate(
        status: status,
        mugs: mugs,
        now: now ?? day(12, 19),
      );
    }

    test('nothing before the state is read', () {
      expect(
        BackupReminder.evaluate(
          status: BackupStatus(),
          mugs: 50,
          now: day(12, 19),
        ),
        isNull,
      );
    });

    test('ten mugs and never a backup: the first note', () async {
      expect((await due(loaded(), mugs: 10))!.kind, ReminderKind.never);
      expect(await due(loaded(), mugs: 9), isNull);
    });

    test('ten changes since the last backup', () async {
      final status = loaded(file: day(12, 1), unsaved: 12);
      final d = (await due(status))!;
      expect(d.kind, ReminderKind.changes);
      expect(d.count, 12);
      expect(await due(loaded(file: day(12, 1), unsaved: 9)), isNull);
    });

    test('a month with at least one change', () async {
      final d = (await due(loaded(file: day(11, 14), unsaved: 1)))!;
      expect(d.kind, ReminderKind.month);
      expect(d.since, day(11, 14));
      // A month and no change: nothing to save.
      expect(await due(loaded(file: day(11, 14))), isNull);
      // Fewer than 30 days.
      expect(await due(loaded(file: day(12, 1), unsaved: 1)), isNull);
    });

    test(
      'waits after "later", and the switch in Settings silences it',
      () async {
        final status = loaded(
          file: day(12, 1),
          unsaved: 20,
          clock: () => day(12, 19),
        );
        await status.load();
        status.remindLater(BackupReminder.wait);

        bool asks(DateTime now) =>
            BackupReminder.evaluate(status: status, mugs: 5, now: now) != null;
        expect(asks(day(12, 25)), isFalse);
        expect(asks(day(1, 2, 2027)), isTrue);

        expect(
          await due(loaded(file: day(12, 1), unsaved: 20, off: true)),
          isNull,
        );
      },
    );

    test('a recent automatic copy that worked means no reminder', () async {
      final ok = loaded(copy: day(12, 15), unsaved: 30, folder: true);
      expect(await due(ok), isNull);
      // An old copy does not.
      final old = loaded(copy: day(12, 1), unsaved: 30, folder: true);
      expect((await due(old))!.kind, ReminderKind.changes);
      // A copy that worked but the last try failed does not.
      final failed = loaded(
        copy: day(12, 15),
        unsaved: 30,
        folder: true,
        problem: CopyProblem.lost,
      );
      expect((await due(failed))!.kind, ReminderKind.changes);
    });
  });

  test('a copy that failed for a week is told, at most weekly', () async {
    var now = DateTime(2026, 12, 1);
    final status = BackupStatus(now: () => now);
    addTearDown(status.dispose);
    await status.load();
    status.setFolder('content://tree/mk', 'Mk');
    status.noteCopyTried(problem: CopyProblem.failed);
    status.remindLater(BackupReminder.wait);
    ReminderKind? due() =>
        BackupReminder.evaluate(status: status, mugs: 1, now: now)?.kind;

    now = DateTime(2026, 12, 7);
    status.noteCopyTried(problem: CopyProblem.lost);
    expect(due(), isNull, reason: 'six days');
    now = DateTime(2026, 12, 20);
    expect(due(), isNull, reason: 'the app was closed, nothing was tried');
    now = DateTime(2026, 12, 8);
    status.noteCopyTried(problem: CopyProblem.failed);
    expect(due(), ReminderKind.copyStopped);
    status.noteCopyWarned();
    now = DateTime(2026, 12, 14);
    expect(due(), isNull);
    now = DateTime(2026, 12, 15);
    expect(due(), ReminderKind.copyStopped);
    status.noteCopyTried();
    expect(status.failingSince, isNull);
    expect(due(), isNull);
  });
}
