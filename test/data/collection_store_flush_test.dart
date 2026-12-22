import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../helpers/wait_for.dart';

class _Switch extends CollectionFile {
  _Switch(super.documents);

  bool failing = false;
  int writes = 0;

  @override
  Future<void> write(String text) async {
    if (failing) throw const FileSystemException('disk full');
    writes++;
    await super.write(text);
  }
}

void main() {
  late Directory temp;
  late _Switch file;
  late CollectionStore store;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('flush_test');
    file = _Switch(() async => temp);
    store = CollectionStore(file: file); // the real 500 ms delay
  });
  tearDown(() {
    store.dispose();
    temp.deleteSync(recursive: true);
  });

  test('flushChecked is true once the change is on disk', () async {
    store.mark('a', Mark.owned);
    expect(File('${temp.path}/user_data.json').existsSync(), isFalse);
    expect(await store.flushChecked(), isTrue);
    expect(
      File('${temp.path}/user_data.json').readAsStringSync(),
      contains('"a"'),
    );
  });

  test(
    'flushChecked is false when the write fails, and true after a retry',
    () async {
      store.mark('a', Mark.owned);
      file.failing = true;
      expect(await store.flushChecked(), isFalse);
      // The change is kept: asking again with a working disk saves it.
      expect(await store.flushChecked(), isFalse); // still failing
      file.failing = false;
      expect(await store.flushChecked(), isTrue);
      expect(
        File('${temp.path}/user_data.json').readAsStringSync(),
        contains('"a"'),
      );
    },
  );

  test('with nothing to write it is true, and writes nothing', () async {
    expect(await store.flushChecked(), isTrue);
    expect(file.writes, 0);
  });

  test('a second call during a failing write does not say yes', () async {
    store.mark('a', Mark.owned);
    file.failing = true;
    final first = store.flushChecked();
    final second = store.flushChecked();
    expect(await first, isFalse);
    expect(await second, isFalse);
  });

  test('a failed save is flagged and tried again by itself', () async {
    final store = CollectionStore(
      file: file,
      saveDelay: Duration.zero,
      retryDelay: const Duration(milliseconds: 20),
    );
    addTearDown(store.dispose);
    file.failing = true;
    store.mark('a', Mark.owned);
    await waitFor(() => store.saveFailed.value);

    // No tap and no change: the retry alone saves it.
    file.failing = false;
    await waitFor(() => !store.saveFailed.value);

    expect(
      File('${temp.path}/user_data.json').readAsStringSync(),
      contains('"a"'),
    );
  });

  test('flush still never throws', () async {
    store.mark('a', Mark.owned);
    file.failing = true;
    await store.flush();
  });
}
