import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/data/recognition_repository.dart';
import 'package:mukihylly/data/recognition_state.dart';
import 'package:mukihylly/models/manifest.dart';
import 'package:mukihylly/strings.dart';

import '../helpers/fake_host.dart';
import '../helpers/wait_for.dart';

final Uint8List sample = File('assets/catalog/sample.json').readAsBytesSync();

/// A vector file with no vectors, made with a model of [model]'s size and
/// first SHA-256 bytes. Enough for the header check.
Uint8List vectorsFor(Uint8List model, {int size = -1}) {
  final id = utf8.encode('test-model');
  final b = BytesBuilder();
  void u16(int v) =>
      b.add((ByteData(2)..setUint16(0, v, Endian.little)).buffer.asUint8List());
  void u32(int v) =>
      b.add((ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List());
  void f32(double v) => b.add(
    (ByteData(4)..setFloat32(0, v, Endian.little)).buffer.asUint8List(),
  );
  b.add(utf8.encode('MKVC'));
  u16(2);
  u16(id.length);
  b.add(id);
  u32(size < 0 ? model.length : size);
  b.add(sha256Bytes(model).sublist(0, 8));
  u16(576);
  b.addByte(2);
  u32(0);
  u32(0);
  f32(0.8);
  f32(0.04);
  u32(0); // twin count
  b.add(List.filled(32, 0));
  return b.toBytes();
}

Uint8List sha256Bytes(List<int> bytes) => Uint8List.fromList([
  for (var i = 0; i < 32; i++)
    int.parse(sha256Of(bytes).substring(i * 2, i * 2 + 2), radix: 16),
]);

void main() {
  late Directory temp;
  late FakeHost host;
  late CatalogRefresh refresh;
  late RecognitionRepository files;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('recognition_test');
    host = FakeHost();
  });

  tearDown(() {
    files.dispose();
    refresh.dispose();
    temp.deleteSync(recursive: true);
  });

  Directory folder() => Directory('${temp.path}/recognition');
  File file(String name) => File('${folder().path}/$name');

  Uint8List model = Uint8List.fromList(List.filled(3000, 5));
  late Uint8List vectors;

  /// Publishes catalog [version] with the quick scan files [m] and [v].
  void publish({
    required Uint8List m,
    required Uint8List v,
    int version = 2,
    Uint8List? servedVectors,
  }) {
    final catalog = catalogBytes(version);
    final manifest = jsonDecode(
      utf8.decode(manifestBytes(version: version, catalog: catalog)),
    ) as Map<String, dynamic>;
    (manifest['files'] as Map<String, dynamic>)
      ..['vectors'] = {
        'url': 'catalog.$version.vec',
        'sha256': sha256Of(v),
        'bytes': v.length,
      }
      ..['model'] = {
        'url': 'model.tflite',
        'sha256': sha256Of(m),
        'bytes': m.length,
      };
    host.publish(
      Uint8List.fromList(utf8.encode(jsonEncode(manifest))),
      catalog: catalog,
      version: version,
      newEtag: '"v$version"',
    );
    host.files['/data/catalog.$version.vec'] = servedVectors ?? v;
    host.files['/data/model.tflite'] = m;
  }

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
    files = RecognitionRepository(
      documents: () async => temp,
      refresh: refresh,
      newClient: client ?? host.client,
      chunkTimeout: const Duration(milliseconds: 200),
    );
    await files.restore();
  }

  setUp(() => vectors = vectorsFor(model));

  test('the manifest names the files and old manifests name none', () async {
    publish(m: model, v: vectors);
    await start();

    expect(refresh.manifest!.vectors!.sha256, sha256Of(vectors));
    expect(refresh.manifest!.model!.bytes, model.length);
    expect(
      Manifest.fromJson({
        'files': {
          'catalog': {'url': 'c', 'sha256': 'ab' * 32},
          'vectors': {'url': 'v'},
        },
      }).vectors,
      isNull,
      reason: 'a bad entry reads as absent and never blocks the catalog',
    );
  });

  group('a good download', () {
    test('installs both files, checks them and survives a restart', () async {
      publish(m: model, v: vectors);
      await start();
      expect(
        quickScanView(files.value, refresh.manifest),
        QuickScanView.notDownloaded,
      );
      expect(host.count('.vec'), 0);

      await files.download();

      expect(files.value.error, isNull);
      expect(files.value.installed, isTrue);
      expect(file('model.tflite').readAsBytesSync(), model);
      expect(file('catalog.vec').readAsBytesSync(), vectors);
      expect(file('model.tflite.tmp').existsSync(), isFalse);
      expect(
        quickScanView(files.value, refresh.manifest),
        QuickScanView.downloaded,
      );

      final again = RecognitionRepository(
        documents: () async => temp,
        refresh: refresh,
        newClient: () => throw http.ClientException('no network'),
      );
      addTearDown(again.dispose);
      await again.restore();
      expect(again.value.modelSha, sha256Of(model));
      expect(again.value.vectorsSha, sha256Of(vectors));
      expect(
        quickScanView(again.value, refresh.manifest),
        QuickScanView.downloaded,
      );
    });

    test(
      'files put there by hand count as current when the size fits',
      () async {
        publish(m: model, v: vectors);
        await start();
        folder().createSync(recursive: true);
        file('model.tflite').writeAsBytesSync(model);
        file('catalog.vec').writeAsBytesSync(vectors);
        await files.restore();

        expect(
          quickScanView(files.value, refresh.manifest),
          QuickScanView.downloaded,
        );
        await files.download();
        expect(host.count('.vec'), 0);
        expect(host.count('model.tflite'), 0);
      },
    );
  });

  test('a download cut off by closing the app leaves nothing behind, and the '
      'next one gets both files', () async {
    publish(m: model, v: vectors);
    await start();
    folder().createSync(recursive: true);
    file('model.tflite.tmp').writeAsBytesSync(model.sublist(0, 100));
    await files.restore();
    expect(file('model.tflite.tmp').existsSync(), isFalse);
    expect(files.value.installed, isFalse);

    // The app was closed between the two renames: the model alone.
    file('model.tflite').writeAsBytesSync(model);
    await files.restore();
    expect(files.value.installed, isFalse);
    await files.download();
    expect(files.value.installed, isTrue);
    expect(files.value.failure, isNull);
  });

  group('a bad download keeps the old files and shows an error:', () {
    Future<void> expectUntouched(Uint8List oldModel, Uint8List oldVec) async {
      expect(files.value.error, Strings.quickScanDownloadFailed);
      expect(files.value.downloading, isFalse);
      expect(file('model.tflite').readAsBytesSync(), oldModel);
      expect(file('catalog.vec').readAsBytesSync(), oldVec);
      expect(
        folder().listSync().where((f) => f.path.endsWith('.tmp')),
        isEmpty,
      );
    }

    /// Installs v2, then publishes v3 with new vectors that [served] breaks.
    Future<(Uint8List, Uint8List)> installedThenUpdate(
      Uint8List newVectors, {
      Uint8List? served,
    }) async {
      publish(m: model, v: vectors);
      await start();
      await files.download();
      final oldVec = vectors;
      publish(m: model, v: newVectors, version: 3, servedVectors: served);
      await refresh.checkNow();
      return (model, oldVec);
    }

    test('a wrong hash', () async {
      final newer = vectorsFor(model)..[40] = 1;
      final (m, v) = await installedThenUpdate(
        newer,
        served: Uint8List.fromList(newer)..[41] = 9,
      );
      await files.download();
      await expectUntouched(m, v);
    });

    test('a cut-off body', () async {
      final newer = vectorsFor(model)..[40] = 1;
      final (m, v) = await installedThenUpdate(newer);
      host.cutOff.add('/data/catalog.3.vec');
      await files.download();
      await expectUntouched(m, v);
    });

    test('an HTTP error', () async {
      final newer = vectorsFor(model)..[40] = 1;
      final (m, v) = await installedThenUpdate(newer);
      host.failing['/data/catalog.3.vec'] = 503;
      await files.download();
      await expectUntouched(m, v);
    });

    test('vectors made with another model', () async {
      final (m, v) = await installedThenUpdate(
        vectorsFor(model, size: model.length + 1),
      );
      await files.download();
      await expectUntouched(m, v);
    });

    test('a first download that fails leaves nothing behind', () async {
      publish(m: model, v: vectors);
      host.failing['/data/model.tflite'] = 500;
      await start();
      await files.download();

      expect(files.value.error, Strings.quickScanDownloadFailed);
      expect(files.value.installed, isFalse);
      expect(file('catalog.vec').existsSync(), isFalse);
      expect(file('model.tflite').existsSync(), isFalse);
    });
  });

  group('updates', () {
    test('a new catalog brings only the small vector file by itself', () async {
      publish(m: model, v: vectors);
      await start();
      await files.download();
      final newer = vectorsFor(model)..[40] = 1;
      publish(m: model, v: newer, version: 3);
      final modelRequests = host.count('model.tflite');

      await refresh.checkNow();
      await waitFor(
        () => files.value.vectorsSha == sha256Of(newer),
        reason: 'the vectors to follow the catalog',
      );

      expect(host.count('model.tflite'), modelRequests);
      expect(files.value.vectorsSha, sha256Of(newer));
      expect(file('model.tflite').readAsBytesSync(), model);
    });

    test('a new model waits for the user', () async {
      publish(m: model, v: vectors);
      await start();
      await files.download();
      final newModel = Uint8List.fromList(List.filled(4000, 6));
      publish(m: newModel, v: vectorsFor(newModel), version: 3);
      await refresh.checkNow();

      expect(
        quickScanView(files.value, refresh.manifest),
        QuickScanView.updateAvailable,
      );
      expect(file('model.tflite').readAsBytesSync(), model);

      await files.download();
      expect(file('model.tflite').readAsBytesSync(), newModel);
      expect(
        quickScanView(files.value, refresh.manifest),
        QuickScanView.downloaded,
      );
    });
  });

  test('remove deletes the folder', () async {
    publish(m: model, v: vectors);
    await start();
    await files.download();
    await files.remove();
    expect(folder().existsSync(), isFalse);
    expect(files.value.installed, isFalse);
  });

  test('with no files in the manifest the view is unavailable', () async {
    host.publish(
      manifestBytes(catalog: catalogBytes(2)),
      catalog: catalogBytes(2),
      newEtag: '"x"',
    );
    await start();
    await files.download();
    expect(
      quickScanView(files.value, refresh.manifest),
      QuickScanView.unavailable,
    );
    expect(host.count('.vec'), 0);
  });
}
