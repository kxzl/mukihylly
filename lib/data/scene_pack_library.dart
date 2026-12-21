import 'package:flutter/foundation.dart';

import '../models/scene_art.dart';

/// The scenes of the downloaded scene pack the app can show now, in the
/// order of the pack index.
@immutable
class InstalledScenes {
  const InstalledScenes(this.scenes);

  /// No scene pack on the phone.
  static const InstalledScenes none = InstalledScenes([]);

  final List<PackScene> scenes;

  /// The art of scene [id], or null when the pack has no such scene.
  SceneArtSet? artOf(String id) {
    for (final scene in scenes) {
      if (scene.id == id) return scene.art;
    }
    return null;
  }
}

/// Where the scene list and the scene art find the scenes of the scene pack.
/// One for the app, like the bundled scene list: `ScenePackRepository` sets
/// it after a restore, a download or a removal, and the Scenery list, the
/// random pick and the backdrops read it. A missing, broken or removed pack
/// is [InstalledScenes.none], so its scenes simply are not there.
abstract final class ScenePackLibrary {
  /// The installed scenes. Listen to rebuild when the pack comes or goes.
  static final ValueNotifier<InstalledScenes> installed = ValueNotifier(
    InstalledScenes.none,
  );

  /// Back to no pack (tests).
  @visibleForTesting
  static void reset() => installed.value = InstalledScenes.none;
}
