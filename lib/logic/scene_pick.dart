import 'dart:math';

import '../models/app_settings.dart';
import '../ui/screens/settings/scenes.dart';

/// The scenes the random pick may choose from: the free ones and the ones a
/// tip has unlocked, narrowed to [style]. A style with no scene left falls
/// back to every available scene, so the list is never empty.
List<SceneInfo> randomCandidates(
  SceneStyleSet style,
  Iterable<String> unlocked,
) {
  final available = [
    for (final scene in allScenes)
      if (scene.isAvailable(unlocked)) scene,
  ];
  final styled = [
    for (final scene in available)
      if (style == SceneStyleSet.both || scene.style.name == style.name) scene,
  ];
  return styled.isEmpty ? available : styled;
}

/// Picks one scene at random for "change each time" (owner decision Q21).
/// Pass a seeded [random] in tests.
SceneInfo pickScene(
  SceneStyleSet style,
  Iterable<String> unlocked,
  Random random,
) {
  final candidates = randomCandidates(style, unlocked);
  return candidates[random.nextInt(candidates.length)];
}

/// The scene of this app start. A fixed scene in the settings always wins. With
/// "change each time" the first call picks a scene and every later call gives
/// the same one, until the style choice no longer fits it: then a new pick
/// follows the new style.
class SceneSession {
  SceneSession({Random? random}) : _random = random ?? Random();

  final Random _random;
  SceneInfo? _picked;

  /// Where Home's scene stands: the scroll offset its layers last slid to
  /// (already clamped). A page pushed over Home draws the scene at this
  /// offset, so the two copies line up while one route fades over the other.
  double scroll = 0;

  /// The scene to show with [settings].
  SceneInfo current(AppSettings settings) {
    final fixed = sceneById(
      settings.scenery,
      unlocked: settings.unlockedScenes,
    );
    if (fixed != null) return fixed;
    final picked = _picked;
    final candidates = randomCandidates(
      settings.sceneStyle,
      settings.unlockedScenes,
    );
    if (picked != null && candidates.contains(picked)) return picked;
    return _picked = pickScene(
      settings.sceneStyle,
      settings.unlockedScenes,
      _random,
    );
  }
}
