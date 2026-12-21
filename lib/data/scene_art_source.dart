import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/scene_art.dart';
import 'scene_pack_library.dart';

/// Where the scene list lives in the app bundle.
const String sceneListAsset = 'assets/scenes/scenes.json';

/// Folder of the scene pictures. The files in `scenes.json` are relative to it.
const String sceneAssetFolder = 'assets/scenes/';

final Expando<Future<Map<String, SceneArtSet>>> _loaded = Expando();
final Expando<Map<String, SceneArtSet>> _done = Expando();

/// The scene art of [bundle] once [loadSceneArt] has finished loading it,
/// else null. A page pushed later draws its scene in its first frame.
Map<String, SceneArtSet>? loadedSceneArt(AssetBundle bundle) => _done[bundle];

/// Loads the art of every scene from [bundle], once per bundle. A missing or
/// broken file gives an empty map, never an error. Only a successful load is
/// kept: after a failure the next call tries again.
Future<Map<String, SceneArtSet>> loadSceneArt(AssetBundle bundle) {
  final cached = _loaded[bundle];
  if (cached != null) return cached;
  // Decoded here, not with loadString: past 50 KB that hands the text to an
  // isolate, which costs more than it saves for a file this small.
  final future = Future.sync(() => bundle.load(sceneListAsset))
      .then(
        (data) => _done[bundle] = parseSceneArt(
          utf8.decode(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          ),
        ),
      )
      .catchError((Object _) {
        _loaded[bundle] = null;
        return const <String, SceneArtSet>{};
      });
  return _loaded[bundle] = future;
}

/// The art of scene [id]: the bundled one from [bundled] (the result of
/// [loadSceneArt], or null while it loads), else the scene pack's, else null.
SceneArtSet? sceneArtOf(Map<String, SceneArtSet>? bundled, String id) =>
    bundled?[id] ?? ScenePackLibrary.installed.value.artOf(id);
