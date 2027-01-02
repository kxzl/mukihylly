import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/image_pack_state.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/strings.dart';

import '../helpers/fake_host.dart';
import '../helpers/wait_for.dart';

final Uint8List sample = File('assets/catalog/sample.json').readAsBytesSync();

void main() {
  // About the pictures: the build that has them, whatever the define says.
  setUp(() => AppConfig.debugCatalogPictures = true);
  tearDown(() => AppConfig.debugCatalogPictures = null);

  late Directory temp;
  late FakeHost host;
  late CatalogRefresh refresh;
  late ImagePackRepository pack;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('image_pack_test');
    host = FakeHost();
  });

  tearDown(() => temp.deleteSync(recursive: true));

  Directory folder() => Directory('${temp.path}/image_pack');
  File packFile() => File('${folder().path}/pack.mkh');
  File tmpFile() => File('${folder().path}/pack.tmp');

  /// The part files of broken downloads.
  List<File> parts() => folder().existsSync()
      ? [
          for (final f in folder().listSync())
            if (f is File && f.path.endsWith('.partial')) f,
        ]
      : [];

  /// A pack with two entries, built with the real writer.
  Future<Uint8List> makePack({String body = 'one'}) async {
    final file = File('${temp.path}/build.mkh');
    final writer = PackWriter()
      ..addBytes('a.webp', utf8.encode(body))
      ..addBytes('b.webp', List.filled(5000, 7));
    await writer.writeTo(file);
    final bytes = file.readAsBytesSync();
    file.deleteSync();
    return bytes;
  }

  /// Publishes catalog v2 and a manifest naming [bytes] as image pack
  /// [version]. [hashOf] lets a test lie about the hash.
  void publish(
    Uint8List bytes, {
    int version = 1,
    bool? imagesEnabled,
    Uint8List? served,
  }) {
    final catalog = catalogBytes(2);
    host.publish(
      manifestBytes(
        catalog: catalog,
        pack: bytes,
        packVersion: version,
        imagesEnabled: imagesEnabled,
      ),
      catalog: catalog,
      pack: served ?? bytes,
      packVersion: version,
      newEtag: '"v$version${imagesEnabled ?? ''}"',
    );
  }

  /// Makes the refresh and the pack repository, and reads the manifest.
  Future<void> start({http.Client Function()? client}) async {
    final catalogs = CatalogRepository(
      cache: CatalogCache(() async => temp),
      loadBundled: () async => sample,
    );
    await catalogs.load();
    refresh = CatalogRefresh(
      repository: catalogs,
      manifestUrl: manifestUrl,
      newClient: host.client,
    );
    await refresh.checkNow();
    pack = ImagePackRepository(
      documents: () async => temp,
      refresh: refresh,
      newClient: client ?? host.client,
      chunkTimeout: const Duration(milliseconds: 200),
    );
  }

  tearDown(() {
    pack.dispose();
    refresh.dispose();
  });

  group('a good pack', () {
    test('gives Downloaded and a file the reader opens', () async {
      final bytes = await makePack();
      publish(bytes);
      await start();

      await pack.download();

      expect(pack.value.installedVersion, 1);
      expect(pack.value.downloading, isFalse);
      expect(pack.value.error, isNull);
      expect(packFile().readAsBytesSync(), bytes);
      final reader = await PackReader.open(packFile());
      expect(reader.names, ['a.webp', 'b.webp']);
      expect(utf8.decode(await reader.readBytes('a.webp')), 'one');
      expect(parts(), isEmpty);
      expect(
        jsonDecode(File('${folder().path}/pack.json').readAsStringSync()),
        {'version': 1},
      );
      expect(packView(pack.value, refresh.manifest), PackView.downloaded);
    });

    test('is not downloaded until download is called', () async {
      publish(await makePack());
      await start();

      expect(pack.value.installedVersion, isNull);
      expect(host.count('.pack'), 0);
      expect(folder().existsSync(), isFalse);
      expect(packView(pack.value, refresh.manifest), PackView.notDownloaded);
    });

    test('the file is found again after a restart', () async {
      publish(await makePack());
      await start();
      await pack.download();

      final again = ImagePackRepository(
        documents: () async => temp,
        refresh: refresh,
        newClient: () => throw http.ClientException('no network'),
      );
      addTearDown(again.dispose);
      await again.restore();

      expect(again.value.installedVersion, 1);
      expect((await again.packFile())!.path, packFile().path);
    });
  });

  test('a pack deleted from the host: the manifest is checked again and the '
      'new pack is downloaded', () async {
    publish(await makePack());
    await start();
    // A takedown: a new pack, and the old one is gone.
    publish(await makePack(body: 'two'), version: 2);
    host.files.remove('/data/images.v1.pack');

    await pack.download();

    expect(pack.value.error, isNull);
    expect(pack.value.installedVersion, 2);
  });

  test('Stop works at once while the manifest is checked again', () async {
    publish(await makePack());
    await start();
    host.files.remove('/data/images.v1.pack');
    final slow = Completer<void>();
    host.hold = slow.future;

    final download = pack.download();
    await waitFor(() => host.count('manifest.json') == 2);
    pack.cancel();
    await download.timeout(const Duration(seconds: 2));

    expect(pack.value.downloading, isFalse);
    expect(pack.value.error, isNull);
    // The check goes on, and ends before the test does.
    slow.complete();
    await refresh.checkNow();
  });

  test('a much larger replacement is not downloaded without asking', () async {
    publish(await makePack());
    await start();
    publish(await makePack(body: 'x' * 3000), version: 2);
    host.files.remove('/data/images.v1.pack');

    await pack.download();

    expect(host.count('images.v2.pack'), 0);
    expect(pack.value.error, Strings.picturesDownloadFailed);
    expect(refresh.manifest!.images!.version, 2);
    // The button now names the new size; a tap on it gets the pack.
    await pack.download();
    expect(pack.value.installedVersion, 2);
  });

  group('a bad download keeps the old pack and shows an error, and leaves no '
      'part of a wrong file:', () {
    Future<void> expectFailed({required bool hadPack, int? kept}) async {
      expect(pack.value.error, Strings.picturesDownloadFailed);
      expect(pack.value.downloading, isFalse);
      expect(
        parts().map((f) => f.lengthSync()),
        kept == null ? isEmpty : [kept],
      );
      expect(packFile().existsSync(), hadPack);
      expect(pack.value.installedVersion, hadPack ? 1 : isNull);
    }

    test('a wrong hash', () async {
      final bytes = await makePack();
      publish(bytes, served: await makePack(body: 'two'));
      await start();

      await pack.download();

      await expectFailed(hadPack: false);
    });

    test('a cut-off body', () async {
      publish(await makePack());
      host.cutOff.add('/data/images.v1.pack');
      await start();

      await pack.download();

      await expectFailed(hadPack: false);
    });

    test('an HTTP error', () async {
      publish(await makePack());
      host.failing['/data/images.v1.pack'] = 503;
      await start();

      await pack.download();

      await expectFailed(hadPack: false);
    });

    test('a missing file', () async {
      publish(await makePack());
      host.files.remove('/data/images.v1.pack');
      await start();

      await pack.download();

      await expectFailed(hadPack: false);
    });

    test('a bad pack header with the right hash', () async {
      publish(Uint8List.fromList(utf8.encode('not a pack at all')));
      await start();

      await pack.download();

      await expectFailed(hadPack: false);
    });

    test('a body larger than the manifest says', () async {
      final bytes = await makePack();
      publish(bytes, served: Uint8List.fromList([...bytes, 1, 2, 3]));
      await start();

      await pack.download();

      await expectFailed(hadPack: false);
    });

    test('a client that throws', () async {
      publish(await makePack());
      await start(client: () => throw http.ClientException('no network'));

      await pack.download();

      await expectFailed(hadPack: false);
    });

    test('a stalled download', () async {
      publish(await makePack());
      final stalled = _ChunkClient();
      await start(client: () => stalled);

      final done = pack.download();
      await stalled.requested.future;
      stalled.add([1, 2, 3]);
      await done;

      // What arrived before the stall is kept, to go on from.
      await expectFailed(hadPack: false, kept: 3);
      expect(stalled.closed, isTrue);
    });

    test('an old pack stays after a failed update', () async {
      final first = await makePack();
      publish(first);
      await start();
      await pack.download();
      expect(pack.value.installedVersion, 1);

      final second = await makePack(body: 'two');
      publish(second, version: 2, served: first);
      await refresh.checkNow();
      await pack.download();

      expect(pack.value.error, Strings.picturesDownloadFailed);
      expect(pack.value.installedVersion, 1);
      expect(packFile().readAsBytesSync(), first);
      expect(parts(), isEmpty);
      expect(packView(pack.value, refresh.manifest), PackView.updateAvailable);
    });

    test('a bad file name in the manifest', () async {
      final bytes = await makePack();
      final catalog = catalogBytes(2);
      host.publish(
        Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'version': 2,
              'files': {
                'catalog': {
                  'url': 'catalog.v2.json',
                  'sha256': sha256Of(catalog),
                },
                'images': {
                  'url': 'file:///etc/passwd',
                  'sha256': sha256Of(bytes),
                  'bytes': bytes.length,
                  'version': 1,
                },
              },
            }),
          ),
        ),
        catalog: catalog,
      );
      await start();

      await pack.download();

      await expectFailed(hadPack: false);
      expect(host.count('passwd'), 0);
    });
  });

  group('versions', () {
    test(
      'a higher manifest version is an update, the same one is not',
      () async {
        final first = await makePack();
        publish(first);
        await start();
        await pack.download();
        expect(packView(pack.value, refresh.manifest), PackView.downloaded);

        final second = await makePack(body: 'two');
        publish(second, version: 2);
        await refresh.checkNow();
        expect(
          packView(pack.value, refresh.manifest),
          PackView.updateAvailable,
        );
        expect(host.count('images.v2.pack'), 0);

        await pack.download();

        expect(pack.value.installedVersion, 2);
        expect(packView(pack.value, refresh.manifest), PackView.downloaded);
        final reader = await PackReader.open(packFile());
        expect(utf8.decode(await reader.readBytes('a.webp')), 'two');
      },
    );

    test(
      'that cannot write its version leaves the old pack in place',
      () async {
        final first = await makePack();
        publish(first);
        await start();
        await pack.download();
        publish(await makePack(body: 'two'), version: 2);
        await refresh.checkNow();
        // A folder where the version is written: the write fails.
        Directory('${folder().path}/pack.json.part').createSync();

        await pack.download();

        expect(pack.value.error, Strings.picturesDownloadFailed);
        expect(pack.value.installedVersion, 1);
        expect(packFile().readAsBytesSync(), first);
      },
    );

    test('whose version cannot be put in place is still in use', () async {
      publish(await makePack());
      await start();
      await pack.download();
      publish(await makePack(body: 'two'), version: 2);
      await refresh.checkNow();
      final info = File('${folder().path}/pack.json')..deleteSync();
      Directory('${info.path}/in-the-way').createSync(recursive: true);

      await pack.download();

      expect(pack.value.installedVersion, 2);
      final reader = await PackReader.open(packFile());
      expect(utf8.decode(await reader.readBytes('a.webp')), 'two');
    });

    test('a lower manifest version is not an update', () async {
      publish(await makePack(), version: 3);
      await start();
      await pack.download();

      publish(await makePack(body: 'x'), version: 2);
      await refresh.checkNow();

      expect(packView(pack.value, refresh.manifest), PackView.downloaded);
    });
  });

  group('the kill switch', () {
    test('shows switched off and downloads nothing', () async {
      publish(await makePack(), imagesEnabled: false);
      await start();

      await pack.download();

      expect(packView(pack.value, refresh.manifest), PackView.switchedOff);
      expect(host.count('.pack'), 0);
      expect(pack.value.installedVersion, isNull);
    });

    test('keeps an installed pack but offers no update', () async {
      publish(await makePack());
      await start();
      await pack.download();

      publish(await makePack(body: 'two'), version: 2, imagesEnabled: false);
      await refresh.checkNow();

      expect(packView(pack.value, refresh.manifest), PackView.switchedOff);
      expect(packFile().existsSync(), isTrue);
    });

    test('a manifest with no image pack offers nothing', () async {
      final catalog = catalogBytes(2);
      host.publish(manifestBytes(catalog: catalog), catalog: catalog);
      await start();

      await pack.download();

      expect(host.count('.pack'), 0);
      expect(pack.value.installedVersion, isNull);
    });
  });

  group('progress, cancel and remove', () {
    test('progress goes up in whole percents', () async {
      final bytes = Uint8List.fromList(
        (await makePack()) + List.filled(20000, 1),
      );
      // A pack with a long tail is still readable: the header ranges stay valid.
      publish(bytes);
      final client = _ChunkClient();
      await start(client: () => client);
      final percents = <int?>[];
      pack.addListener(() => percents.add(pack.value.percent));

      final done = pack.download();
      await client.requested.future;
      for (var i = 0; i < 4; i++) {
        final before = percents.length;
        client.add(
          bytes.sublist(i * bytes.length ~/ 4, (i + 1) * bytes.length ~/ 4),
        );
        // Each quarter moves the percent, so wait for it to be taken in.
        await waitFor(
          () => percents.length > before,
          reason: 'chunk ${i + 1} to be received',
        );
      }
      await client.finish();
      await done;

      final seen = percents.whereType<int>().toList();
      expect(seen.first, 0);
      expect(seen.length, greaterThanOrEqualTo(4));
      // Strictly rising: one rebuild per whole percent at most.
      for (var i = 1; i < seen.length; i++) {
        expect(seen[i], greaterThan(seen[i - 1]));
      }
      expect(seen.last, 100);
      expect(pack.value.installedVersion, 1);
      expect(pack.value.percent, isNull);
    });

    test('cancel stops the download and removes the part file', () async {
      final bytes = await makePack();
      publish(bytes);
      final client = _ChunkClient();
      await start(client: () => client);

      final done = pack.download();
      await client.requested.future;
      client.add(bytes.sublist(0, 100));
      await waitFor(
        () => parts().isNotEmpty,
        reason: 'the part file to be started',
      );
      expect(pack.value.downloading, isTrue);
      pack.cancel();
      await done;

      expect(pack.value.downloading, isFalse);
      expect(pack.value.error, isNull);
      expect(pack.value.installedVersion, isNull);
      expect(parts(), isEmpty);
      expect(packFile().existsSync(), isFalse);
      expect(client.closed, isTrue);
    });

    test('cancel keeps an old pack', () async {
      final first = await makePack();
      publish(first);
      await start();
      await pack.download();
      final second = await makePack(body: 'two');
      publish(second, version: 2);
      await refresh.checkNow();
      final client = _ChunkClient();
      final again = ImagePackRepository(
        documents: () async => temp,
        refresh: refresh,
        newClient: () => client,
      );
      addTearDown(again.dispose);
      await again.restore();

      final done = again.download();
      await client.requested.future;
      client.add(second.sublist(0, 50));
      await waitFor(
        () => parts().isNotEmpty,
        reason: 'the part file to be started',
      );
      again.cancel();
      await done;

      expect(again.value.installedVersion, 1);
      expect(packFile().readAsBytesSync(), first);
      expect(parts(), isEmpty);
    });

    test('cancel with no download does nothing', () async {
      publish(await makePack());
      await start();

      pack.cancel();

      expect(pack.value.error, isNull);
    });

    test('remove deletes the pack and goes back to Not downloaded', () async {
      publish(await makePack());
      await start();
      await pack.download();

      await pack.remove();

      expect(folder().existsSync(), isFalse);
      expect(pack.value.installedVersion, isNull);
      expect(packView(pack.value, refresh.manifest), PackView.notDownloaded);
    });

    test('remove with nothing on the phone is fine', () async {
      publish(await makePack());
      await start();

      await pack.remove();

      expect(pack.value.error, isNull);
    });

    test('a second download call during a download joins it', () async {
      publish(await makePack());
      await start();

      await Future.wait([pack.download(), pack.download()]);

      expect(host.count('images.v1.pack'), 1);
    });
  });

  group('restore', () {
    test('finds no pack in an empty folder', () async {
      publish(await makePack());
      await start();

      await pack.restore();

      expect(pack.value.installedVersion, isNull);
    });

    test('deletes a half-done download left by an earlier run', () async {
      publish(await makePack());
      await start();
      folder().createSync(recursive: true);
      tmpFile().writeAsStringSync('half');

      await pack.restore();

      expect(tmpFile().existsSync(), isFalse);
    });

    test('a corrupt pack or a bad version file counts as no pack', () async {
      publish(await makePack());
      await start();
      folder().createSync(recursive: true);
      packFile().writeAsStringSync('garbage');
      File('${folder().path}/pack.json').writeAsStringSync('{"version": 1}');
      await pack.restore();
      expect(pack.value.installedVersion, isNull);

      packFile().writeAsBytesSync(await makePack());
      File('${folder().path}/pack.json').writeAsStringSync('nope');
      await pack.restore();
      expect(pack.value.installedVersion, isNull);
    });

    test('a missing documents folder does not throw', () async {
      publish(await makePack());
      await start();
      final broken = ImagePackRepository(
        documents: () async => throw const FileSystemException('gone'),
        refresh: refresh,
      );
      addTearDown(broken.dispose);

      await broken.restore();
      await broken.download();
      await broken.remove();

      expect(broken.value.installedVersion, isNull);
    });
  });

  test('dispose during a download does not make it throw', () async {
    final bytes = await makePack();
    publish(bytes);
    final client = _ChunkClient();
    await start(client: () => client);
    final local = ImagePackRepository(
      documents: () async => temp,
      refresh: refresh,
      newClient: () => client,
    );

    final done = local.download();
    await client.requested.future;
    local.dispose();

    await expectLater(done, completes);
    expect(packFile().existsSync(), isFalse);
  });
}

/// A server whose answer the test feeds by hand, chunk by chunk.
class _ChunkClient extends http.BaseClient {
  final Completer<void> requested = Completer<void>();
  final StreamController<List<int>> _body = StreamController<List<int>>();
  bool closed = false;

  void add(List<int> chunk) => _body.add(chunk);

  Future<void> finish() => _body.close();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requested.complete();
    return http.StreamedResponse(_body.stream, 200);
  }

  @override
  void close() {
    closed = true;
    if (!_body.isClosed) {
      _body.addError(http.ClientException('closed'));
      _body.close();
    }
  }
}
