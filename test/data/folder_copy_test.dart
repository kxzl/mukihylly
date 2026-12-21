import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/folder_copy.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/models/collection_entry.dart';

/// A folder in memory: the names and bytes in it, and scripted failures.
class FakeFolder extends FolderCopyPlatform {
  FakeFolder({this.picks, this.allowed = true});

  /// What the picker returns, or null for "cancelled".
  PickedFolder? picks;
  bool allowed;
  CopyProblem? writeProblem;
  CopyProblem? deleteProblem;
  final Map<String, List<int>> files = {};
  final List<String> released = [];
  int picked = 0;

  @override
  bool get supported => true;

  @override
  Future<PickedFolder?> pickFolder() async {
    picked++;
    return picks;
  }

  @override
  Future<bool> stillAllowed(String uri) async => allowed;

  @override
  Future<List<String>> list(String uri) async {
    final problem = listProblem;
    if (problem != null) throw FolderCopyException(problem);
    return files.keys.toList();
  }

  CopyProblem? listProblem;

  /// A provider that stores a new file under another name than asked.
  String Function(String name)? storeAs;

  /// Runs after a file is written, before the app hears of it.
  void Function()? afterWrite;

  @override
  Future<String?> write(
    String uri,
    String name,
    String path, {
    required bool replace,
  }) async {
    final problem = writeProblem;
    if (problem != null) throw FolderCopyException(problem);
    var stored = storeAs?.call(name) ?? name;
    if (!replace) {
      final dot = name.lastIndexOf('.');
      for (var i = 1; files.containsKey(stored); i++) {
        stored = '${name.substring(0, dot)} ($i)${name.substring(dot)}';
      }
    }
    files[stored] = File(path).readAsBytesSync();
    afterWrite?.call();
    return stored;
  }

  @override
  Future<void> delete(String uri, String name) async {
    final problem = deleteProblem;
    if (problem != null) throw FolderCopyException(problem);
    files.remove(name);
  }

  @override
  Future<void> release(String uri) async => released.add(uri);
}

