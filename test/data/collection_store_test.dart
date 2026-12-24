import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';

final DateTime today = DateTime(2026, 12, 8);

void main() {
  late Directory temp;
  late File saved;

  CollectionStore newStore({Duration delay = Duration.zero}) => CollectionStore(
    file: CollectionFile(() async => temp),
    saveDelay: delay,
    now: () => DateTime(2026, 12, 8, 15, 30),
  );

  setUp(() {
    temp = Directory.systemTemp.createTempSync('collection_test');
    saved = File('${temp.path}/user_data.json');
  });

  tearDown(() => temp.deleteSync(recursive: true));

  group('marks', () {
    test('mark and unmark', () {
      final store = newStore();
      store.mark('a', Mark.owned);
      store.mark('b', Mark.wishlist);

      expect(store.value.isOwned('a'), isTrue);
      expect(store.value.isOwned('b'), isFalse);
      expect(store.value.isWishlisted('b'), isTrue);
      expect(store.value.ownedIds, ['a']);
      expect(store.value.wishlistIds, ['b']);
      expect(store.value.entryOf('a')!.added, today);

      store.unmark('a');
      expect(store.value.isOwned('a'), isFalse);
      expect(store.value.markOf('a'), isNull);
      expect(store.value.ownedCount, 0);
    });

    test('toggle sets and clears a mark', () {
      final store = newStore();
      store.toggle('a', Mark.owned);
      expect(store.value.isOwned('a'), isTrue);
      store.toggle('a', Mark.wishlist);
      expect(store.value.markOf('a'), Mark.wishlist);
      store.toggle('a', Mark.wishlist);
      expect(store.value.markOf('a'), isNull);
    });

    test('a changed mark sets the date again; the same mark does not', () {
      final store = newStore();
      store.value = CollectionState(
        entries: {
          'a': CollectionEntry(
            mark: Mark.wishlist,
            added: DateTime(2026, 1, 2),
          ),
        },
      );
      store.mark('a', Mark.wishlist);
      expect(store.value.entryOf('a')!.added, DateTime(2026, 1, 2));
      store.mark('a', Mark.owned);
      expect(store.value.entryOf('a')!.added, today);
    });

    test('value and copies belong to marked mugs; wishlist has no copies', () {
      final store = newStore();
      store.setValue('a', 30);
      store.setDuplicates('a', 2);
      expect(store.value.entryOf('a'), isNull);

      store.mark('a', Mark.owned);
      store.setValue('a', 30);
      store.setDuplicates('a', 2);
      expect(store.value.entryOf('a')!.value, 30);
      expect(store.value.entryOf('a')!.copies, 3);

      store.setDuplicates('a', 500);
      expect(
        store.value.entryOf('a')!.duplicates,
        CollectionEntry.maxDuplicates,
      );
      store.setValue('a', -1);
      expect(store.value.entryOf('a')!.value, 30);
      store.setValue('a', null);
      expect(store.value.entryOf('a')!.value, isNull);

      store.mark('a', Mark.wishlist);
      expect(store.value.entryOf('a')!.copies, 0);
    });

    test('owned to wishlist and back keeps value, copies and first date', () {
      var clock = DateTime(2026, 3, 1, 9);
      final store = CollectionStore(
        file: CollectionFile(() async => temp),
        now: () => clock,
      );
      addTearDown(store.dispose);
      store.mark('a', Mark.owned);
      store.setValue('a', 40);
      store.setDuplicates('a', 2);
      clock = DateTime(2026, 4, 5);
      store.mark('a', Mark.wishlist);
      clock = DateTime(2026, 5, 6);
      store.mark('a', Mark.owned);
      final e = store.value.entryOf('a')!;
      expect(e.value, 40);
      expect(e.duplicates, 2);
      expect(e.added, DateTime(2026, 3, 1));
      store.mark('a', Mark.wishlist);
      expect(store.value.entryOf('a')!.value, 40);
      expect(store.value.entryOf('a')!.copies, 0);
      store.unmark('a');
      expect(store.value.entryOf('a'), isNull);
    });

    test('setValue keeps the currency it was typed in', () {
      final store = newStore();
      store.mark('a', Mark.owned);
      store.setValue('a', 40);
      expect(store.value.entryOf('a')!.currency, 'EUR');
      store.setValue('a', 450, currency: 'NOK');
      expect(store.value.entryOf('a')!.value, 450);
      expect(store.value.entryOf('a')!.currency, 'NOK');
      store.setValue('a', 460, currency: '');
      expect(store.value.entryOf('a')!.value, 450);
      store.setValue('a', null);
      expect(store.value.entryOf('a')!.value, isNull);
      expect(store.value.entryOf('a')!.currency, 'EUR');
    });

    test('setNote saves, clears blank text, and needs a mark', () {
      final store = newStore();
      store.setNote('a', 'hello');
      expect(store.value.entryOf('a'), isNull);
      store.mark('a', Mark.wishlist);
      store.setNote('a', 'Find it in Helsinki');
      expect(store.value.entryOf('a')!.note, 'Find it in Helsinki');
      var heard = 0;
      store.addListener(() => heard++);
      store.setNote('a', 'Find it in Helsinki'); // no change
      expect(heard, 0);
      store.setNote('a', '  ');
      expect(store.value.entryOf('a')!.note, isNull);
      store.setNote('a', 'x' * 5000);
      expect(
        store.value.entryOf('a')!.note!.length,
        CollectionEntry.maxNoteLength,
      );
      store.setNote('a', null);
      expect(store.value.entryOf('a')!.note, isNull);
    });

    test('owned to wishlist keeps copies, value, currency, date and note', () {
      var clock = DateTime(2026, 3, 1, 9);
      final store = CollectionStore(
        file: CollectionFile(() async => temp),
        now: () => clock,
      );
      addTearDown(store.dispose);
      store.mark('a', Mark.owned);
      store.setValue('a', 450, currency: 'NOK');
      store.setDuplicates('a', 3);
      store.setNote('a', 'from Anna');
      clock = DateTime(2026, 4, 5);
      store.mark('a', Mark.wishlist);
      final w = store.value.entryOf('a')!;
      expect(w.mark, Mark.wishlist);
      expect(w.value, 450);
      expect(w.currency, 'NOK');
      expect(w.duplicates, 3);
      expect(w.note, 'from Anna');
      expect(w.added, DateTime(2026, 3, 1));
      expect(w.copies, 0);
      clock = DateTime(2026, 5, 6);
      store.mark('a', Mark.owned);
      final o = store.value.entryOf('a')!;
      expect(o.value, 450);
      expect(o.currency, 'NOK');
      expect(o.copies, 4);
      expect(o.note, 'from Anna');
      expect(o.added, DateTime(2026, 3, 1));
    });

    test(
      'a wishlist mug keeps its data through a save and a restart',
      () async {
        final store = newStore();
        store.mark('a', Mark.owned);
        store.setValue('a', 450, currency: 'NOK');
        store.setDuplicates('a', 3);
        store.setNote('a', 'line one\nline two');
        store.mark('a', Mark.wishlist);
        await store.flush();

        final onDisk =
            (jsonDecode(saved.readAsStringSync()) as Map)['entries']['a']
                as Map;
        expect(onDisk, {
          'mark': 'wishlist',
          'value': 450,
          'currency': 'NOK',
          'duplicates': 3,
          'added': '2026-12-08',
          'everOwned': true,
          'note': 'line one\nline two',
        });

        final again = newStore();
        await again.load();
        final w = again.value.entryOf('a')!;
        expect(w.mark, Mark.wishlist);
        expect(w.value, 450);
        expect(w.currency, 'NOK');
        expect(w.duplicates, 3);
        expect(w.note, 'line one\nline two');
        again.mark('a', Mark.owned);
        expect(again.value.entryOf('a')!.copies, 4);
        expect(again.value.entryOf('a')!.value, 450);
      },
    );

    test('a file from before currencies and notes still loads', () async {
      // The shape the app wrote before values carried a currency.
      saved.writeAsStringSync(
        jsonEncode({
          'schema': 1,
          'entries': {
            'old-owned': {
              'mark': 'owned',
              'value': 35,
              'duplicates': 2,
              'added': '2026-11-20',
            },
            'old-wish': {
              'mark': 'wishlist',
              'value': 12.5,
              'duplicates': 1,
              'added': '2026-11-21',
              'everOwned': true,
            },
            'bare': {'mark': 'owned', 'added': '2026-11-22'},
          },
          'settings': {'theme': 'dark', 'currency': 'NOK'},
        }),
      );
      final store = newStore();
      await store.load();
      expect(store.value.loaded, isTrue);
      expect(
        File('${temp.path}/set_aside/user_data.json.bad').existsSync(),
        isFalse,
      );
      final owned = store.value.entryOf('old-owned')!;
      expect(owned.value, 35);
      expect(owned.currency, 'EUR');
      expect(owned.copies, 3);
      expect(owned.note, isNull);
      expect(owned.added, DateTime(2026, 11, 20));
      final wish = store.value.entryOf('old-wish')!;
      expect(wish.mark, Mark.wishlist);
      expect(wish.value, 12.5);
      expect(wish.currency, 'EUR');
      expect(wish.duplicates, 1);
      expect(store.value.entryOf('bare')!.value, isNull);
      expect(store.value.settings.currency, DisplayCurrency.nok);

      // Saving it again adds the currency to values and nothing else.
      store.setNote('bare', 'hi');
      await store.flush();
      final entries =
          (jsonDecode(saved.readAsStringSync()) as Map)['entries'] as Map;
      expect(entries['old-owned']['currency'], 'EUR');
      expect(entries['old-owned']['value'], 35);
      expect(entries['bare'].containsKey('currency'), isFalse);
      expect(entries['bare']['note'], 'hi');
    });

    test('the owned flag survives a restart', () async {
      final store = newStore();
      store.mark('a', Mark.owned);
      store.mark('a', Mark.wishlist);
      await store.flush();
      final again = newStore();
      await again.load();
      expect(again.value.entryOf('a')!.everOwned, isTrue);
    });

    test('restore puts an unmarked entry back exactly as it was', () async {
      final store = newStore();
      final full = CollectionEntry(
        mark: Mark.owned,
        added: DateTime(2025, 3, 4),
        value: 42.5,
        currency: 'NOK',
        duplicates: 2,
        everOwned: true,
        note: 'From the flea market',
        extra: const {'future': 'kept'},
      );
      store.value = CollectionState(entries: {'a': full, 'b': full});
      // Any change makes the store write its file.
      store.updateSettings((s) => s.copyWith(sort: SortOrder.year));
      await store.flush();
      final before = saved.readAsStringSync();

      store.unmark('a');
      expect(store.value.entryOf('a'), isNull);
      store.restore('a', full);

      expect(store.value.entryOf('a'), full);
      expect(store.value.entryOf('a')!.copies, 3);
      await store.flush();
      expect(jsonDecode(saved.readAsStringSync()), jsonDecode(before));
    });

    test('restore does not overwrite a mark made since the removal', () {
      final store = newStore();
      final old = CollectionEntry(
        mark: Mark.owned,
        added: DateTime(2025, 3, 4),
        value: 9,
      );
      store.value = CollectionState(entries: {'a': old});
      store.unmark('a');
      store.mark('a', Mark.wishlist);
      final newer = store.value.entryOf('a');

      store.restore('a', old);

      expect(store.value.entryOf('a'), newer);
    });

    test('listeners hear each change', () {
      final store = newStore();
      var heard = 0;
      store.addListener(() => heard++);
      store.mark('a', Mark.owned);
      store.mark('a', Mark.owned); // no change
      store.unmark('a');
      store.unmark('a'); // no change
      store.updateSettings((s) => s.copyWith(sort: SortOrder.year));
      store.updateSettings((s) => s.copyWith(sort: SortOrder.year)); // same
      expect(heard, 3);
    });
  });

  group('settings', () {
    test('defaults match the text on the Settings screen', () {
      const s = AppSettings();
      expect(s.theme, ThemeSetting.system);
      expect(s.motion, MotionSetting.system);
      expect(s.clear, ClearSetting.system);
      expect(s.homeView, HomeView.shelf);
      expect(s.sort, SortOrder.name);
      expect(s.currency, DisplayCurrency.eur);
      expect(s.scenery, AppSettings.randomScenery);
    });

    test('a bad field falls back alone', () {
      final s = AppSettings.fromJson({
        'theme': 'dark',
        'motion': 'wobbly',
        'clear': 1,
        'currency': 'NOK',
        'sort': 7,
      });
      expect(s.theme, ThemeSetting.dark);
      expect(s.motion, MotionSetting.system);
      expect(s.clear, ClearSetting.system);
      expect(s.currency, DisplayCurrency.nok);
      expect(s.sort, SortOrder.name);
    });
  });

  group('file', () {
    test('a round trip keeps marks, settings and unknown fields', () async {
      final store = newStore();
      store.mark('a', Mark.owned);
      store.setValue('a', 12.5);
      store.setDuplicates('a', 1);
      store.mark('gone-from-catalog', Mark.wishlist);
      store.updateSettings(
        (s) => s.copyWith(
          theme: ThemeSetting.dark,
          motion: MotionSetting.reduced,
          clear: ClearSetting.clear,
          homeView: HomeView.missing,
          sort: SortOrder.series,
          currency: DisplayCurrency.sek,
          scenery: 'night-porch',
          sceneStyle: SceneStyleSet.both,
        ),
      );
      await store.flush();

      // A newer app wrote a field this one does not know.
      final json = jsonDecode(saved.readAsStringSync()) as Map<String, dynamic>;
      expect(json['schema'], 2);
      json['entries']['a']['sticker'] = 'keep me';
      saved.writeAsStringSync(jsonEncode(json));

      final again = newStore();
      await again.load();
      expect(again.value.loaded, isTrue);
      expect(again.value.entries.keys, {'a', 'gone-from-catalog'});
      expect(again.value.entryOf('a')!.value, 12.5);
      expect(again.value.entryOf('a')!.duplicates, 1);
      expect(again.value.markOf('gone-from-catalog'), Mark.wishlist);
      expect(again.value.settings, store.value.settings);
      expect(again.value.settings.scenery, 'night-porch');

      again.setDuplicates('a', 2);
      await again.flush();
      expect(
        (jsonDecode(saved.readAsStringSync())
            as Map)['entries']['a']['sticker'],
        'keep me',
      );
    });

    test('the file is written whole, with no part file left', () async {
      final store = newStore();
      store.mark('a', Mark.owned);
      await store.flush();
      expect(saved.existsSync(), isTrue);
      expect(File('${saved.path}.part').existsSync(), isFalse);
    });

    test('a missing file gives defaults and writes nothing', () async {
      final store = newStore();
      await store.load();
      expect(store.value.loaded, isTrue);
      expect(store.value.entries, isEmpty);
      expect(store.value.settings, const AppSettings());
      await store.flush();
      expect(saved.existsSync(), isFalse);
    });

    for (final text in [
      '{not json',
      '',
      '[]',
      '{"entries": {}}',
      '{"schema": 99, "entries": {"a": {"mark": "owned"}}}',
    ]) {
      test('a bad file gives defaults and is kept aside: $text', () async {
        saved.writeAsStringSync(text);
        final store = newStore();
        await store.load();
        expect(store.value.loaded, isTrue);
        expect(store.value.entries, isEmpty);
        expect(store.value.settings, const AppSettings());
        expect(
          File('${temp.path}/set_aside/user_data.json.bad').readAsStringSync(),
          text,
        );

        store.mark('a', Mark.owned);
        await store.flush();
        expect(saved.existsSync(), isTrue);
      });
    }

    test('a bad entry is skipped and the rest are kept', () async {
      saved.writeAsStringSync(
        jsonEncode({
          'schema': 1,
          'entries': {
            'ok': {'mark': 'owned', 'added': '2026-01-02', 'duplicates': 2},
            'no-mark': {'value': 3},
            'odd-mark': {'mark': 'sold'},
            'not-a-map': 5,
            'sloppy': {
              'mark': 'wishlist',
              'added': '2026-02-31',
              'value': 'lots',
              'duplicates': 'two',
            },
          },
          'settings': 'dark',
        }),
      );
      final store = newStore();
      await store.load();
      expect(store.value.entries.keys, {'ok', 'sloppy'});
      expect(store.value.entryOf('ok')!.added, DateTime(2026, 1, 2));
      expect(store.value.entryOf('ok')!.copies, 3);
      final sloppy = store.value.entryOf('sloppy')!;
      expect(sloppy.added, today);
      expect(sloppy.value, isNull);
      expect(sloppy.duplicates, 0);
      expect(store.value.settings, const AppSettings());
      expect(
        File('${temp.path}/set_aside/user_data.json.bad').existsSync(),
        isFalse,
      );
    });

    testWidgets('a burst of changes is one write after the delay', (
      tester,
    ) async {
      final writes = <String>[];
      final store = CollectionStore(
        file: _RecordingFile(writes),
        saveDelay: const Duration(milliseconds: 40),
      );
      store.mark('a', Mark.owned);
      store.mark('b', Mark.owned);
      store.unmark('a');
      // Fake time: the save timer fires exactly when the test says so, however
      // busy the machine is.
      await tester.pump(const Duration(milliseconds: 10));
      expect(writes, isEmpty);
      await tester.pump(const Duration(milliseconds: 150));
      expect(writes, hasLength(1));
      expect((jsonDecode(writes.single) as Map)['entries'].keys, ['b']);
    });

    test('flush writes at once, and only when something changed', () async {
      final writes = <String>[];
      final store = CollectionStore(
        file: _RecordingFile(writes),
        saveDelay: const Duration(days: 1),
      );
      await store.flush();
      expect(writes, isEmpty);
      store.mark('a', Mark.owned);
      await store.flush();
      await store.flush();
      expect(writes, hasLength(1));
      store.dispose();
    });

    test(
      'a failed write does not throw and is retried at the next change',
      () async {
        final file = _RecordingFile([], failing: true);
        final store = CollectionStore(file: file, saveDelay: Duration.zero);
        store.mark('a', Mark.owned);
        await store.flush();
        expect(file.writes, isEmpty);

        file.failing = false;
        await store.flush();
        expect(file.writes, hasLength(1));
      },
    );
  });

  group('owned since', () {
    test('a new owned mug shows the day added until it is edited', () {
      final store = newStore()..mark('a', Mark.owned);
      expect(store.value.entryOf('a')!.since, const OwnedSince.app());
    });

    test('setOwnedSince changes only the owned date, never added', () {
      final store = newStore()..mark('a', Mark.owned);
      store.setOwnedSince('a', OwnedSince.exact(DateTime(2012, 5, 6)));
      var e = store.value.entryOf('a')!;
      expect(e.since, OwnedSince.exact(DateTime(2012, 5, 6)));
      expect(e.added, today);
      store.setOwnedSince('a', const OwnedSince.inYear(2000));
      expect(store.value.entryOf('a')!.since, const OwnedSince.inYear(2000));
      store.setOwnedSince('a', const OwnedSince.unknown());
      e = store.value.entryOf('a')!;
      expect(e.since, const OwnedSince.unknown());
      expect(e.added, today);
    });

    test('a mug that is not owned or not marked is left alone', () {
      final store = newStore()..mark('w', Mark.wishlist);
      store.setOwnedSince('w', const OwnedSince.inYear(2000));
      store.setOwnedSince('none', const OwnedSince.inYear(2000));
      expect(store.value.entryOf('w')!.since, const OwnedSince.app());
      expect(store.value.entryOf('none'), isNull);
    });

    test('a future day is cut to today, a year out of range is refused', () {
      final store = newStore()..mark('a', Mark.owned);
      store.setOwnedSince('a', OwnedSince.exact(DateTime(2030)));
      expect(store.value.entryOf('a')!.since, OwnedSince.exact(today));
      store.setOwnedSince('a', const OwnedSince.inYear(1980));
      store.setOwnedSince('a', const OwnedSince.inYear(2027));
      expect(store.value.entryOf('a')!.since, OwnedSince.exact(today));
    });

    test('the same value is not a change', () {
      final store = newStore()..mark('a', Mark.owned);
      store.setOwnedSince('a', const OwnedSince.unknown());
      final revision = store.dataRevision;
      store.setOwnedSince('a', const OwnedSince.unknown());
      expect(store.dataRevision, revision);
    });

    test('it moves with the mug between owned and wishlist', () {
      final store = newStore()..mark('a', Mark.owned);
      store.setOwnedSince('a', const OwnedSince.inYear(2005));
      store.mark('a', Mark.wishlist);
      store.mark('a', Mark.owned);
      expect(store.value.entryOf('a')!.since, const OwnedSince.inYear(2005));
    });

    test(
      'the file is schema 2 and the owned date is saved and loaded',
      () async {
        final store = newStore()
          ..mark('a', Mark.owned)
          ..mark('b', Mark.owned);
        store.setOwnedSince('a', OwnedSince.exact(DateTime(2012, 5, 6)));
        await store.flush();
        final json =
            jsonDecode(saved.readAsStringSync()) as Map<String, dynamic>;
        expect(json['schema'], 2);
        expect(json['entries']['a']['ownedSince'], '2012-05-06');
        expect(json['entries']['b'].containsKey('ownedSince'), isFalse);

        final again = newStore();
        await again.load();
        expect(
          again.value.entryOf('a')!.since,
          OwnedSince.exact(DateTime(2012, 5, 6)),
        );
        expect(again.value.entryOf('b')!.since, const OwnedSince.app());
      },
    );

    test('a schema 1 file loads: every date stays, as an app date', () async {
      saved.writeAsStringSync(
        jsonEncode({
          'schema': 1,
          'entries': {
            'a': {'mark': 'owned', 'added': '2026-03-04', 'duplicates': 1},
          },
        }),
      );
      final store = newStore();
      await store.load();
      expect(
        File('${temp.path}/set_aside/user_data.json.bad').existsSync(),
        isFalse,
      );
      final e = store.value.entryOf('a')!;
      expect(e.added, DateTime(2026, 3, 4));
      expect(e.since, const OwnedSince.app());
      expect(e.duplicates, 1);
      // The next save writes schema 2 and keeps the date.
      store.setDuplicates('a', 2);
      await store.flush();
      final json = jsonDecode(saved.readAsStringSync()) as Map<String, dynamic>;
      expect(json['schema'], 2);
      expect(json['entries']['a']['added'], '2026-03-04');
    });

    test('schema 0 and schema 3 are not read', () {
      final store = newStore();
      expect(store.decode('{"schema":0,"entries":{}}'), isNull);
      expect(store.decode('{"schema":3,"entries":{}}'), isNull);
      expect(store.decode('{"schema":2,"entries":{}}'), isNotNull);
    });
  });
}

/// Keeps what is written in memory instead of on disk.
class _RecordingFile extends CollectionFile {
  _RecordingFile(this.writes, {this.failing = false})
    : super(() async => Directory.systemTemp);

  final List<String> writes;
  bool failing;

  @override
  Future<void> write(String text) async {
    if (failing) throw const FileSystemException('disk full');
    writes.add(text);
  }
}
