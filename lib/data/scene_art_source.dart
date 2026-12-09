import 'package:flutter/services.dart';

import '../models/scene_art.dart';

/// Where the scene list lives in the app bundle.
const String sceneListAsset = 'assets/scenes/scenes.json';

/// Folder of the scene pictures. The files in `scenes.json` are relative to it.
const String sceneAssetFolder = 'assets/scenes/';

final Expando<Future<Map<String, SceneArtSet>>> _loaded = Expando();

/// Loads the art of every scene from [bundle], once per bundle. A missing or
/// broken file gives an empty map, never an error. Only a successful load is
/// kept: after a failure the next call tries again.
Future<Map<String, SceneArtSet>> loadSceneArt(AssetBundle bundle) {
  final cached = _loaded[bundle];
  if (cached != null) return cached;
  final future = Future.sync(() => bundle.loadString(sceneListAsset))
      .then(parseSceneArt)
      .catchError((Object _) {
        _loaded[bundle] = null;
        return const <String, SceneArtSet>{};
      });
  return _loaded[bundle] = future;
}
