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
      final bad = File('${saved.path}.bad');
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

    final kept = temp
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
