import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_platform.dart';
import 'package:mukihylly/data/folder_copy.dart';

/// What Dart asks of `FolderCopy.kt`, and what it makes of the answers. The
/// tests run as on Android.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = ChannelFolderCopy.defaultChannel;
  final calls = <(String, Object?)>[];
  tearDown(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, null);
  });

  void answers(Map<String, Object?> by) =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add((call.method, call.arguments));
        final answer = by[call.method];
        if (answer is Exception) throw answer;
        return answer;
      });

  test('a picked file is copied into the cache first', () async {
    answers({'openFile': 'content://a/1', 'copyIn': '/cache/u/copy.mkh'});
    expect((await pickBackupFile())!.path, '/cache/u/copy.mkh');
    expect([for (final c in calls) c.$1], ['openFile', 'copyIn']);
    expect(calls.last.$2, {'uri': 'content://a/1'});
  });

  test(
    'fetching is told while the file is copied, also when it fails',
    () async {
      final told = <bool>[];
      void note() => told.add(fetchingCopy.value);
      fetchingCopy.addListener(note);
      addTearDown(() => fetchingCopy.removeListener(note));
      answers({'openFile': 'content://a/1', 'copyIn': '/cache/u/copy.mkh'});
      await pickBackupFile();
      expect(told, [true, false]);
      told.clear();
      answers({
        'openFile': 'content://a/1',
        'copyIn': PlatformException(code: 'stalled'),
      });
      await expectLater(pickBackupFile(), throwsA(isA<PlatformException>()));
      expect(told, [true, false]);
    },
  );

  test('a closed picker gives no file', () async {
    answers({'openFile': null});
    expect(await pickBackupFile(), isNull);
    expect(calls, hasLength(1));
  });

  test('a file that cannot be fetched is an error, not "no file"', () async {
    answers({
      'openFile': 'content://a/1',
      'copyIn': PlatformException(code: 'failed'),
    });
    await expectLater(pickBackupFile(), throwsA(isA<PlatformException>()));
  });

  group('what waited from before the start', () {
    Future<LatePick?> take(Object? answer) {
      answers({'takeLate': answer, 'copyIn': '/cache/u/copy.mkh'});
      return takeLatePick();
    }

    test('a file: fetched only when asked for', () async {
      final late = await take({'kind': 'open', 'uri': 'content://a/1'});
      expect([for (final c in calls) c.$1], ['takeLate']);
      final File file = await (late! as LateOpen).open();
      expect(file.path, '/cache/u/copy.mkh');
      expect(calls.last.$2, {'uri': 'content://a/1'});
    });

    test('a saved copy, or one that was not', () async {
      for (final done in [true, false]) {
        final late = await take({'kind': 'save', 'done': done});
        expect((late! as LateSave).done, done);
        expect((late as LateSave).damaged, isFalse);
      }
    });

    test('a saved copy that may have damaged the old one', () async {
      final late = await take({'kind': 'save', 'done': false, 'damaged': true});
      expect((late! as LateSave).damaged, isTrue);
    });

    test('a folder, or one that cannot be kept', () async {
      var late = await take({
        'kind': 'folder',
        'uri': 'content://t',
        'name': 'A',
      });
      expect((late! as LateFolder).folder!.uri, 'content://t');
      expect((late as LateFolder).folder!.name, 'A');
      late = await take({'kind': 'folder'});
      expect((late! as LateFolder).folder, isNull);
    });

    test('nothing, an unknown answer, an error or no such call', () async {
      expect(await take(null), isNull);
      expect(await take({'kind': 'new'}), isNull);
      expect(await take(PlatformException(code: 'x')), isNull);
      messenger.setMockMethodCallHandler(channel, null);
      expect(await takeLatePick(), isNull);
    });
  });
}
