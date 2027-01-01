import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mukihylly/data/image_pack_state.dart';
import 'package:mukihylly/data/scene_pack_library.dart';
import 'package:mukihylly/data/scene_pack_repository.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';

import '../helpers/fake_scene_pack.dart';

void main() {
  late Directory temp;
  late HeldRefresh refresh;
  late ScenePackRepository pack;

  /// What the fake host serves for `scenes.pack`, and how often it was asked.
  Uint8List? served;
  var requests = 0;

  ScenePackRepository make() => ScenePackRepository(
    documents: () async => temp,
    refresh: refresh,
    newClient: () => MockClient((request) async {
      requests++;
      expect(request.url.toString(), 'https://host.test/scenes.pack');
      final body = served;
      return body == null
          ? http.Response('gone', 404)
          : http.Response.bytes(body, 200);
    }),
  );

  setUp(() {
    temp = Directory.systemTemp.createTempSync('scene_pack_test');
    served = null;
    requests = 0;
    refresh = HeldRefresh();
    pack = make();
  });

  tearDown(() {
    pack.dispose();
    refresh.dispose();
    ScenePackLibrary.reset();
    temp.deleteSync(recursive: true);
  });

  Directory folder() => Directory('${temp.path}/scene_pack');

  List<String> installedIds() => [
    for (final s in ScenePackLibrary.installed.value.scenes) s.id,
  ];

  /// Offers [bytes] as pack [version] and serves them.
  void offer(Uint8List bytes, {int version = 1, Uint8List? serve}) {
    served = serve ?? bytes;
    refresh.held = HeldRefresh.withScenes(
      scenePackEntry(bytes, version: version),
    );
  }

  test(
    'a first download that fails while unpacking leaves no half folder',
    () async {
      offer(await makeScenePack(temp, ['pencil-test-a']));
      // A file where the unpacked folder belongs: the last step fails.
      File('${folder().path}/v1').createSync(recursive: true);

      await pack.download();

      expect(pack.value.error, Strings.scenePackDownloadFailed);
      expect(Directory('${folder().path}/v1.part').existsSync(), isFalse);
    },
  );

  test(
    'a first download whose version cannot be written leaves no folder',
    () async {
      offer(await makeScenePack(temp, ['pencil-test-a']));
      Directory('${folder().path}/pack.json.part').createSync(recursive: true);

      await pack.download();

      expect(pack.value.error, Strings.scenePackDownloadFailed);
      expect(Directory('${folder().path}/v1').existsSync(), isFalse);
    },
  );

  test(
    'a version that cannot be written keeps the folder that was there',
    () async {
      offer(await makeScenePack(temp, ['pencil-test-a']));
      await pack.download();
      Directory('${folder().path}/pack.json.part').createSync();

      await pack.download();

      expect(pack.value.error, Strings.scenePackDownloadFailed);
      expect(Directory('${folder().path}/v1').existsSync(), isTrue);
    },
  );

  test(
    'a half-unpacked folder of a killed app goes at the next start',
    () async {
      File('${folder().path}/v1.part/x').createSync(recursive: true);

      await pack.restore();

      expect(Directory('${folder().path}/v1.part').existsSync(), isFalse);
    },
  );

  test('nothing downloads until download is called', () async {
    offer(await makeScenePack(temp, ['pencil-test-a']));
    await pack.restore();

    expect(requests, 0);
    expect(pack.value.installedVersion, isNull);
    expect(installedIds(), isEmpty);
    expect(scenePackView(pack.value, refresh.manifest), PackView.notDownloaded);
  });

  test('a good pack is unpacked and its scenes join the list', () async {
    offer(await makeScenePack(temp, ['pencil-test-a', 'ink-test-b']));

    await pack.download();

    expect(pack.value.installedVersion, 1);
    expect(pack.value.error, isNull);
    expect(installedIds(), ['pencil-test-a', 'ink-test-b']);
    final files = Directory('${folder().path}/v1');
    for (final name in sceneFiles('pencil-test-a')) {
      expect(File('${files.path}/$name').existsSync(), isTrue, reason: name);
    }
    expect(
      folder().existsSync()
          ? folder().listSync().where((f) => f.path.endsWith('.partial'))
          : const <Object>[],
      isEmpty,
    );
    final art = ScenePackLibrary.installed.value.artOf('pencil-test-a')!;
    expect(art.day.folder, files.path);
    expect(art.day.sky, 'pencil-test-a/sky-tall.webp');
    expect(
      allScenes.map((s) => s.id),
      containsAll(['pencil-test-a', 'ink-test-b']),
    );
    expect(sceneById('pencil-test-a')!.fromPack, isTrue);
    expect(scenePackView(pack.value, refresh.manifest), PackView.downloaded);
  });

  test('the scenes are found again after a restart', () async {
    offer(await makeScenePack(temp, ['pencil-test-a']));
    await pack.download();
    ScenePackLibrary.reset();
    pack.dispose();

    pack = make();
    await pack.restore();

    expect(pack.value.installedVersion, 1);
    expect(installedIds(), ['pencil-test-a']);
  });

  test('a file deleted from the phone means no pack at start', () async {
    offer(await makeScenePack(temp, ['pencil-test-a']));
    await pack.download();
    File('${folder().path}/v1/pencil-test-a/strip-1.webp').deleteSync();
    pack.dispose();

    pack = make();
    await pack.restore();

    expect(pack.value.installedVersion, isNull);
    expect(installedIds(), isEmpty);
    expect(sceneById('pencil-test-a'), isNull);
  });

  test('a broken index on the phone means no pack at start', () async {
    offer(await makeScenePack(temp, ['pencil-test-a']));
    await pack.download();
    File('${folder().path}/v1/$scenePackIndex').writeAsStringSync('{');
    pack.dispose();

    pack = make();
    await pack.restore();

    expect(pack.value.installedVersion, isNull);
    expect(installedIds(), isEmpty);
  });

  test('no folder at all is no pack, not an error', () async {
    await pack.restore();
    expect(pack.value.installedVersion, isNull);
    expect(pack.value.error, isNull);
  });

  group('a bad download keeps the old pack', () {
    Future<void> installFirst() async {
      offer(await makeScenePack(temp, ['pencil-test-a']));
      await pack.download();
      expect(installedIds(), ['pencil-test-a']);
    }

    Future<void> expectOldKept() async {
      expect(pack.value.installedVersion, 1);
      expect(pack.value.error, Strings.scenePackDownloadFailed);
      expect(installedIds(), ['pencil-test-a']);
      expect(Directory('${folder().path}/v1').existsSync(), isTrue);
      expect(Directory('${folder().path}/v2').existsSync(), isFalse);
      expect(
        folder().existsSync()
            ? folder().listSync().where((f) => f.path.endsWith('.partial'))
            : const <Object>[],
        isEmpty,
      );
    }

    test('a wrong hash', () async {
      await installFirst();
      final next = await makeScenePack(temp, ['pencil-test-a', 'ink-test-b']);
      final other = Uint8List.fromList(next)..[next.length - 1] ^= 1;
      offer(next, version: 2, serve: other);

      await pack.download();
      await expectOldKept();
    });

    test('an index that is not JSON', () async {
      await installFirst();
      offer(
        await makeScenePack(temp, ['ink-test-b'], index: 'nope'),
        version: 2,
      );

      await pack.download();
      await expectOldKept();
    });

    test('a file the index names is missing from the pack', () async {
      await installFirst();
      offer(
        await makeScenePack(
          temp,
          ['ink-test-b'],
          skip: {'ink-test-b/strip-1-dark.webp'},
        ),
        version: 2,
      );

      await pack.download();
      await expectOldKept();
    });

    test('a file outside its scene folder', () async {
      await installFirst();
      final entry = sceneEntry('ink-test-b');
      (entry['diorama']! as Map)['sky'] = '../escape.webp';
      offer(
        await makeScenePack(
          temp,
          ['ink-test-b'],
          index: jsonEncode({
            'schema': 1,
            'scenes': [entry],
          }),
        ),
        version: 2,
      );

      await pack.download();
      await expectOldKept();
      expect(File('${temp.path}/escape.webp').existsSync(), isFalse);
    });

    test('the host answers 404', () async {
      await installFirst();
      offer(await makeScenePack(temp, ['ink-test-b']), version: 2);
      served = null;

      await pack.download();
      await expectOldKept();
    });
  });

  test('an update replaces the old version folder', () async {
    offer(await makeScenePack(temp, ['pencil-test-a']));
    await pack.download();
    offer(
      await makeScenePack(temp, ['pencil-test-a', 'ink-test-b']),
      version: 2,
    );
    expect(
      scenePackView(pack.value, refresh.manifest),
      PackView.updateAvailable,
    );

    await pack.download();

    expect(pack.value.installedVersion, 2);
    expect(installedIds(), ['pencil-test-a', 'ink-test-b']);
    expect(Directory('${folder().path}/v1').existsSync(), isFalse);
    expect(Directory('${folder().path}/v2').existsSync(), isTrue);
  });

  test('remove deletes the files and takes the scenes off the list', () async {
    offer(await makeScenePack(temp, ['pencil-test-a']));
    await pack.download();

    await pack.remove();

    expect(pack.value.installedVersion, isNull);
    expect(folder().existsSync(), isFalse);
    expect(installedIds(), isEmpty);
    expect(sceneById('pencil-test-a'), isNull);
  });

  test('the image kill switch does not apply to the scene pack', () async {
    final bytes = await makeScenePack(temp, ['pencil-test-a']);
    served = bytes;
    refresh.held = HeldRefresh.withScenes(scenePackEntry(bytes), images: false);

    await pack.download();

    expect(pack.value.installedVersion, 1);
  });

  test('a manifest without a scene pack downloads nothing', () async {
    refresh.held = HeldRefresh.withScenes(null);
    await pack.download();
    expect(requests, 0);
    expect(pack.value.installedVersion, isNull);
  });
}
