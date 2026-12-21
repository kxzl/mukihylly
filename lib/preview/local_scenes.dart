import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/catalog_refresh.dart';
import '../data/scene_pack_library.dart';
import '../models/manifest.dart';
import '../models/scene_art.dart';

/// Preview only (`?scenes=offer|local`): a refresh whose manifest offers a
/// scene pack of [scenePackBytes] (unknown when null), so the Settings row
/// shows its download. Nothing is fetched.
class PreviewSceneRefresh extends CatalogRefresh {
  PreviewSceneRefresh({required super.repository, this.scenePackBytes})
    : super(manifestUrl: '');

  final int? scenePackBytes;

  @override
  Manifest get manifest => Manifest(
    version: 1,
    catalog: ManifestFile(url: 'catalog.json', sha256: '0' * 64),
    scenes: ManifestFile(
      url: 'scenes.pack',
      sha256: '0' * 64,
      bytes: scenePackBytes,
      version: 1,
    ),
  );
}

/// Preview only (`?scenes=local`): lists the scenes of an unpacked scene pack
/// served next to the page as `localscenes/` (written by
/// `tools/scenes/build_pack.py --extract`), as if the pack were downloaded.
/// The pictures load from there over http. False when there is no index, so
/// the preview runs on without the pack.
Future<bool> loadLocalScenes(Uri base) async {
  try {
    final res = await http.get(base.resolve('scenes-pack.json'));
    if (res.statusCode != 200) return false;
    final scenes = parseScenePackIndex(
      utf8.decode(res.bodyBytes),
      folder: base.toString(),
    );
    ScenePackLibrary.installed.value = InstalledScenes(scenes);
    return true;
  } catch (_) {
    return false;
  }
}
