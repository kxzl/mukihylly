import '../../../models/app_settings.dart';
import '../../../strings.dart';

/// A scene the user can pick: its id, title and style, as in
/// `assets/scenes/scenes.json`. The pictures are read from the json by the
/// scene art loader.
class SceneInfo {
  const SceneInfo(
    this.id,
    this.title,
    this.style, {
    this.tipUnlocks = false,
    this.treatUnlocks = false,
  });

  final String id;

  /// The scene name. Scene names are data, like the catalog.
  final String title;

  /// [SceneStyleSet.pencil] or [SceneStyleSet.ink].
  final SceneStyleSet style;

  /// True for a scene that a tip unlocks (Q22). It is listed greyed until its
  /// id is in [AppSettings.unlockedScenes].
  final bool tipUnlocks;

  /// True for the scenes every user unlocks together after 14 days or 10 owned
  /// mugs. They are listed greyed, with the progress, until their ids are in
  /// [AppSettings.unlockedScenes].
  final bool treatUnlocks;

  /// The line under the title: what kind of picture it is.
  String get styleNote => switch (style) {
    SceneStyleSet.ink => Strings.sceneryInkNote,
    _ => Strings.sceneryPencilNote,
  };

  /// Whether the user can pick this scene, given the [unlocked] ids.
  bool isAvailable(Iterable<String> unlocked) =>
      !(tipUnlocks || treatUnlocks) || unlocked.contains(id);
}

/// The scenes that are free to pick. A test checks this list against
/// `assets/scenes/scenes.json`.
const List<SceneInfo> scenes = [
  SceneInfo('pencil-snowy-pond', 'Snowy Pond', SceneStyleSet.pencil),
  SceneInfo('pencil-meadow-day', 'Meadow Day', SceneStyleSet.pencil),
  SceneInfo('pencil-sea-rocks', 'Sea Rocks', SceneStyleSet.pencil),
  SceneInfo('ink-spruce-wood', 'Spruce Wood', SceneStyleSet.ink),
  SceneInfo('ink-sea-rocks', 'Sea Rocks', SceneStyleSet.ink),
  SceneInfo('ink-meadow-day', 'Meadow Day', SceneStyleSet.ink),
  SceneInfo('ink-starry-verandah', 'Starry Verandah', SceneStyleSet.ink),
];

/// The scenes that a tip unlocks (`"unlock": "tip"` in
/// `assets/scenes/scenes.json`). Each tip unlocks one of them, the user's
/// choice. A test checks this list against `scenes.json`.
const List<SceneInfo> tipScenes = [
  SceneInfo(
    'ink-northern-lights',
    'Northern Lights',
    SceneStyleSet.ink,
    tipUnlocks: true,
  ),
  SceneInfo(
    'ink-aurora-curtains',
    'Aurora Curtains',
    SceneStyleSet.ink,
    tipUnlocks: true,
  ),
  SceneInfo(
    'ink-paper-aurora',
    'Paper Aurora',
    SceneStyleSet.ink,
    tipUnlocks: true,
  ),
];

/// The scenes everyone unlocks with use, all together (`"unlock": "treat"` in
/// `assets/scenes/scenes.json`). A test checks this list against
/// `scenes.json`.
const List<SceneInfo> treatScenes = [
  SceneInfo(
    'pencil-midsummer-night',
    'Midsummer Night',
    SceneStyleSet.pencil,
    treatUnlocks: true,
  ),
  SceneInfo(
    'pencil-bonfire-shore',
    'Bonfire Shore',
    SceneStyleSet.pencil,
    treatUnlocks: true,
  ),
  SceneInfo(
    'pencil-midsummer-meadow',
    'Midsummer Meadow',
    SceneStyleSet.pencil,
    treatUnlocks: true,
  ),
];

/// Every scene the Scenery screen lists: the free ones, then the treat ones,
/// then the tip ones.
const List<SceneInfo> allScenes = [...scenes, ...treatScenes, ...tipScenes];

/// The scene with [id] that the user can pick given the [unlocked] ids, or
/// null for the random choice, an id that is gone or a scene still locked.
SceneInfo? sceneById(String id, {Iterable<String> unlocked = const []}) {
  for (final scene in allScenes) {
    if (scene.id == id && scene.isAvailable(unlocked)) return scene;
  }
  return null;
}
