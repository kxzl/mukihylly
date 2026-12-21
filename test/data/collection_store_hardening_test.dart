import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';

/// Data-loss cases found in the review before the first closed test.
void main() {
  late Directory temp;
  late File saved;

  CollectionStore newStore() => CollectionStore(
    file: CollectionFile(() async => temp),
    saveDelay: Duration.zero,
    now: () => DateTime(2026, 12, 20, 12),
  );

  setUp(() {
    temp = Directory.systemTemp.createTempSync('collection_hardening');
    saved = File('${temp.path}/user_data.json');
  });

  tearDown(() => temp.deleteSync(recursive: true));

  test(
    'a file that is not valid UTF-8 is kept aside, not overwritten',
    () async {
      // A collection with one damaged byte (a flipped bit, a bad restore).
      final good = utf8.encode(
        '{"schema":2,"entries":{"a":{"mark":"owned","added":"2026-12-01"}}}',
      );
      final bytes = [...good]..[40] = 0xff;
      saved.writeAsBytesSync(bytes);

      final store = newStore();
      await store.load();
      store.mark('b', Mark.owned);
      await store.flush();

      // The damaged bytes are still on the phone, next to the new file.
      final bad = File('${temp.path}/set_aside/user_data.json.bad');
      expect(bad.existsSync(), isTrue);
      expect(bad.readAsBytesSync(), bytes);
      expect(store.keptBadFile, isTrue);
    },
  );

  test('a second bad file does not replace the first one kept aside', () async {
    saved.writeAsStringSync('first broken');
    final first = newStore();
    await first.load();
    first.mark('a', Mark.owned);
    await first.flush();

    saved.writeAsStringSync('second broken');
    await newStore().load();

    final kept = Directory('${temp.path}/set_aside')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.contains('user_data.json.bad'))
        .map((f) => f.readAsStringSync())
        .toSet();
    expect(kept, {'first broken', 'second broken'});
  });

  test('a good file is not flagged as kept aside', () async {
    saved.writeAsStringSync('{"schema":2,"entries":{}}');
    final store = newStore();
    await store.load();
    expect(store.keptBadFile, isFalse);
  });

  test('an I/O error leaves the file alone and writes nothing', () async {
    saved.writeAsStringSync(
      '{"schema":2,"entries":{"a":{"mark":"owned","added":"2026-12-01"}}}',
    );
    final file = _FlakyRead(temp, failures: 2);
    final store = CollectionStore(file: file, saveDelay: Duration.zero);
    await store.load();
    expect(store.readOnly, isTrue);
    expect(store.keptBadFile, isFalse);
    // A read-only session takes no change at all, so nothing is ever written.
    store.mark('b', Mark.owned);
    expect(store.value.entries, isEmpty);
    await store.flush();
    // The file was not moved and not replaced: the next start reads it.
    expect(Directory('${temp.path}/set_aside').existsSync(), isFalse);
    final again = newStore();
    await again.load();
    expect(again.value.entries.keys, ['a']);
  });

  test('one passing I/O error is retried and the file is read', () async {
    saved.writeAsStringSync(
      '{"schema":2,"entries":{"a":{"mark":"owned","added":"2026-12-01"}}}',
    );
    final store = CollectionStore(
      file: _FlakyRead(temp, failures: 1),
      saveDelay: Duration.zero,
    );
    await store.load();
    expect(store.readOnly, isFalse);
    expect(store.value.entries.keys, ['a']);
  });

  test('a bad file that cannot be moved aside is never written over', () async {
    saved.writeAsStringSync('broken but precious');
    final store = CollectionStore(
      file: _NoKeepBad(temp),
      saveDelay: Duration.zero,
    );
    await store.load();
    expect(store.readOnly, isTrue);
    store.mark('b', Mark.owned);
    await store.flush();
    expect(saved.readAsStringSync(), 'broken but precious');
  });

  test('entries with an unknown mark survive a save', () async {
    saved.writeAsStringSync(
      '{"schema":2,"entries":{'
      '"a":{"mark":"owned","added":"2026-12-01"},'
      '"s":{"mark":"sold","added":"2026-11-01","price":40},'
      '"x":"not an object"}}',
    );
    final store = newStore();
    await store.load();
    expect(store.value.entries.keys, ['a']);
    store.mark('b', Mark.owned);
    await store.flush();
    final entries = jsonDecode(saved.readAsStringSync())['entries'] as Map;
    expect(entries['s'], {'mark': 'sold', 'added': '2026-11-01', 'price': 40});
    expect(entries['x'], 'not an object');
    expect(entries.keys, containsAll(['a', 'b']));
    // A new mark on the same id replaces the unknown entry.
    store.mark('s', Mark.wishlist);
    await store.flush();
    final after = jsonDecode(saved.readAsStringSync())['entries'] as Map;
    expect(after['s']['mark'], 'wishlist');
  });

  test('a set-aside collection can be restored; the current one is kept', () async {
    saved.writeAsStringSync(
      '{"schema":2,"entries":{"old1":{"mark":"owned","added":"2026-12-01"},'
      '"old2":{"mark":"wishlist","added":"2026-12-01"}},"x":', // cut off
    );
    final store = newStore();
    await store.load();
    expect(store.keptBadFile, isTrue);
    // The cut-off file cannot be read back: nothing to offer.
    expect(await store.newestSetAside(), isNull);

    // A readable one (a newer app's file put aside by an older one, then read).
    Directory('${temp.path}/set_aside').createSync(recursive: true);
    File('${temp.path}/set_aside/user_data.json.bad.2').writeAsStringSync(
      '{"schema":2,"entries":{"old1":{"mark":"owned","added":"2026-12-01"},'
      '"old2":{"mark":"wishlist","added":"2026-12-01"}}}',
    );
    store.mark('new', Mark.owned);
    final aside = await store.newestSetAside();
    expect(aside, isNotNull);
    expect(aside!.state.entries.length, 2);

    await store.restoreSetAside(aside);

    expect(store.value.entries.keys.toSet(), {'old1', 'old2'});
    final onDisk = jsonDecode(saved.readAsStringSync())['entries'] as Map;
    expect(onDisk.keys.toSet(), {'old1', 'old2'});
    // The collection it replaced is the newest set-aside one now.
    final back = await store.newestSetAside();
    expect(back!.state.entries.keys, ['new']);
  });

  test('a save during replaceAll never writes at the same time', () async {
    final file = _GatedFile(temp);
    final store = CollectionStore(file: file, saveDelay: Duration.zero);
    await store.load();
    final imported = store.decode(
      '{"schema":2,"entries":{"new":{"mark":"owned","added":"2026-12-01"}}}',
    )!;
    // The import write starts and blocks on the disk.
    final replace = store.replaceAll(imported);
    await Future<void>.delayed(Duration.zero);
    expect(file.inFlight, 1);
    // A tap meanwhile schedules a save of the old collection.
    store.mark('old', Mark.owned);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    // Two writes at once share the side file and can mix.
    expect(file.maxInFlight, 1);
    file.release();
    await replace;
    await store.flush();
    expect(file.maxInFlight, 1);
    // Disk and memory agree: the import, not the stale save.
    final text = File('${temp.path}/user_data.json').readAsStringSync();
    expect(store.value.entries.keys, ['new']);
    expect((jsonDecode(text)['entries'] as Map).keys, ['new']);
  });
}

/// A collection file whose first write waits until [release].
class _GatedFile extends CollectionFile {
  _GatedFile(Directory dir) : super(() async => dir);

  final Completer<void> _gate = Completer<void>();
  int inFlight = 0;
  int maxInFlight = 0;
  bool _first = true;

  void release() => _gate.complete();

  @override
  Future<void> write(String text) async {
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    try {
      if (_first) {
        _first = false;
        await _gate.future;
      }
      await super.write(text);
    } finally {
      inFlight--;
    }
  }
}

/// Reading fails with an I/O error [failures] times, then works.
class _FlakyRead extends CollectionFile {
  _FlakyRead(Directory dir, {required this.failures}) : super(() async => dir);

  int failures;

  @override
  Future<String?> read() async {
    if (failures > 0) {
      failures--;
      throw const FileSystemException('I/O error');
    }
    return super.read();
  }
}

/// A file that cannot be moved aside.
class _NoKeepBad extends CollectionFile {
  _NoKeepBad(Directory dir) : super(() async => dir);

  @override
  Future<bool> keepBad({DateTime? at}) async => false;
}
