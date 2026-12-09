// Entry point of the web preview, a design tool: not part of the app. Never imported by `lib/main.dart`;
// build it with `flutter build web -t lib/main_preview.dart` (`tools/preview.sh`).
import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'data/catalog_cache.dart';
import 'data/catalog_repository.dart';
import 'data/collection_store.dart';
import 'font_licenses.dart';
import 'models/app_settings.dart';
import 'preview/kit_gallery.dart';
import 'preview/memory_collection_file.dart';
import 'ui/pencil/pencil.dart';
import 'ui/scene/scene_precache.dart';
import 'preview/preview_config.dart';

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
  final view = WidgetsBinding.instance.platformDispatcher.implicitView;
  if (view != null) {
    final binding = WidgetsBinding.instance;
    unawaited(
      ScenePrecache.holdFirstFrame(
        ScenePrecache.warmStart(
          settings: collection.value.settings,
          random: Random(sceneSeed),
          view: view,
        ),
        cap: const Duration(seconds: 5),
        defer: binding.deferFirstFrame,
        allow: binding.allowFirstFrame,
      ),
    );
  }
  runApp(
    MukihyllyApp(
      repository: repository,
      collection: collection,
      random: Random(sceneSeed),
    ),
  );
}
