import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/strings.dart';

const String url = 'https://example.org/catalog.json';

/// A schema 2 catalog with a field the model does not know.
const String good =
    '{"schema": 2, "version": 7, "replaced": {"old": "a"}, '
    '"mugs": [{"id": "a", "name": "Quiet Harbour", "introduced": 2000}]}';

final Uint8List sample = File('assets/catalog/sample.json').readAsBytesSync();

HttpCatalogSource source(MockClientHandler handler) =>
    HttpCatalogSource(url, newClient: () => MockClient(handler));

HttpCatalogSource serving(String body, [int status = 200]) =>
    source((_) async => http.Response(body, status));

HttpCatalogSource offline() =>
    source((_) async => throw http.ClientException('no network'));

void main() {
  late Directory temp;
  late File cached;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('catalog_test');
    cached = File('${temp.path}/catalog/catalog.json');
  });

  tearDown(() => temp.deleteSync(recursive: true));

  CatalogRepository repository(CatalogSource? from) => CatalogRepository(
    cache: CatalogCache(() async => temp),
    source: from,
    loadBundled: () async => sample,
  );

  void putCache(String body) {
    cached.parent.createSync(recursive: true);
    cached.writeAsStringSync(body);
  }

  test('publishes a good download and caches its bytes unchanged', () async {
    final state = await repository(serving(good)).load();

    expect(state.error, isNull);
    expect(state.catalog!.version, 7);
    expect(cached.readAsStringSync(), good);
    expect(cached.parent.listSync(), hasLength(1));
  });

  test('keeps the cached catalog when the client throws later', () async {
    await repository(serving(good)).load();

    final state = await repository(offline()).load();

    expect(state.catalog!.version, 7);
    expect(state.error, Strings.catalogLoadFailed);
  });

  test('shows the cached catalog before the fetch is done', () async {
    putCache(good);
    final response = Completer<http.Response>();
    final requested = Completer<void>();
    final repo = repository(
      source((_) {
        requested.complete();
        return response.future;
      }),
    );

    final done = repo.load();
    await requested.future;

    expect(repo.value.catalog!.version, 7);
    response.complete(http.Response('{"version": 8, "mugs": []}', 200));
    await done;
  });

  test('a load during a running load joins it', () async {
    var requests = 0;
    final repo = repository(
      source((_) async {
        requests++;
        return http.Response(good, 200);
      }),
    );

    await Future.wait([repo.load(), repo.load()]);
    expect(requests, 1);

    await repo.load();
    expect(requests, 2);
  });

  group('a bad download keeps the cache and gives an error:', () {
    final bad = <String, (CatalogSource, String)>{
      'empty body': (serving(''), Strings.catalogLoadFailed),
      'not JSON': (serving('<html>'), Strings.catalogLoadFailed),
      'not an object': (serving('[1, 2]'), Strings.catalogLoadFailed),
      'a bare null': (serving('null'), Strings.catalogLoadFailed),
      'no mugs list': (serving('{"version": 9}'), Strings.catalogLoadFailed),
      'no mugs': (serving('{"mugs": []}'), Strings.catalogLoadFailed),
      'no readable mug': (
        serving('{"mugs": [{"id": "a"}]}'),
        Strings.catalogLoadFailed,
      ),
      'not UTF-8': (
        source((_) async => http.Response.bytes([0xff, 0xfe, 0x00], 200)),
        Strings.catalogLoadFailed,
      ),
      'unknown schema': (
        serving('{"schema": 3, "mugs": [{"id": "b", "name": "B"}]}'),
        Strings.catalogNeedsNewApp,
      ),
      'HTTP 404': (serving(good, 404), Strings.catalogLoadFailed),
      'HTTP 500': (serving(good, 500), Strings.catalogLoadFailed),
      'a bad URL': (
        const HttpCatalogSource('http://[bad'),
        Strings.catalogLoadFailed,
      ),
    };

    for (final MapEntry(key: name, value: (from, message)) in bad.entries) {
      test(name, () async {
        const old = '{"version": 1, "mugs": [{"id": "z", "name": "Old"}]}';
        putCache(old);

        final state = await repository(from).load();

        expect(state.error, message);
        expect(state.catalog!.mugs.single.id, 'z');
        expect(cached.readAsStringSync(), old);
      });
    }
  });

  test('uses the bundled sample with no cache and a failing client', () async {
    final state = await repository(offline()).load();

    expect(state.catalog!.mugs, hasLength(12));
    expect(state.error, Strings.catalogLoadFailed);
    expect(cached.existsSync(), isFalse);
  });

  test('with no source it fetches nothing and gives no error', () async {
    final state = await repository(null).load();

    expect(state.catalog!.mugs, hasLength(12));
    expect(state.error, isNull);
  });

  test('has no catalog URL unless the build sets one', () {
    expect(AppConfig.catalogUrl, isEmpty);
  });

  test('falls back to the sample if the cache is corrupt', () async {
    for (final body in ['{"mugs": [', '[]', '{"schema": 3}', '{"mugs": []}']) {
      putCache(body);

      final state = await repository(null).load();

      expect(state.catalog!.mugs, hasLength(12), reason: body);
      expect(state.error, isNull, reason: body);
    }
  });

  test('falls back to the sample if there is no documents folder', () async {
    final repo = CatalogRepository(
      cache: CatalogCache(() async => throw const FileSystemException('gone')),
      source: serving(good),
      loadBundled: () async => sample,
    );
    final shown = <int>[];
    repo.addListener(() => shown.add(repo.value.catalog!.mugs.length));

    final state = await repo.load();

    expect(shown, [12, 1]);
    expect(state.error, isNull);
  });

  test('keeps the new catalog if the cache cannot be written', () async {
    // A file where the cache folder should be.
    File('${temp.path}/catalog').writeAsStringSync('in the way');

    final state = await repository(serving(good)).load();

    expect(state.catalog!.version, 7);
    expect(state.error, isNull);
  });

  test('a write that fails leaves the old cache whole', () async {
    const old = '{"version": 1, "mugs": [{"id": "z", "name": "Old"}]}';
    putCache(old);
    Directory('${cached.path}.part').createSync();

    final state = await repository(serving(good)).load();

    expect(state.catalog!.version, 7);
    expect(cached.readAsStringSync(), old);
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

  group('dispose during a load does not make it throw:', () {
    test('before the local copy is read', () async {
      final repo = repository(serving(good));

      final done = repo.load();
      repo.dispose();

      await expectLater(done, completes);
    });

    final answers = <String, http.Response>{
      'a good download': http.Response(good, 200),
      'a failed download': http.Response('', 500),
      'an unknown schema': http.Response('{"schema": 3}', 200),
    };

    for (final MapEntry(key: name, value: answer) in answers.entries) {
      test('while waiting for $name', () async {
        final response = Completer<http.Response>();
        final requested = Completer<void>();
        final repo = repository(
          source((_) {
            requested.complete();
            return response.future;
          }),
        );

        final done = repo.load();
        await requested.future;
        repo.dispose();
        response.complete(answer);

        await expectLater(done, completes);
      });
    }
  });

  test('keeps a non-ASCII name through fetch and cache', () async {
    const name = 'Hämärän Järvi – Öinen Ääni';
    // Bytes with no charset header, as a static file host may send them.
    final bytes = utf8.encode(
      '{"version": 7, "mugs": [{"id": "a", "name": "$name"}]}',
    );

    final fetched = await repository(
      source((_) async => http.Response.bytes(bytes, 200)),
    ).load();
    final reloaded = await repository(offline()).load();

    expect(fetched.error, isNull);
    expect(fetched.catalog!.mugs.single.name, name);
    expect(reloaded.catalog!.mugs.single.name, name);
    expect(cached.readAsBytesSync(), bytes);
  });

  test('gives up after 10 seconds by default', () {
    expect(const HttpCatalogSource(url).timeout, const Duration(seconds: 10));
  });

  test('times out and closes the client', () async {
    final client = _SilentClient();
    final from = HttpCatalogSource(
      url,
      newClient: () => client,
      timeout: const Duration(milliseconds: 10),
    );

    final state = await repository(from).load();

    expect(state.error, Strings.catalogLoadFailed);
    expect(state.catalog!.mugs, hasLength(12));
    expect(client.closed, isTrue);
  });
}

/// A server that never answers.
class _SilentClient extends http.BaseClient {
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      Completer<http.StreamedResponse>().future;

  @override
  void close() => closed = true;
}