void main() {
  late Directory root;
  late Directory documents;
  late CollectionStore store;
  late DateTime now;
  late BackupStatus status;
  late BackupService backup;
  late FakeFolder folder;
  late AutoCopyService copy;

  setUp(() {
    root = Directory.systemTemp.createTempSync('folder_copy');
    documents = Directory('${root.path}/documents')..createSync();
    now = DateTime(2026, 12, 19, 10);
    store = CollectionStore(
      file: CollectionFile(() async => documents),
      saveDelay: const Duration(days: 1),
    );
    status = BackupStatus(now: () => now)..watch(store);
    backup = BackupService(
      store: store,
      documents: () async => documents,
      temp: () async => Directory('${root.path}/temp'),
      now: () => now,
      status: status,
    );
    folder = FakeFolder(picks: const PickedFolder('content://tree/mk', 'Mk'));
    copy = AutoCopyService(
      backup: backup,
      status: status,
      platform: folder,
      now: () => now,
    );
    store.mark('a', Mark.owned);
  });
  tearDown(() {
    status.dispose();
    store.dispose();
    root.deleteSync(recursive: true);
  });

  String name(int day) =>
      'mukihylly-backup-2026-12-${day.toString().padLeft(2, '0')}.mkh';

  test(
    'the picked folder gets a first copy at once, in the backup format',
    () async {
      expect(await copy.choose(), isTrue);

      expect(status.folder, 'content://tree/mk');
      expect(status.folderName, 'Mk');
      expect(status.lastCopyAt, now);
      expect(status.problem, isNull);
      expect(status.uncopied, 0);
      expect(folder.files.keys, [name(19)]);
      // The file is a real backup: the importer reads it.
      final file = File('${root.path}/check.mkh')
        ..writeAsBytesSync(folder.files[name(19)]!);
      final preview = await backup.inspect(file);
      expect(preview.mugs, 1);
      expect((await PackReader.open(file)).contains('collection.json'), isTrue);
    },
  );

  test('cancelling the picker changes nothing', () async {
    folder.picks = null;

    expect(await copy.choose(), isNull);

    expect(status.copyOn, isFalse);
    expect(folder.files, isEmpty);
  });

  test('a copy is due after a change, at most once a day', () async {
    await copy.choose();
    expect(copy.due, isFalse, reason: 'nothing changed since the copy');

    store.mark('b', Mark.owned);
    expect(copy.due, isFalse, reason: 'a copy was written today');
    await copy.copyIfDue();
    expect(folder.files.keys, [name(19)]);

    now = DateTime(2026, 12, 20, 9);
    expect(copy.due, isTrue);
    await copy.copyIfDue();
    expect(folder.files.keys.toSet(), {name(19), name(20)});
    expect(status.uncopied, 0);
    expect(copy.due, isFalse);
  });

  test('no change means no copy, even days later', () async {
    await copy.choose();
    now = DateTime(2027, 1, 20);

    expect(copy.due, isFalse);
  });

  test('keeps the newest three copies', () async {
    await copy.choose();
    for (final day in [20, 21, 22, 23]) {
      now = DateTime(2026, 12, day, 9);
      store.mark('m$day', Mark.owned);
      await copy.copyIfDue();
    }

    expect(folder.files.keys.toSet(), {name(21), name(22), name(23)});
  });

  test('files that are not ours are never deleted', () async {
    folder.files['holiday.jpg'] = [1];
    folder.files['mukihylly-notes.txt'] = [1];
    await copy.choose();
    for (final day in [20, 21, 22]) {
      now = DateTime(2026, 12, day, 9);
      store.mark('m$day', Mark.owned);
      await copy.copyIfDue();
    }

    expect(
      folder.files.keys,
      containsAll(['holiday.jpg', 'mukihylly-notes.txt']),
    );
    expect(folder.files.length, 5);
  });

  test(
    'a lost permission is kept as a calm problem and not retried today',
    () async {
      await copy.choose();
      folder.allowed = false;
      store.mark('b', Mark.owned);
      now = DateTime(2026, 12, 20, 9);

      await copy.copyIfDue();

      expect(status.problem, CopyProblem.lost);
      expect(
        status.lastCopyAt,
        DateTime(2026, 12, 19, 10),
        reason: 'the last good one',
      );
      expect(status.uncopied, 1);
      expect(copy.due, isFalse, reason: 'tried today');
      now = DateTime(2026, 12, 21, 9);
      expect(copy.due, isTrue);
    },
  );

  test('a write that fails is a failed copy and keeps the old files', () async {
    await copy.choose();
    folder.writeProblem = CopyProblem.failed;
    store.mark('b', Mark.owned);
    now = DateTime(2026, 12, 20, 9);

    await copy.copyIfDue();

    expect(status.problem, CopyProblem.failed);
    expect(folder.files.keys, [name(19)]);
  });

  test('a prune that fails does not make the copy fail', () async {
    await copy.choose();
    folder.deleteProblem = CopyProblem.failed;
    for (final day in [20, 21, 22]) {
      now = DateTime(2026, 12, day, 9);
      store.mark('m$day', Mark.owned);
      await copy.copyIfDue();
    }

    expect(status.problem, isNull);
    expect(folder.files.length, 4);
  });

  test(
    'copy now ignores the once-a-day rule; a second one waits for the first',
    () async {
      await copy.choose();
      store.mark('b', Mark.owned);

      final first = copy.copyNow();
      final second = copy.copyNow();
      await Future.wait([first, second]);

      expect(status.uncopied, 0);
      expect(copy.running, isFalse);
      expect(backup.busy, isFalse);
    },
  );

  test('a file export that is running blocks the copy', () async {
    await copy.choose();
    backup.busy = true;
    store.mark('b', Mark.owned);
    now = DateTime(2026, 12, 20, 9);

    await copy.copyNow();

    expect(status.uncopied, 1);
    expect(folder.files.keys, [name(19)]);
    backup.busy = false;
  });

  test('turning off gives the folder back and keeps the copies', () async {
    await copy.choose();

    await copy.turnOff();

    expect(status.copyOn, isFalse);
    expect(folder.released, ['content://tree/mk']);
    expect(folder.files.keys, [name(19)]);
    store.mark('b', Mark.owned);
    now = DateTime(2026, 12, 20, 9);
    expect(copy.due, isFalse);
  });

  test('picking another folder gives the first one back', () async {
    await copy.choose();
    folder.picks = const PickedFolder('content://tree/other', null);

    await copy.choose();

    expect(status.folder, 'content://tree/other');
    expect(folder.released, ['content://tree/mk']);
  });

  test('a phone with no folder picker does nothing and never throws', () async {
    final none = AutoCopyService(backup: backup, status: status);

    expect(none.supported, isFalse);
    expect(await none.choose(), isNull);
    await none.copyIfDue();
    await none.copyNow();
    expect(status.copyOn, isFalse);
  });

  group('the Android channel', () {
    const channel = MethodChannel('test/folder_copy');
    late List<MethodCall> calls;

    void answer(Object? Function(MethodCall) handler) {
      calls = [];
      TestWidgetsFlutterBinding.ensureInitialized();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return handler(call);
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
    }

    test('picks a folder and reads the answer', () async {
      answer((_) => {'uri': 'content://tree/x', 'name': 'Backups'});
      const platform = ChannelFolderCopy(channel: channel);

      final picked = await platform.pickFolder();

      expect(picked!.uri, 'content://tree/x');
      expect(picked.name, 'Backups');
      expect(calls.single.method, 'pickFolder');
    });

    test('a cancelled picker is null', () async {
      answer((_) => null);

      expect(
        await const ChannelFolderCopy(channel: channel).pickFolder(),
        isNull,
      );
    });

    test(
      'the lost code is a lost permission, any other error is a failure',
      () async {
        const platform = ChannelFolderCopy(channel: channel);
        answer((_) => throw PlatformException(code: 'lost'));
        await expectLater(
          platform.write('u', 'n', 'p', replace: false),
          throwsA(
            isA<FolderCopyException>().having(
              (e) => e.problem,
              'problem',
              CopyProblem.lost,
            ),
          ),
        );

        answer((_) => throw PlatformException(code: 'failed'));
        await expectLater(
          platform.write('u', 'n', 'p', replace: false),
          throwsA(
            isA<FolderCopyException>().having(
              (e) => e.problem,
              'problem',
              CopyProblem.failed,
            ),
          ),
        );
        expect(await platform.stillAllowed('u'), isFalse);
      },
    );

    test('a phone without the channel fails calmly', () async {
      const platform = ChannelFolderCopy(channel: MethodChannel('nobody/home'));

      await expectLater(
        platform.list('u'),
        throwsA(isA<FolderCopyException>()),
      );
      expect(await platform.stillAllowed('u'), isFalse);
      await platform.release('u');
    });

    test('list, write and delete pass their arguments', () async {
      answer(
        (call) => switch (call.method) {
          'list' => ['a.mkh', 'b.mkh'],
          'write' => 'n (1).mkh',
          _ => true,
        },
      );
      const platform = ChannelFolderCopy(channel: channel);

      expect(await platform.list('u'), ['a.mkh', 'b.mkh']);
      expect(
        await platform.write('u', 'n.mkh', '/tmp/n.mkh', replace: true),
        'n (1).mkh',
      );
      await platform.delete('u', 'a.mkh');

      expect(calls[1].arguments, {
        'uri': 'u',
        'name': 'n.mkh',
        'path': '/tmp/n.mkh',
        'replace': true,
      });
      expect(calls[2].arguments, {'uri': 'u', 'name': 'a.mkh'});
    });
  });

  AutoCopyService copyFor(CollectionStore s) => AutoCopyService(
    backup: BackupService(
      store: s,
      documents: () async => documents,
      temp: () async => Directory('${root.path}/temp'),
      now: () => now,
      status: status,
    ),
    status: status,
    platform: folder,
    now: () => now,
  );

  test('the copy before a set-aside collection survives restarts', () async {
    // Day 15: the file was damaged and set aside; the app started empty.
    File('${documents.path}/user_data.json').writeAsStringSync('broken');
    final first = CollectionStore(
      file: CollectionFile(() async => documents),
      now: () => DateTime(2026, 12, 15, 9),
    );
    await first.load();
    expect(first.keptBadFile, isTrue);
    first.dispose();
    for (final day in [10, 11, 12, 13, 16, 17, 18]) {
      folder.files[name(day)] = [day];
    }
    status.setWritten('content://tree/mk', folder.files.keys.toSet());
    // Day 19, a new process: nothing in memory says what happened.
    store = CollectionStore(file: CollectionFile(() async => documents));
    await store.load();
    expect(store.keptBadFile, isFalse);
    copy = copyFor(store);
    status.setFolder('content://tree/mk', 'Mk');

    await copy.copyNow();

    // The three newest days, and the last copy made before day 15.
    expect(folder.files.keys.toSet(), {name(13), name(17), name(18), name(19)});
  });

  test('on the set-aside day the copy of that day is not replaced', () async {
    File('${documents.path}/user_data.json').writeAsStringSync('broken');
    store = CollectionStore(
      file: CollectionFile(() async => documents),
      now: () => now,
    );
    await store.load();
    copy = copyFor(store);
    // This morning's copy still holds the real collection.
    folder.files[name(19)] = [42];

    await copy.choose();

    expect(folder.files[name(19)], [42]);
    expect(
      folder.files.keys,
      contains('mukihylly-backup-2026-12-19${AutoCopyService.resetSuffix}.mkh'),
    );
  });

  test('two files of one day count as one day when pruning', () async {
    for (final n in [
      name(16),
      name(17),
      name(18),
      'mukihylly-backup-2026-12-18 (1).mkh',
    ]) {
      folder.files[n] = [1];
    }
    status.setWritten('content://tree/mk', folder.files.keys.toSet());

    await copy.choose();

    expect(folder.files.keys.toSet(), {
      name(17),
      name(18),
      'mukihylly-backup-2026-12-18 (1).mkh',
      name(19),
    });
  });

  group('only the files this install wrote are touched', () {
    const uri = 'content://tree/mk';

    Future<void> copyOn(int day) async {
      now = DateTime(2026, 12, day, 20);
      store.mark('m$day-${store.dataRevision}', Mark.owned);
      await copy.copyIfDue();
    }

    test('a new install that picks a used folder keeps every file', () async {
      for (final day in [19, 20, 21]) {
        folder.files[name(day)] = [day];
      }
      now = DateTime(2026, 12, 21, 20);

      expect(await copy.choose(), isTrue);
      for (final day in [22, 23, 24, 25, 26]) {
        await copyOn(day);
      }

      for (final day in [19, 20, 21]) {
        expect(folder.files[name(day)], [day], reason: 'day $day');
      }
      // Its own: today's under a free name (later pruned), then three days.
      expect(folder.files.keys.toSet(), {
        name(19),
        name(20),
        name(21),
        name(24),
        name(25),
        name(26),
      });
    });

    test('two phones share a folder', () async {
      await copy.choose();
      final otherStatus = BackupStatus(now: () => now);
      addTearDown(otherStatus.dispose);
      final other = AutoCopyService(
        backup: BackupService(
          store: store,
          documents: () async => documents,
          temp: () async => Directory('${root.path}/temp2'),
          now: () => now,
          status: otherStatus,
        ),
        status: otherStatus,
        platform: folder,
        now: () => now,
      );
      await other.choose();
      for (final day in [20, 21, 22, 23]) {
        await copyOn(day);
        await other.copyNow();
      }

      final mine = status.writtenIn(uri);
      final theirs = otherStatus.writtenIn(uri);
      expect(mine, {name(21), name(22), name(23)});
      expect(theirs.length, 3);
      expect(mine.intersection(theirs), isEmpty);
      expect(folder.files.keys.toSet(), {...mine, ...theirs});
    });

    test(
      'a second copy of the day replaces our own, also beside another',
      () async {
        folder.files[name(19)] = [42];
        await copy.choose();
        store.mark('b', Mark.owned);
        await copy.copyNow();

        expect(folder.files.keys.toSet(), {
          name(19),
          'mukihylly-backup-2026-12-19-2.mkh',
        });
        expect(folder.files[name(19)], [42]);
        expect(status.writtenIn(uri), {'mukihylly-backup-2026-12-19-2.mkh'});
      },
    );

    test('a hand export with our name after it is left alone', () async {
      await copy.choose();
      folder.files['mukihylly-backup-2026-12-19 (1).mkh'] = [42];
      for (final day in [20, 21, 22]) {
        await copyOn(day);
      }

      expect(folder.files['mukihylly-backup-2026-12-19 (1).mkh'], [42]);
      expect(folder.files.containsKey(name(19)), isFalse);
    });

    test('two files of one name are neither replaced nor deleted', () async {
      final drive = _DriveFolder(const PickedFolder(uri, 'Mk'));
      copy = AutoCopyService(
        backup: backup,
        status: status,
        platform: drive,
        now: () => now,
      );
      await copy.choose();
      drive.twin = name(19);
      store.mark('b', Mark.owned);
      await copy.copyNow();
      for (final day in [20, 21, 22]) {
        await copyOn(day);
      }

      expect(drive.files.containsKey(name(19)), isTrue);
      expect(drive.replaced, isNot(contains(name(19))));
    });

    test('a recorded file the user removed is forgotten', () async {
      await copy.choose();
      folder.files.clear();
      await copyOn(20);
      // Someone else's file under our old name.
      folder.files[name(19)] = [42];
      for (final day in [21, 22, 23]) {
        await copyOn(day);
      }

      expect(folder.files[name(19)], [42]);
    });

    test('a folder that cannot be listed gets no write', () async {
      folder.files[name(19)] = [42];
      folder.listProblem = CopyProblem.failed;

      expect(await copy.choose(), isFalse);

      expect(status.problem, CopyProblem.failed);
      expect(folder.files, {
        name(19): [42],
      });
    });

    test('a file stored under another name is recorded as such', () async {
      folder.storeAs = (n) => n.replaceFirst('.mkh', ' (1).mkh');
      await copy.choose();
      const stored = 'mukihylly-backup-2026-12-19 (1).mkh';
      expect(status.writtenIn(uri), {stored});

      store.mark('b', Mark.owned);
      folder.storeAs = null;
      await copy.copyNow();
      expect(folder.files.keys, [stored]);
      for (final day in [20, 21, 22]) {
        await copyOn(day);
      }
      expect(folder.files.keys.toSet(), {name(20), name(21), name(22)});
    });

    test('a crash before the state is saved leaves an extra file', () async {
      final file = File('${root.path}/backup_state.json');
      final saved = BackupStatus(file: file, now: () => now);
      await saved.load();
      saved.setFolder(uri, 'Mk');
      await saved.save();
      final before = file.readAsStringSync();
      AutoCopyService serviceFor(BackupStatus s) => AutoCopyService(
        backup: backup,
        status: s,
        platform: folder,
        now: () => now,
      );
      folder.afterWrite = () => throw StateError('killed');
      await serviceFor(saved).copyNow();
      await saved.save();
      folder.afterWrite = null;
      file.writeAsStringSync(before);

      final next = BackupStatus(file: file, now: () => now);
      await next.load();
      final real = folder.files[name(19)];
      await serviceFor(next).copyNow();

      expect(folder.files[name(19)], real);
      expect(folder.files.length, 2);
      saved.dispose();
      next.dispose();
    });

    test(
      'the record survives a restart; a damaged one deletes nothing',
      () async {
        final file = File('${root.path}/backup_state.json');
        Future<void> run(List<int> days) async {
          final s = BackupStatus(file: file, now: () => now);
          await s.load();
          final service = AutoCopyService(
            backup: backup,
            status: s,
            platform: folder,
            now: () => now,
          );
          for (final day in days) {
            now = DateTime(2026, 12, day, 20);
            s.setFolder(uri, 'Mk');
            await service.copyNow();
          }
          await s.save();
          s.dispose();
        }

        await run([19, 20]);
        await run([21, 22]);
        expect(folder.files.keys.toSet(), {name(20), name(21), name(22)});

        file.writeAsStringSync('{"written":');
        await run([22, 23, 24, 25]);

        expect(folder.files.keys, containsAll([name(20), name(21), name(22)]));
      },
    );

    test('changing folder and back keeps the record', () async {
      await copy.choose();
      final inFirst = Map.of(folder.files);
      folder.picks = const PickedFolder('content://tree/other', null);
      folder.files.clear();
      await copy.choose();
      folder.files
        ..clear()
        ..addAll(inFirst);
      folder.picks = const PickedFolder(uri, 'Mk');
      await copy.choose();

      expect(folder.files.keys, [name(19)]);
    });
  });

  test('Android backup does not carry the record to another phone', () {
    for (final rules in ['backup_rules', 'data_extraction_rules']) {
      final xml = File('android/app/src/main/res/xml/$rules.xml')
          .readAsStringSync();
      final paths = [
        for (final m in RegExp(r'<include [^>]*path="([^"]*)"').allMatches(xml))
          m[1]!,
      ];
      expect(paths, isNotEmpty);
      for (final path in paths) {
        expect(
          'app_flutter/${BackupStatus.fileName}'.startsWith(path),
          isFalse,
          reason: '$rules includes $path',
        );
      }
    }
  });

  test('no copy is made while the collection file cannot be read', () async {
    File('${documents.path}/user_data.json').writeAsStringSync('{}');
    store = CollectionStore(file: _Unreadable(documents));
    await store.load();
    expect(store.readOnly, isTrue);
    copy = copyFor(store);
    status.setFolder('content://tree/mk', 'Mk');
    folder.files[name(18)] = [7];

    await copy.copyNow();

    expect(folder.files.keys, [name(18)]);
  });

  test(
    'a change made while a copy is written still counts as not copied',
    () async {
      final slow = _SlowFolder(const PickedFolder('content://tree/mk', 'Mk'));
      copy = AutoCopyService(
        backup: backup,
        status: status,
        platform: slow,
        now: () => now,
      );
      status.setFolder('content://tree/mk', 'Mk');
      final running = copy.copyNow();
      await slow.writing.future;
      // The copy has its document already; this change is not in it.
      store.mark('late', Mark.owned);
      slow.gate.complete();
      await running;

      expect(status.problem, isNull);
      expect(status.uncopied, 1);
    },
  );
}

/// A provider like Drive, where two files may have one name.
class _DriveFolder extends FakeFolder {
  _DriveFolder(PickedFolder picks) : super(picks: picks);

  /// A name a second file also has.
  String? twin;
  final List<String> replaced = [];

  @override
  Future<List<String>> list(String uri) async => [...files.keys, ?twin];

  @override
  Future<String?> write(
    String uri,
    String name,
    String path, {
    required bool replace,
  }) {
    if (replace) replaced.add(name);
    return super.write(uri, name, path, replace: replace);
  }
}

/// A folder whose write waits for [gate].
class _SlowFolder extends FakeFolder {
  _SlowFolder(PickedFolder picks) : super(picks: picks);

  final Completer<void> writing = Completer<void>();
  final Completer<void> gate = Completer<void>();

  @override
  Future<String?> write(
    String uri,
    String name,
    String path, {
    required bool replace,
  }) async {
    final bytes = File(path).readAsBytesSync();
    writing.complete();
    await gate.future;
    files[name] = bytes;
    return name;
  }
}

/// A collection file that always fails to read with an I/O error.
class _Unreadable extends CollectionFile {
  _Unreadable(Directory dir) : super(() async => dir);

  @override
  Future<String?> read() async => throw const FileSystemException('I/O error');
}
