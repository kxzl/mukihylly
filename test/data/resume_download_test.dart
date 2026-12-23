import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/data/download_failure.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/data/recognition_repository.dart';

import '../helpers/fake_host.dart';
import '../helpers/range_host.dart';
import '../helpers/wait_for.dart';
import 'recognition_repository_test.dart' show vectorsFor;

final Uint8List sample = File('assets/catalog/sample.json').readAsBytesSync();

const String packPath = '/data/images.pack';
const String modelPath = '/data/model.tflite';
const String vectorsPath = '/data/catalog.vec';

void main() {
  late Directory temp;
  late RangeHost host;
  late CatalogRefresh refresh;
  late Uint8List pack;
  var manifestVersion = 1;
  final open = <ChangeNotifier>[];

  Directory folder(String name) => Directory('${temp.path}/$name');

  /// The part files under [name], by file name.
  Map<String, int> parts([String name = 'image_pack']) => {
    if (folder(name).existsSync())
      for (final f in folder(name).listSync())
        if (f is File && f.path.endsWith('.partial'))
          f.uri.pathSegments.last: f.lengthSync(),
  };

  String partName(String file, List<int> content) =>
      '$file.${sha256Of(content).substring(0, 16)}.partial';

  /// A part of the pack as an earlier run left it.
  File leftover(List<int> bytes, {List<int>? of}) {
    folder('image_pack').createSync(recursive: true);
    return File(
      '${folder('image_pack').path}/${partName('pack.mkh', of ?? pack)}',
    )..writeAsBytesSync(bytes);
  }

  Future<Uint8List> makePack(int fill) async {
    final file = File('${temp.path}/build.mkh');
    await (PackWriter()..addBytes('a.webp', List.filled(5000, fill))).writeTo(
      file,
    );
    final bytes = file.readAsBytesSync();
    file.deleteSync();
    return bytes;
  }

  /// Serves a manifest that names [images] and, if given, the camera files.
  Future<void> publish({
    Uint8List? images,
    Uint8List? model,
    Uint8List? vectors,
    bool sizes = true,
  }) async {
    final catalog = catalogBytes(2);
    Map<String, Object> entry(String path, Uint8List body) => {
      'url': path.split('/').last,
      'sha256': sha256Of(body),
      if (sizes) 'bytes': body.length,
      'version': 1,
    };
    host.files['/data/catalog.json'] = catalog;
    host.files['/data/manifest.json'] = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'version': ++manifestVersion,
          'files': {
            'catalog': {'url': 'catalog.json', 'sha256': sha256Of(catalog)},
            if (images != null) 'images': entry(packPath, images),
            if (model != null) 'model': entry(modelPath, model),
            if (vectors != null) 'vectors': entry(vectorsPath, vectors),
          },
        }),
      ),
    );
    if (images != null) host.files[packPath] = images;
    if (model != null) host.files[modelPath] = model;
    if (vectors != null) host.files[vectorsPath] = vectors;
    await refresh.checkNow();
    host.requests.clear();
  }

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('resume_test');
    host = RangeHost();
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
    pack = await makePack(3);
  });

  tearDown(() {
    for (final r in open) {
      r.dispose();
    }
    open.clear();
    refresh.dispose();
    temp.deleteSync(recursive: true);
  });

  /// A new repository over the same folder, as after a restart.
  Future<ImagePackRepository> packs({http.Client Function()? client}) async {
    final repo = ImagePackRepository(
      documents: () async => temp,
      refresh: refresh,
      newClient: client ?? host.client,
    );
    open.add(repo);
    await repo.restore();
    return repo;
  }

  Future<RecognitionRepository> camera() async {
    final repo = RecognitionRepository(
      documents: () async => temp,
      refresh: refresh,
      newClient: host.client,
    );
    open.add(repo);
    await repo.restore();
    return repo;
  }

  void expectInstalled(ImagePackRepository repo, List<int> bytes) {
    expect(repo.value.error, isNull);
    expect(repo.value.installedVersion, 1);
    expect(File('${temp.path}/image_pack/pack.mkh').readAsBytesSync(), bytes);
    expect(parts(), isEmpty);
  }

  group('a connection that breaks goes on where it stopped', () {
    for (final (label, at) in [
      ('at the first byte', 0),
      ('after one byte', 1),
      ('in the middle', 2600),
      ('one byte before the end', -1),
    ]) {
      test(label, () async {
        await publish(images: pack);
        final cut = at < 0 ? pack.length + at : at;
        host.cutAfter[packPath] = cut;
        final first = await packs();
        await first.download();

        expect(first.value.failure, DownloadFailure.offline);
        expect(first.value.installedVersion, isNull);
        expect(parts().values.fold<int>(0, (a, b) => a + b), cut);

        // The app was closed: a new object, the same folder.
        final again = await packs();
        final seen = <int>[];
        again.addListener(() {
          if (again.value.downloading && again.value.received > 0) {
            seen.add(again.value.received);
          }
        });
        await again.download();

        expect(
          host.asked('.pack').last,
          cut == 0 ? packPath : '$packPath bytes=$cut-',
        );
        if (cut > 0) expect(seen.first, cut);
        expectInstalled(again, pack);
      });
    }

    test('twice in a row, and with no size in the manifest', () async {
      await publish(images: pack, sizes: false);
      host.cutAfter[packPath] = 1000;
      await (await packs()).download();
      host.cutAfter[packPath] = 1500;
      await (await packs()).download();
      final last = await packs();
      await last.download();

      expect(host.asked('.pack'), [
        packPath,
        '$packPath bytes=1000-',
        '$packPath bytes=2500-',
      ]);
      expectInstalled(last, pack);
    });

    test('when the app is killed between two writes', () async {
      await publish(images: pack);
      final body = StreamController<List<int>>();
      final dead = await packs(
        client: () => MockClient.streaming(
          (_, _) async => http.StreamedResponse(body.stream, 200),
        ),
      );
      unawaited(dead.download());
      body.add(pack.sublist(0, 1234));
      await waitFor(
        () => parts().values.firstOrNull == 1234,
        reason: 'the first piece on disk',
      );
      // The first object never ends. A second one takes over the folder.
      final again = await packs();
      await again.download();

      expect(host.asked('.pack'), ['$packPath bytes=1234-']);
      expectInstalled(again, pack);
    });

    test('a whole part, left before the install, needs no request', () async {
      await publish(images: pack);
      leftover(pack);
      final repo = await packs();
      await repo.download();

      expect(host.asked('.pack'), isEmpty);
      expectInstalled(repo, pack);
    });

    test('when the body ends early but cleanly', () async {
      await publish(images: pack);
      final repo = await packs(
        client: () => MockClient.streaming(
          (_, _) async =>
              http.StreamedResponse(Stream.value(pack.sublist(0, 800)), 200),
        ),
      );
      await repo.download();

      expect(repo.value.failure, DownloadFailure.offline);
      expect(parts().values, [800]);
    });

    test('a server error keeps the part', () async {
      await publish(images: pack);
      leftover(pack.sublist(0, 900));
      host.failing[packPath] = 503;
      final repo = await packs();
      await repo.download();

      expect(repo.value.failure, DownloadFailure.other);
      expect(parts().values, [900]);
    });
  });

  group('a Wi-Fi sign-in page (200) keeps the part', () {
    final page = utf8.encode('<html>Sign in to the hotel network</html>');

    http.Client Function() answers(List<int> body, {int? length}) =>
        () => MockClient.streaming(
          (_, _) async => http.StreamedResponse(
            Stream.value(body),
            200,
            contentLength: length,
          ),
        );

    for (final (label, have, body, named) in [
      ('with its own length', 900, page, true),
      ('with no length', 900, page, false),
      ('longer than the part', 10, page, false),
      ('longer than the file', 900, List.filled(20000, 60), false),
    ]) {
      test(label, () async {
        await publish(images: pack);
        leftover(pack.sublist(0, have));
        final repo = await packs(
          client: answers(body, length: named ? body.length : null),
        );
        await repo.download();

        expect(repo.value.failure, DownloadFailure.offline);
        expect(parts(), {partName('pack.mkh', pack): have});
        expect(leftover(pack.sublist(0, have)).parent.listSync(), hasLength(1));

        // Signed in: it goes on where it stopped.
        final again = await packs();
        await again.download();
        expect(host.asked('.pack'), ['$packPath bytes=$have-']);
        expectInstalled(again, pack);
      });
    }

    test('but a whole file with no length takes its place', () async {
      await publish(images: pack);
      leftover(pack.sublist(0, 900));
      final repo = await packs(client: answers(pack));
      await repo.download();

      expectInstalled(repo, pack);
    });

    test('and a whole file that breaks further on keeps its bytes', () async {
      await publish(images: pack);
      leftover(pack.sublist(0, 900));
      host.ranges = false;
      host.cutAfter[packPath] = 2100;
      await (await packs()).download();

      expect(parts(), {partName('pack.mkh', pack): 2100});
    });
  });

  group('a server that answers in another way', () {
    test('200 instead of 206: starts over', () async {
      await publish(images: pack);
      // Wrong bytes: appending to them would not pass the hash.
      leftover(List.filled(900, 1));
      host.ranges = false;
      final repo = await packs();
      await repo.download();

      expect(host.asked('.pack'), ['$packPath bytes=900-']);
      expectInstalled(repo, pack);
    });

    test('416 for a part that is the whole file: installs it', () async {
      await publish(images: pack, sizes: false);
      leftover(pack);
      final repo = await packs();
      await repo.download();

      expect(host.asked('.pack'), ['$packPath bytes=${pack.length}-']);
      expectInstalled(repo, pack);
    });

    test('416 for a part that is not the file: starts over', () async {
      await publish(images: pack, sizes: false);
      leftover(List.filled(pack.length + 5, 1));
      final repo = await packs();
      await repo.download();

      expect(host.asked('.pack'), [
        '$packPath bytes=${pack.length + 5}-',
        packPath,
      ]);
      expectInstalled(repo, pack);
    });

    test('another piece than asked for: starts over', () async {
      await publish(images: pack);
      leftover(pack.sublist(0, 900));
      host.rangeShift = 1;
      final repo = await packs();
      await repo.download();

      expect(host.asked('.pack'), ['$packPath bytes=900-', packPath]);
      expectInstalled(repo, pack);
    });

    test('other content behind the same address: tries once more from the '
        'start, then gives up and keeps nothing', () async {
      await publish(images: pack);
      host.cutAfter[packPath] = 900;
      await (await packs()).download();
      host.files[packPath] = await makePack(4);
      host.requests.clear();
      final repo = await packs();
      await repo.download();

      expect(host.asked('.pack'), ['$packPath bytes=900-', packPath]);
      expect(repo.value.failure, DownloadFailure.other);
      expect(parts(), isEmpty);
    });
  });

  group('what is on the phone', () {
    test('a part larger than the file is thrown away', () async {
      await publish(images: pack);
      leftover(List.filled(pack.length + 1, 1));
      final repo = await packs();
      await repo.download();

      expect(host.asked('.pack'), [packPath]);
      expectInstalled(repo, pack);
    });

    test(
      'a damaged part is found by the hash and fetched again once',
      () async {
        await publish(images: pack);
        leftover(List.filled(900, 1));
        final repo = await packs();
        await repo.download();

        expect(host.asked('.pack'), ['$packPath bytes=900-', packPath]);
        expectInstalled(repo, pack);
      },
    );

    test('a wrong file from the start is asked for only once', () async {
      await publish(images: pack);
      host.files[packPath] = await makePack(4);
      final repo = await packs();
      await repo.download();

      expect(host.asked('.pack'), [packPath]);
      expect(repo.value.failure, DownloadFailure.other);
      expect(parts(), isEmpty);
    });

    test('a manifest that names another file drops the old part', () async {
      await publish(images: pack);
      host.cutAfter[packPath] = 900;
      await (await packs()).download();
      final newer = await makePack(4);
      await publish(images: newer);
      host.cutAfter[packPath] = 100;
      final repo = await packs();
      await repo.download();

      expect(host.asked('.pack'), [packPath]);
      expect(parts(), {partName('pack.mkh', newer): 100});
    });
  });

  // A full phone cannot be made here: the error it gives is thrown instead.
  test('a full phone gives the space back', () async {
    await publish(images: pack);
    leftover(pack.sublist(0, 900));
    host.failWith[packPath] = const FileSystemException(
      'write failed',
      '',
      OSError('No space left on device', 28),
    );
    final repo = await packs();
    await repo.download();

    expect(repo.value.failure, DownloadFailure.noSpace);
    expect(parts(), isEmpty);
  });

  test('two downloads at once make one request', () async {
    await publish(images: pack);
    final repo = await packs();
    await Future.wait([repo.download(), repo.download()]);

    expect(host.asked('.pack'), [packPath]);
    expectInstalled(repo, pack);
  });

  test('cancel by the user deletes a part from an earlier run', () async {
    await publish(images: pack);
    leftover(pack.sublist(0, 900));
    final repo = await packs();
    repo.addListener(() {
      if (repo.value.received > 900) repo.cancel();
    });
    await repo.download();

    expect(repo.value.error, isNull);
    expect(parts(), isEmpty);
  });

  group('the camera files', () {
    final model = Uint8List.fromList(List.filled(6000, 5));
    late Uint8List vectors;

    setUp(() async {
      vectors = vectorsFor(model);
      await publish(model: model, vectors: vectors);
    });

    Future<void> expectBoth(RecognitionRepository files) async {
      expect(files.value.error, isNull);
      expect(files.value.installed, isTrue);
      for (final (name, body) in [
        ('model.tflite', model),
        ('catalog.vec', vectors),
      ]) {
        expect(File('${temp.path}/recognition/$name').readAsBytesSync(), body);
      }
      expect(parts('recognition'), isEmpty);
    }

    test('a break in the model goes on, and so does the progress', () async {
      host.cutAfter[modelPath] = 4000;
      await (await camera()).download();

      final files = await camera();
      final seen = <int>[];
      files.addListener(() {
        final percent = files.value.percent;
        if (percent != null && files.value.received > 0) seen.add(percent);
      });
      await files.download();

      expect(host.asked('.tflite').last, '$modelPath bytes=4000-');
      expect(seen.first, 4000 * 100 ~/ (model.length + vectors.length));
      expect(seen.last, 100);
      await expectBoth(files);
    });

    test('a break in the vectors keeps the whole model', () async {
      host.cutAfter[vectorsPath] = 20;
      await (await camera()).download();
      expect(parts('recognition'), {
        partName('model.tflite', model): model.length,
        partName('catalog.vec', vectors): 20,
      });
      host.requests.clear();

      final files = await camera();
      await files.download();

      expect(host.requests, ['$vectorsPath bytes=20-']);
      await expectBoth(files);
    });

    test('cancel after the model deletes both parts', () async {
      final files = await camera();
      files.addListener(() {
        if (files.value.received > model.length) files.cancel();
      });
      await files.download();

      expect(files.value.error, isNull);
      expect(files.value.installed, isFalse);
      expect(parts('recognition'), isEmpty);
    });

    test('a refused pair deletes both parts', () async {
      final wrong = vectorsFor(model, size: model.length + 1);
      await publish(model: model, vectors: wrong);
      final files = await camera();
      await files.download();

      expect(files.value.failure, DownloadFailure.other);
      expect(parts('recognition'), isEmpty);
    });
  });
}
