import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/strings.dart';

/// A schema 2 catalog with a field the model does not know.
const String good =
    '{"schema": 2, "version": 7, "replaced": {"old": "a"}, '
    '"mugs": [{"id": "a", "name": "Quiet Harbour", "introduced": 2000}]}';

final Uint8List sample = File('assets/catalog/sample.json').readAsBytesSync();

void main() {
  late Directory temp;
  late File cached;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('catalog_test');
    cached = File('${temp.path}/catalog/catalog.json');
  });

  tearDown(() => temp.deleteSync(recursive: true));

  CatalogRepository repository() => CatalogRepository(
    cache: CatalogCache(() async => temp),
    loadBundled: () async => sample,
  );

  void putCache(String body) {
    cached.parent.createSync(recursive: true);
    cached.writeAsStringSync(body);
  }

  test('has no catalog URL unless the build sets one', () {
    expect(AppConfig.catalogUrl, isEmpty);
  });

  test('falls back to the sample if the cache is corrupt', () async {
    for (final body in ['{"mugs": [', '[]', '{"schema": 3}', '{"mugs": []}']) {
      putCache(body);

      final state = await repository().load();

      expect(state.catalog!.mugs, hasLength(12), reason: body);
      expect(state.error, isNull, reason: body);
    }
  });

  test('gives an error, not a crash, if nothing can be read', () async {
    final repo = CatalogRepository(
      cache: CatalogCache(() async => temp),
      loadBundled: () async => throw FlutterError('no asset'),
    );

    final state = await repo.load();

    expect(state.catalog, isNull);
    expect(state.error, Strings.catalogLoadFailed);
  });

  test('reads the bundled asset by default', () async {
    TestWidgetsFlutterBinding.ensureInitialized();

    final state = await CatalogRepository(cache: CatalogCache(() async => temp))
        .load();

    expect(state.catalog!.mugs, hasLength(12));
  });

  group('shows the newer of the cache and the bundled catalog:', () {
    String versioned(int version, String id) =>
        '{"version": $version, "mugs": [{"id": "$id", "name": "$id"}]}';

    Future<String> shown(int cacheVersion, int bundledVersion) async {
      putCache(versioned(cacheVersion, 'cache'));
      final repo = CatalogRepository(
        cache: CatalogCache(() async => temp),
        loadBundled: () async =>
            utf8.encode(versioned(bundledVersion, 'bundled')),
      );
      return (await repo.load()).catalog!.mugs.single.id;
    }

    test('a newer cache', () async {
      expect(await shown(3, 2), 'cache');
    });

    test('a newer bundled catalog', () async {
      expect(await shown(2, 3), 'bundled');
    });

    test('the cache on a tie', () async {
      expect(await shown(2, 2), 'cache');
    });
  });

  test('uses the cache if the bundled asset is missing or broken', () async {
    putCache(good);
    final assets = <Future<Uint8List> Function()>[
      () async => throw FlutterError('no asset'),
      () async => utf8.encode('{"version": 99, "mugs": ['),
    ];

    for (final loadBundled in assets) {
      final repo = CatalogRepository(
        cache: CatalogCache(() async => temp),
        loadBundled: loadBundled,
      );

      final state = await repo.load();

      expect(state.catalog!.version, 7);
      expect(state.error, isNull);
    }
  });

  test('falls back to the sample if there is no documents folder', () async {
    final repo = CatalogRepository(
      cache: CatalogCache(() async => throw const FileSystemException('gone')),
      loadBundled: () async => sample,
    );
    final shown = <int>[];
    repo.addListener(() => shown.add(repo.value.catalog!.mugs.length));

    final state = await repo.load();

    expect(shown, [12]);
    expect(state.error, isNull);
  });

  test('a load during a running load joins it', () async {
    var reads = 0;
    final repo = CatalogRepository(
      cache: CatalogCache(() async => temp),
      loadBundled: () async {
        reads++;
        return sample;
      },
    );

    await Future.wait([repo.load(), repo.load()]);
    expect(reads, 1);
  });

  test('adopt publishes a new catalog with no error', () async {
    final repo = repository();
    await repo.load();

    repo.adopt(await CatalogRepository.parse(utf8.encode(good)));

    expect(repo.value.catalog!.version, 7);
    expect(repo.value.error, isNull);
  });

  test('dispose during a load does not make it throw', () async {
    final repo = repository();

    final done = repo.load();
    repo.dispose();

    await expectLater(done, completes);
  });

  test('keeps a non-ASCII name from the cache', () async {
    const name = 'Hämärän Järvi – Öinen Ääni';
    cached.parent.createSync(recursive: true);
    cached.writeAsBytesSync(
      utf8.encode('{"version": 7, "mugs": [{"id": "a", "name": "$name"}]}'),
    );

    final state = await repository().load();

    expect(state.catalog!.mugs.single.name, name);
  });
}
