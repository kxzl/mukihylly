import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/data/download_failure.dart';
import 'package:mukihylly/strings.dart';

import '../helpers/fake_catalog.dart';
import '../helpers/fake_host.dart';
import '../helpers/wait_for.dart';

final Uint8List sample = File('assets/catalog/sample.json').readAsBytesSync();

const String old = '{"version": 1, "mugs": [{"id": "z", "name": "Old"}]}';

void main() {
  // About the pictures: the build that has them, whatever the define says.
  setUp(() => AppConfig.debugCatalogPictures = true);
  tearDown(() => AppConfig.debugCatalogPictures = null);

  test('a file the manifest names comes over https only', () {
    final refresh = CatalogRefresh(
      repository: fakeRepository(),
      manifestUrl: 'https://example.org/data/manifest.json',
    );
    expect(
      refresh.resolveUrl('catalog.json').toString(),
      'https://example.org/data/catalog.json',
    );
    for (final url in ['http://example.org/c.json', 'ftp://example.org/c']) {
      expect(() => refresh.resolveUrl(url), throwsFormatException, reason: url);
    }
    // A host on this machine, for development.
    expect(refresh.resolveUrl('http://127.0.0.1:8000/c').scheme, 'http');
  });

  late Directory temp;
  late File cached;
  late FakeHost host;
  late DateTime clock;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('refresh_test');
    cached = File('${temp.path}/catalog/catalog.json');
    host = FakeHost();
    clock = DateTime.utc(2026, 12, 8, 9);
  });

  tearDown(() => temp.deleteSync(recursive: true));

  CatalogRepository repository() => CatalogRepository(
    cache: CatalogCache(() async => temp),
    loadBundled: () async => sample,
  );

  CatalogRefresh refreshFor(
    CatalogRepository repo, {
    http.Client Function()? client,
    String url = manifestUrl,
    Duration timeout = const Duration(seconds: 10),
  }) => CatalogRefresh(
    repository: repo,
    manifestUrl: url,
    newClient: client ?? host.client,
    now: () => clock,
    manifestTimeout: timeout,
    downloadTimeout: timeout,
  );

  void putCache(String body) {
    cached.parent.createSync(recursive: true);
    cached.writeAsStringSync(body);
  }

  /// Publishes catalog version 2 and its manifest.
  Uint8List publishV2({bool? imagesEnabled, String? hash}) {
    final catalog = catalogBytes(2);
    host.publish(
      manifestBytes(
        catalog: catalog,
        imagesEnabled: imagesEnabled,
        catalogHash: hash,
      ),
      catalog: catalog,
    );
    return catalog;
  }

  group('a good manifest and catalog', () {
    test('update the cache and publish the new catalog', () async {
      final catalog = publishV2();
      final repo = repository();
      await repo.load();
      final refresh = refreshFor(repo);

      final state = await refresh.checkNow();

      expect(state.phase, RefreshPhase.updated);
      expect(state.updated, '2026-12-02');
      expect(repo.value.catalog!.mugs.single.id, 'new-mug');
      expect(repo.value.error, isNull);
      expect(cached.readAsBytesSync(), catalog);
      expect(File('${temp.path}/catalog/manifest.json').existsSync(), isTrue);
    });

    test('are not fetched when the shown catalog is as new', () async {
      host.publish(manifestBytes(version: 1, catalog: catalogBytes(1)));
      final repo = repository();
      await repo.load();

      final state = await refreshFor(repo).checkNow();

      expect(state.phase, RefreshPhase.upToDate);
      expect(host.count('.json'), 1);
    });

    test('resolve the catalog URL against the manifest URL', () async {
      publishV2();
      final repo = repository();
      await repo.load();

      await refreshFor(repo).checkNow();

      expect(host.requests, [
        'GET /data/manifest.json',
        'GET /data/catalog.v2.json',
      ]);
    });
  });

  group('a bad answer keeps the old cache and gives an error:', () {
    final cases = <String, void Function(FakeHost)>{
      'a hash that does not match': (h) {
        final catalog = catalogBytes(2);
        h.publish(
          manifestBytes(catalog: catalog, catalogHash: sha256Of([1, 2, 3])),
          catalog: catalog,
        );
      },
      'a cut-off catalog body': (h) {
        final catalog = catalogBytes(2);
        h.publish(manifestBytes(catalog: catalog), catalog: catalog);
        h.cutOff.add('/data/catalog.v2.json');
      },
      'an unreadable manifest': (h) =>
          h.publish(Uint8List.fromList(utf8.encode('<html>'))),
      'a manifest that is not an object': (h) =>
          h.publish(Uint8List.fromList(utf8.encode('[1]'))),
      'a manifest with no catalog file': (h) => h.publish(
        Uint8List.fromList(utf8.encode('{"schema": 1, "files": {}}')),
      ),
      'a manifest with a bad hash field': (h) => h.publish(
        Uint8List.fromList(
          utf8.encode(
            '{"files": {"catalog": {"url": "c.json", "sha256": "abc"}}}',
          ),
        ),
      ),
      'a manifest with a URL that is not a web address': (h) => h.publish(
        Uint8List.fromList(
          utf8.encode(
            '{"version": 2, "files": {"catalog": '
            '{"url": "file:///etc/passwd", "sha256": "${sha256Of([1])}"}}}',
          ),
        ),
      ),
      'a catalog with no mugs': (h) {
        final catalog = Uint8List.fromList(
          utf8.encode('{"version": 2, "mugs": []}'),
        );
        h.publish(manifestBytes(catalog: catalog), catalog: catalog);
      },
      'a catalog that is not JSON': (h) {
        final catalog = Uint8List.fromList(utf8.encode('<html>'));
        h.publish(manifestBytes(catalog: catalog), catalog: catalog);
      },
      'an HTTP error on the manifest': (h) {
        publishV2();
        h.failing['/data/manifest.json'] = 500;
      },
      'an HTTP error on the catalog': (h) {
        publishV2();
        h.failing['/data/catalog.v2.json'] = 503;
      },
      'a missing catalog file': (h) {
        publishV2();
        h.files.remove('/data/catalog.v2.json');
      },
    };

    for (final MapEntry(key: name, value: setUpHost) in cases.entries) {
      test(name, () async {
        setUpHost(host);
        putCache(old);
        final repo = repository();
        await repo.load();
        final refresh = refreshFor(repo);

        final state = await refresh.checkNow();

        expect(state.phase, RefreshPhase.failed);
        expect(state.error, Strings.catalogLoadFailed);
        expect(repo.value.catalog!.mugs.single.id, 'z');
        expect(cached.readAsStringSync(), old);
        expect(refresh.state.phase, RefreshPhase.failed);
      });
    }

    test('an unknown manifest schema says to update the app', () async {
      final catalog = catalogBytes(2);
      host.publish(
        manifestBytes(catalog: catalog, schema: 2),
        catalog: catalog,
      );
      putCache(old);
      final repo = repository();
      await repo.load();

      final state = await refreshFor(repo).checkNow();

      expect(state.phase, RefreshPhase.failed);
      expect(state.error, Strings.catalogNeedsNewApp);
      expect(cached.readAsStringSync(), old);
      expect(host.count('catalog.v2.json'), 0);
    });

    test('an unknown catalog schema says to update the app', () async {
      final catalog = catalogBytes(2, schema: 3);
      host.publish(manifestBytes(catalog: catalog), catalog: catalog);
      putCache(old);
      final repo = repository();
      await repo.load();

      final state = await refreshFor(repo).checkNow();

      expect(state.error, Strings.catalogNeedsNewApp);
      expect(repo.value.catalog!.mugs.single.id, 'z');
      expect(cached.readAsStringSync(), old);
    });

    test('an unknown catalog schema is downloaded once a day only', () async {
      final catalog = catalogBytes(2, schema: 3);
      host.publish(manifestBytes(catalog: catalog), catalog: catalog);
      final repo = repository();
      await repo.load();
      await refreshFor(repo).checkDaily();

      await refreshFor(repo).checkDaily();
      expect(host.count('catalog.v2.json'), 1);

      clock = clock.add(const Duration(hours: 25));
      await refreshFor(repo).checkDaily();
      expect(host.count('catalog.v2.json'), 2, reason: 'not hidden by a 304');
    });

    test('a client that throws', () async {
      putCache(old);
      final repo = repository();
      await repo.load();
      final refresh = refreshFor(
        repo,
        client: () => throw http.ClientException('no network'),
      );

      final state = await refresh.checkNow();

      expect(state.error, Strings.catalogLoadFailed);
      expect(state.failure, DownloadFailure.offline);
      expect(cached.readAsStringSync(), old);
    });

    test('a server error is not a connection failure', () async {
      host.failing['/data/manifest.json'] = 500;
      final repo = repository();
      await repo.load();

      final state = await refreshFor(repo).checkNow();

      expect(state.failure, DownloadFailure.other);
    });

    test('a bad manifest URL', () async {
      final repo = repository();
      await repo.load();

      final state = await refreshFor(repo, url: 'http://[bad').checkNow();

      expect(state.error, Strings.catalogLoadFailed);
    });

    test(
      'a failed check is not counted, so the next start tries again',
      () async {
        host.failing['/data/manifest.json'] = 500;
        final repo = repository();
        await repo.load();
        final refresh = refreshFor(repo);
        await refresh.checkDaily();

        host.failing.clear();
        publishV2();
        final state = await refresh.checkDaily();

        expect(state.phase, RefreshPhase.updated);
      },
    );
  });

  group('a bad manifest still keeps the last good one', () {
    test('and its kill switch', () async {
      publishV2(imagesEnabled: false);
      final repo = repository();
      await repo.load();
      await refreshFor(repo).checkNow();

      host.publish(Uint8List.fromList(utf8.encode('garbage')), newEtag: '"m2"');
      final refresh = refreshFor(repository());
      await refresh.checkNow();

      expect(refresh.state.phase, RefreshPhase.failed);
      expect(refresh.imagesEnabled, isFalse);
    });
  });

  group('the once-a-day limit', () {
    test('a 304 downloads nothing', () async {
      publishV2();
      final repo = repository();
      await repo.load();
      final refresh = refreshFor(repo);
      await refresh.checkNow();

      final state = await refresh.checkNow();

      expect(state.phase, RefreshPhase.upToDate);
      expect(host.requests, [
        'GET /data/manifest.json',
        'GET /data/catalog.v2.json',
        'GET /data/manifest.json if-none-match="m1"',
      ]);
    });

    test('a second check inside 24 hours makes no request', () async {
      publishV2();
      final repo = repository();
      await repo.load();
      final refresh = refreshFor(repo);
      await refresh.checkDaily();
      final before = host.requests.length;

      clock = clock.add(const Duration(hours: 23, minutes: 59));
      await refresh.checkDaily();
      // A new run of the app reads the stored time, not a memory.
      await refreshFor(repo).checkDaily();

      expect(host.requests.length, before);
    });

    test('a check after 24 hours asks with the stored ETag', () async {
      publishV2();
      final repo = repository();
      await repo.load();
      final refresh = refreshFor(repo);
      await refresh.checkDaily();

      clock = clock.add(const Duration(hours: 24));
      final state = await refresh.checkDaily();

      expect(state.phase, RefreshPhase.upToDate);
      expect(host.requests.last, 'GET /data/manifest.json if-none-match="m1"');
    });

    test('Check now ignores the limit', () async {
      publishV2();
      final repo = repository();
      await repo.load();
      final refresh = refreshFor(repo);
      await refresh.checkDaily();
      final before = host.requests.length;

      await refresh.checkNow();

      expect(host.requests.length, before + 1);
    });

    test('a clock that went back does not block the check', () async {
      publishV2();
      final repo = repository();
      await repo.load();
      final refresh = refreshFor(repo);
      await refresh.checkDaily();

      clock = clock.subtract(const Duration(days: 3));
      await refresh.checkDaily();

      expect(host.count('manifest.json'), 2);
    });

    test('a new manifest after 24 hours updates the catalog', () async {
      publishV2();
      final repo = repository();
      await repo.load();
      final refresh = refreshFor(repo);
      await refresh.checkDaily();

      final next = catalogBytes(3, id: 'third');
      host.publish(
        manifestBytes(version: 3, catalog: next),
        catalog: next,
        version: 3,
        newEtag: '"m2"',
      );
      clock = clock.add(const Duration(days: 1));
      final state = await refresh.checkDaily();

      expect(state.updated, '2026-12-03');
      expect(repo.value.catalog!.mugs.single.id, 'third');
    });

    test(
      'a catalog that failed is fetched again, not hidden by a 304',
      () async {
        publishV2();
        host.failing['/data/catalog.v2.json'] = 500;
        final repo = repository();
        await repo.load();
        final refresh = refreshFor(repo);
        await refresh.checkNow();
        host.failing.clear();

        final state = await refresh.checkNow();

        expect(state.phase, RefreshPhase.updated);
        expect(
          host.requests.where((r) => r.contains('if-none-match')),
          isEmpty,
        );
      },
    );

    test('with no manifest URL a daily check does nothing', () async {
      final repo = repository();
      final refresh = refreshFor(repo, url: '');

      final state = await refresh.checkDaily();

      expect(state.phase, RefreshPhase.idle);
      expect(host.requests, isEmpty);
    });

    test('with no manifest URL Check now says so', () async {
      final repo = repository();

      final state = await refreshFor(repo, url: '').checkNow();

      expect(state.error, Strings.catalogNoSource);
    });

    test('a call during a running check joins it', () async {
      publishV2();
      final repo = repository();
      await repo.load();
      final refresh = refreshFor(repo);

      await Future.wait([refresh.checkNow(), refresh.checkNow()]);

      expect(host.count('manifest.json'), 1);
    });
  });

  group('the kill switch flag', () {
    test(
      'is stored and still reported after a restart with no network',
      () async {
        publishV2(imagesEnabled: false);
        final repo = repository();
        await repo.load();
        final first = refreshFor(repo);
        await first.checkNow();
        expect(first.imagesEnabled, isFalse);

        final restarted = refreshFor(
          repository(),
          client: () => throw http.ClientException('no network'),
        );
        expect(restarted.restored, isFalse);
        await restarted.restore();

        expect(restarted.restored, isTrue);
        expect(restarted.imagesEnabled, isFalse);
        expect(restarted.manifest!.version, 2);
      },
    );

    test('is true when the manifest has no flag', () async {
      publishV2();
      final repo = repository();
      await repo.load();
      final refresh = refreshFor(repo);
      expect(refresh.imagesEnabled, isTrue);

      await refresh.checkNow();

      expect(refresh.manifest!.imagesEnabled, isTrue);
      final restarted = refreshFor(repository());
      await restarted.restore();
      expect(restarted.imagesEnabled, isTrue);
    });

    test('turns back on when a later manifest says true', () async {
      publishV2(imagesEnabled: false);
      final repo = repository();
      await repo.load();
      final refresh = refreshFor(repo);
      await refresh.checkNow();

      final next = catalogBytes(3);
      host.publish(
        manifestBytes(version: 3, catalog: next, imagesEnabled: true),
        catalog: next,
        version: 3,
        newEtag: '"m2"',
      );
      await refresh.checkNow();

      expect(refresh.imagesEnabled, isTrue);
    });

    test('is applied even when the catalog download fails', () async {
      publishV2(imagesEnabled: false);
      host.failing['/data/catalog.v2.json'] = 500;
      final repo = repository();
      await repo.load();
      final refresh = refreshFor(repo);

      await refresh.checkNow();

      expect(refresh.state.phase, RefreshPhase.failed);
      expect(refresh.imagesEnabled, isFalse);
    });

    test('is true with no stored manifest, and for a bad stored one', () async {
      final repo = repository();
      final refresh = refreshFor(repo);
      await refresh.restore();
      expect(refresh.imagesEnabled, isTrue);
      expect(refresh.manifest, isNull);

      File('${temp.path}/catalog/manifest.json')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('{broken');
      final again = refreshFor(repo);
      await again.restore();

      expect(again.imagesEnabled, isTrue);
      expect(again.restored, isTrue);
    });
  });

  group('timing', () {
    test('the refresh waits for the first frame', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      publishV2();
      final repo = repository();
      final refresh = refreshFor(repo);

      refresh.checkAfterFirstFrame();
      // Nothing can start before a frame: the check is a post-frame callback.
      await letItNotHappen();
      expect(host.requests, isEmpty);

      WidgetsBinding.instance.handleBeginFrame(Duration.zero);
      WidgetsBinding.instance.handleDrawFrame();
      // The check reads files first, so wait until it has run to its end.
      await waitFor(
        () => refresh.state.phase == RefreshPhase.updated,
        reason: 'the check that starts after the first frame',
      );
      expect(host.count('manifest.json'), 1);
    });

    test('the cached catalog shows while the manifest is pending', () async {
      putCache(old);
      final repo = repository();
      final answer = Completer<http.StreamedResponse>();
      final asked = Completer<void>();
      final refresh = refreshFor(
        repo,
        client: () => _SlowClient(answer, asked),
      );

      final done = refresh.checkNow();
      await asked.future;

      expect(repo.value.catalog!.mugs.single.id, 'z');
      expect(refresh.state.phase, RefreshPhase.running);
      answer.complete(http.StreamedResponse(const Stream.empty(), 500));
      await done;
    });

    test('gives up after 10 seconds by default', () {
      expect(
        CatalogRefresh(
          repository: repository(),
          manifestUrl: manifestUrl,
        ).manifestTimeout,
        const Duration(seconds: 10),
      );
    });

    test('times out, closes the client and keeps the old cache', () async {
      putCache(old);
      final repo = repository();
      final client = _SilentClient();
      final refresh = refreshFor(
        repo,
        client: () => client,
        timeout: const Duration(milliseconds: 10),
      );

      final state = await refresh.checkNow();

      expect(state.error, Strings.catalogLoadFailed);
      expect(client.closed, isTrue);
      expect(cached.readAsStringSync(), old);
    });

    test('dispose while waiting does not make it throw', () async {
      final repo = repository();
      final answer = Completer<http.StreamedResponse>();
      final asked = Completer<void>();
      final refresh = refreshFor(
        repo,
        client: () => _SlowClient(answer, asked),
      );

      final done = refresh.checkNow();
      await asked.future;
      refresh.dispose();
      answer.complete(http.StreamedResponse(const Stream.empty(), 500));

      await expectLater(done, completes);
    });
  });

  test('keeps a new catalog even if the cache cannot be written', () async {
    // A file where the cache folder should be.
    File('${temp.path}/catalog').writeAsStringSync('in the way');
    publishV2();
    final repo = repository();
    await repo.load();

    final state = await refreshFor(repo).checkNow();

    expect(state.phase, RefreshPhase.updated);
    expect(repo.value.catalog!.mugs.single.id, 'new-mug');
  });

  test('a catalog that could not be cached is fetched again', () async {
    // A folder where the catalog is written: only that write fails.
    final inTheWay = Directory('${cached.path}.part')
      ..createSync(recursive: true);
    publishV2();
    await refreshFor(repository()).checkNow();
    inTheWay.deleteSync();

    final repo = repository();
    final state = await refreshFor(repo).checkNow();

    expect(state.phase, RefreshPhase.updated);
    expect(cached.existsSync(), isTrue);
    expect(repo.value.catalog!.mugs.single.id, 'new-mug');
  });

  test('nor hidden by a second check before the restart', () async {
    final inTheWay = Directory('${cached.path}.part')
      ..createSync(recursive: true);
    publishV2();
    final first = refreshFor(repository());
    expect((await first.checkNow()).phase, RefreshPhase.updated);
    expect((await first.checkNow()).phase, RefreshPhase.upToDate);
    inTheWay.deleteSync();

    final repo = repository();
    expect((await refreshFor(repo).checkNow()).phase, RefreshPhase.updated);
    expect(repo.value.catalog!.mugs.single.id, 'new-mug');
    expect(cached.existsSync(), isTrue);
  });

  test('an endless manifest is cut off', () async {
    var sent = 0;
    Stream<List<int>> endless() async* {
      while (true) {
        sent++;
        yield List.filled(64 * 1024, 32);
      }
    }

    final refresh = refreshFor(
      repository(),
      client: () => MockClient.streaming(
        (_, _) async => http.StreamedResponse(endless().take(1000), 200),
      ),
    );

    expect((await refresh.checkNow()).phase, RefreshPhase.failed);
    expect(sent, lessThan(20));
  });

  test('keeps a non-ASCII name through download and cache', () async {
    const name = 'Hämärän Järvi – Öinen Ääni';
    final catalog = Uint8List.fromList(
      utf8.encode('{"version": 2, "mugs": [{"id": "a", "name": "$name"}]}'),
    );
    host.publish(manifestBytes(catalog: catalog), catalog: catalog);
    final repo = repository();
    await repo.load();

    await refreshFor(repo).checkNow();
    final reloaded = await repository().load();

    expect(repo.value.catalog!.mugs.single.name, name);
    expect(reloaded.catalog!.mugs.single.name, name);
    expect(cached.readAsBytesSync(), catalog);
  });

  test('has no catalog URL unless the build sets one', () {
    expect(AppConfig.catalogUrl, isEmpty);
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

/// A server that answers when the test says so.
class _SlowClient extends http.BaseClient {
  _SlowClient(this.answer, this.asked);

  final Completer<http.StreamedResponse> answer;
  final Completer<void> asked;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (!asked.isCompleted) asked.complete();
    return answer.future;
  }
}
