import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';

import '../helpers/fake_host.dart';

final Uint8List sample = File('assets/catalog/sample.json').readAsBytesSync();

Uint8List list(List<String> names) => Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'schema': 1,
      'updated': '2026-12-20',
      'sponsors': [
        for (final n in names) {'name': n},
      ],
    }),
  ),
);

void main() {
  // The build with sponsoring, whatever the define says.
  setUp(() => AppConfig.debugSponsors = true);
  tearDown(() => AppConfig.debugSponsors = null);

  late Directory temp;
  late FakeHost host;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('sponsors_refresh_test');
    host = FakeHost();
  });

  tearDown(() => temp.deleteSync(recursive: true));

  CatalogRefresh refresh() => CatalogRefresh(
    repository: CatalogRepository(
      cache: CatalogCache(() async => temp),
      loadBundled: () async => sample,
    ),
    manifestUrl: manifestUrl,
    newClient: host.client,
    now: DateTime.now,
  );

  void publish(Uint8List? sponsors, {String? hash, String? etag}) {
    final catalog = catalogBytes(2);
    host.publish(
      manifestBytes(catalog: catalog, sponsors: sponsors, sponsorsHash: hash),
      catalog: catalog,
      sponsors: sponsors,
      newEtag: etag,
    );
  }

  File stored() => File('${temp.path}/catalog/sponsors.json');

  test('no sponsors entry: no request, an empty list', () async {
    publish(null);
    final r = refresh();
    await r.checkNow();
    expect(r.sponsors.isEmpty, isTrue);
    expect(host.count('sponsors.json'), 0);
    expect(stored().existsSync(), isFalse);
  });

  test('the list is fetched, checked, shown and kept on the phone', () async {
    final bytes = list(['Anna', 'Bob']);
    publish(bytes);
    final r = refresh();
    var changes = 0;
    r.addListener(() => changes++);
    final state = await r.checkNow();

    expect(state.phase, RefreshPhase.updated);
    expect(r.sponsors.names, ['Anna', 'Bob']);
    expect(changes, greaterThan(0));
    expect(stored().readAsBytesSync(), bytes);
  });

  test('works offline: a new run reads the stored list', () async {
    publish(list(['Anna']));
    await refresh().checkNow();

    host.failing['/data/manifest.json'] = 500;
    final again = refresh();
    await again.restore();
    expect(again.sponsors.names, ['Anna']);
    await again.checkNow();
    expect(again.state.phase, RefreshPhase.failed);
    expect(again.sponsors.names, ['Anna']);
  });

  test('a list with the same hash is not fetched again', () async {
    publish(list(['Anna']));
    await refresh().checkNow();
    expect(host.count('sponsors.json'), 1);

    await refresh().checkNow();
    expect(host.count('sponsors.json'), 1);
  });

  test('a new list replaces the stored one', () async {
    publish(list(['Anna']));
    await refresh().checkNow();
    publish(list(['Anna', 'Bob']), etag: '"m2"');
    final r = refresh();
    await r.checkNow();
    expect(r.sponsors.names, ['Anna', 'Bob']);
  });

  test('a list that appears behind a 304 is fetched', () async {
    publish(null);
    await refresh().checkNow();
    // Same ETag as the phone holds, but the stored manifest now names a list:
    // simulate an update of the app that starts reading it.
    publish(list(['Anna']), etag: '"m1"');
    final first = File('${temp.path}/catalog/manifest.json')
      ..writeAsBytesSync(host.files['/data/manifest.json']!);
    expect(first.existsSync(), isTrue);
    final r = refresh();
    await r.checkNow();
    expect(r.sponsors.names, ['Anna']);
  });

  group('a bad list never fails the refresh and keeps the old one', () {
    Future<void> check(void Function() breakIt) async {
      publish(list(['Anna']));
      await refresh().checkNow();
      publish(list(['Bob']), etag: '"m2"');
      breakIt();
      final r = refresh();
      await r.restore();
      final state = await r.checkNow();
      expect(state.phase, isNot(RefreshPhase.failed));
      expect(r.sponsors.names, ['Anna']);
    }

    test('a wrong hash', () async {
      await check(() => publish(list(['Bob']), hash: 'ab' * 32, etag: '"m2"'));
    });

    test('a missing file', () async {
      await check(() => host.files.remove('/data/sponsors.json'));
    });

    test('an HTTP error', () async {
      await check(() => host.failing['/data/sponsors.json'] = 500);
    });

    test('a cut-off body', () async {
      await check(() => host.cutOff.add('/data/sponsors.json'));
    });

    test('a list of another schema', () async {
      await check(() {
        final bad = Uint8List.fromList(
          utf8.encode('{"schema":2,"sponsors":[]}'),
        );
        publish(bad, etag: '"m2"');
      });
    });
  });

  test('a damaged stored list reads as empty', () async {
    stored()
      ..createSync(recursive: true)
      ..writeAsStringSync('nope');
    final r = refresh();
    await r.restore();
    expect(r.sponsors.isEmpty, isTrue);
  });
}
