import '../../../models/app_settings.dart';
import '../../../strings.dart';

/// A scene the user can pick: its id, title and style, as in
/// `assets/scenes/scenes.json`. The pictures themselves come with the scenery
/// task (the pictures are not in the app bundle yet).
class SceneInfo {
  const SceneInfo(this.id, this.title, this.style);

  final String id;

  /// The scene name. Scene names are data, like the catalog.
  final String title;

  /// [SceneStyleSet.pencil] or [SceneStyleSet.ink].
  final SceneStyleSet style;

  /// The line under the title: what kind of picture it is.
  String get styleNote => switch (style) {
    SceneStyleSet.ink => Strings.sceneryInkNote,
    _ => Strings.sceneryPencilNote,
  };
}

/// The scenes that are free to pick. A test checks this list against
/// `assets/scenes/scenes.json`.
// TODO(design): scenes that a tip unlocks are never listed (prototype), so
// this list holds only the free ones.
const List<SceneInfo> scenes = [
  SceneInfo('pencil-snowy-pond', 'Snowy Pond', SceneStyleSet.pencil),
  SceneInfo('pencil-meadow-day', 'Meadow Day', SceneStyleSet.pencil),
  SceneInfo('pencil-sea-rocks', 'Sea Rocks', SceneStyleSet.pencil),
  SceneInfo('ink-spruce-wood', 'Spruce Wood', SceneStyleSet.ink),
  SceneInfo('ink-sea-rocks', 'Sea Rocks', SceneStyleSet.ink),
  SceneInfo('ink-meadow-day', 'Meadow Day', SceneStyleSet.ink),
  SceneInfo('ink-starry-verandah', 'Starry Verandah', SceneStyleSet.ink),
];

/// The scene with [id], or null for the random choice or an id that is gone.
SceneInfo? sceneById(String id) {
  for (final scene in scenes) {
    if (scene.id == id) return scene;
  }
  return null;
}
