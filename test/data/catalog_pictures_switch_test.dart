import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_images.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/models/mug.dart';

import '../helpers/fake_host.dart';
import '../helpers/wait_for.dart';

/// `MUKI_CATALOG_PICTURES` and the manifest's `images_enabled`: pictures show
/// only if both allow it.
void main() {
  late Directory temp;
  late FakeHost host;
  late CatalogRefresh refresh;
  late ImagePackRepository pack;
  late CatalogImages images;
  const mug = Mug(id: 'a', name: 'Mug A', image: 'a.webp');
  final own = MemoryImage(File('assets/ui/grain.png').readAsBytesSync());

  setUp(() {
    temp = Directory.systemTemp.createTempSync('pictures_switch');
    host = FakeHost();
  });

  tearDown(() {
    AppConfig.debugCatalogPictures = null;
    images.dispose();
    pack.dispose();
    refresh.dispose();
    temp.deleteSync(recursive: true);
  });

  /// A published catalog and image pack, the manifest read.
  Future<void> start({bool? imagesEnabled}) async {
    final build = File('${temp.path}/build.mkh');
    await (PackWriter()..addBytes('a.webp', [1, 2, 3])).writeTo(build);
    final bytes = build.readAsBytesSync();
    final catalog = catalogBytes(2);
    host.publish(
      manifestBytes(
        catalog: catalog,
        pack: bytes,
        imagesEnabled: imagesEnabled,
      ),
      catalog: catalog,
      pack: bytes,
    );
    final catalogs = CatalogRepository(
      cache: CatalogCache(() async => temp),
      loadBundled: () async =>
          File('assets/catalog/sample.json').readAsBytesSync(),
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
      newClient: host.client,
    );
    images = CatalogImages(pack: pack, refresh: refresh);
  }

  test('a build allows pictures unless it says otherwise', () async {
    await start();
    expect(
      AppConfig.catalogPictures,
      const bool.fromEnvironment('MUKI_CATALOG_PICTURES', defaultValue: true),
    );
  });

  for (final (build, manifest) in [
    (true, true),
    (true, false),
    (false, true),
    (false, false),
  ]) {
    final shown = build && manifest;
    test('build $build, manifest $manifest: downloaded and shown: '
        '$shown', () async {
      AppConfig.debugCatalogPictures = build;
      await start(imagesEnabled: manifest);

      expect(refresh.imagesEnabled, shown);
      await pack.download();

      expect(pack.value.installedVersion, shown ? 1 : null);
      expect(host.count('.pack'), shown ? 1 : 0);
      if (shown) {
        await waitFor(() => images.active, reason: 'the pack to open');
      }
      expect(images.forMug(mug), shown ? isNotNull : isNull);
      expect(images.forMug(mug, own: own), same(own));
    });
  }

  test('a pack already on the phone is not shown, and stays', () async {
    AppConfig.debugCatalogPictures = true;
    await start();
    await pack.download();
    await waitFor(() => images.active, reason: 'the pack to open');
    images.dispose();

    AppConfig.debugCatalogPictures = false;
    pack.dispose();
    pack = ImagePackRepository(documents: () async => temp, refresh: refresh);
    await pack.restore();
    images = CatalogImages(pack: pack, refresh: refresh);

    expect(pack.value.installedVersion, 1);
    expect(images.active, isFalse);
    expect(images.forMug(mug), isNull);
    expect(images.isCutout(mug), isFalse);
    expect(images.footOf(mug), isNull);
    expect(images.forMug(mug, own: own), same(own));
    expect((await pack.packFile())!.existsSync(), isTrue);
  });
}
