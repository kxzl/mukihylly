// Entry point of the web preview, a design tool: not part of the app. Never imported by `lib/main.dart`;
// build it with `flutter build web -t lib/main_preview.dart` (`tools/preview.sh`).
import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'data/catalog_cache.dart';
import 'data/catalog_images.dart';
import 'data/catalog_refresh.dart';
import 'data/catalog_repository.dart';
import 'data/collection_store.dart';
import 'data/image_pack_repository.dart';
import 'data/image_pack_state.dart';
import 'data/scene_pack_repository.dart';
import 'font_licenses.dart';
import 'logic/scene_pick.dart';
import 'models/app_settings.dart';
import 'models/mug.dart';
import 'preview/book_gallery.dart';
import 'preview/kit_gallery.dart';
import 'preview/local_pack.dart';
import 'preview/local_scenes.dart';
import 'preview/memory_collection_file.dart';
import 'preview/preview_config.dart';
import 'ui/book/book_preview.dart';
import 'ui/book/paper_lift.dart';
import 'ui/pencil/pencil.dart';
import 'ui/scene/scene_precache.dart';

/// Runs the real [MukihyllyApp] in a browser, with the bundled sample catalog
/// and an in-memory collection. The page address chooses what it shows: the
/// route as the hash (`#/missing`), the rest as query parameters (see
/// [PreviewConfig]). No camera, photo storage, store or network is wired.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  final config = PreviewConfig.fromQuery(Uri.base.queryParameters);
  // The pencil kit's grain tile, as the app makes it at start-up: never
  // awaited, the kit draws plain paper until it is ready.
  unawaited(PencilGrain.ensure());
  BookPreview.turnFrom = config.turnFrom;
  BookPreview.turnT = config.turnT;
  BookPreview.scroll = config.scroll;
  PaperLiftScrollBehavior.platformOverride = TargetPlatform.values
      .asNameMap()[config.platform];
  // `#/kit`: the kit gallery instead of the app.
  if (Uri.base.fragment.startsWith('/kit')) {
    runApp(
      KitGalleryApp(
        // `#/kit2`: the second page (the round 2 pieces).
        page: Uri.base.fragment.startsWith('/kit2') ? 2 : 1,
        dark: config.theme == ThemeSetting.dark,
        reduced: config.motion != MotionSetting.full,
      ),
    );
    return;
  }
  if (Uri.base.fragment.startsWith('/book')) {
    final store = CollectionStore(
      file: MemoryCollectionFile(),
      saveDelay: const Duration(days: 1),
    );
    store.value = CollectionState(settings: config.settings, loaded: true);
    final seed = Random().nextInt(0x7fffffff);
    _holdForScene(store, seed);
    runApp(
      BookGalleryApp(
        dark: config.theme == ThemeSetting.dark,
        reduced: config.motion == MotionSetting.reduced,
        page: config.page,
        store: store,
        session: SceneSession(random: Random(seed)),
      ),
    );
    return;
  }
  final repository = CatalogRepository(
    cache: CatalogCache(
      () => Future.error(
        UnsupportedError('The preview has no documents folder.'),
      ),
    ),
  );
  // Reads the bundled sample catalog: the cache has nothing.
  await repository.load();
  final catalog = repository.value.catalog;
  final collection = CollectionStore(
    file: MemoryCollectionFile(),
    saveDelay: const Duration(days: 1),
  );
  collection.value = CollectionState(
    entries: catalog == null ? const {} : config.entries(catalog),
    settings: config.settings,
    loaded: true,
  );
  // Holds the first frame until the scene is decoded, so a shot taken at any
  // time (Chrome's virtual time never lets the stand-up play) shows the scene
  // at rest. Only here: the app's own start-up (`main.dart`) draws paper
  // first. The seed stays below 2^31 (`1 << 32` is 0 on the web).
  final sceneSeed = Random().nextInt(0x7fffffff);
  // `?scenes=offer|local`: the scene pack row offers the pack, or the pack's
  // scenes are listed from a folder next to the page. Before the scene is
  // picked, so a pack scene can be the one shown.
  CatalogRefresh? refresh;
  ScenePackRepository? scenePack;
  final scenesShown = config.scenePack;
  if (scenesShown != null) {
    final sceneRefresh = refresh = PreviewSceneRefresh(
      repository: repository,
      scenePackBytes: config.scenePackBytes,
    );
    final pack = scenePack = ScenePackRepository(
      documents: () async => throw UnsupportedError('No documents folder.'),
      refresh: sceneRefresh,
    );
    if (scenesShown == PreviewScenePack.local &&
        await loadLocalScenes(Uri.base.resolve('localscenes/'))) {
      pack.value = const ImagePackState(installedVersion: 1);
    }
  }
  _holdForScene(collection, sceneSeed);
  // `?pack=local`: the sample mugs show the pictures of a pack folder next to
  // the page (see [LocalPackImages]). No folder, no change.
  ImagePackRepository? imagePack;
  CatalogImages? images;
  if (config.localPack) {
    final base = Uri.base.resolve('localpack/');
    final byMug = await LocalPackImages.deal(base, [
      for (final mug in catalog?.mugs ?? const <Mug>[]) mug.id,
    ]);
    if (byMug != null) {
      final packRefresh = refresh ??= CatalogRefresh(
        repository: repository,
        manifestUrl: '',
      );
      imagePack = ImagePackRepository(
        documents: () async => throw UnsupportedError('No documents folder.'),
        refresh: packRefresh,
      );
      images = LocalPackImages(
        pack: imagePack,
        refresh: refresh,
        byMug: byMug,
        base: base,
      );
    }
  }
  final app = MukihyllyApp(
    repository: repository,
    collection: collection,
    refresh: refresh,
    imagePack: imagePack,
    scenePack: scenePack,
    images: images,
    random: Random(sceneSeed),
  );
  // `text=1.54` stands for a phone set to large text.
  runApp(
    config.phoneText == 1
        ? app
        : Builder(
            builder: (context) => MediaQuery(
              data: MediaQueryData.fromView(View.of(context))
                  .copyWith(textScaler: TextScaler.linear(config.phoneText)),
              child: app,
            ),
          ),
  );
}

/// Holds the first frame until the scene of [store]'s settings is decoded
/// (at most 5 s), so a shot shows the scene at rest.
void _holdForScene(CollectionStore store, int seed) {
  final view = WidgetsBinding.instance.platformDispatcher.implicitView;
  if (view == null) return;
  final binding = WidgetsBinding.instance;
  unawaited(
    ScenePrecache.holdFirstFrame(
      ScenePrecache.warmStart(
        settings: store.value.settings,
        random: Random(seed),
        view: view,
      ),
      cap: const Duration(seconds: 5),
      defer: binding.deferFirstFrame,
      allow: binding.allowFirstFrame,
    ),
  );
}
