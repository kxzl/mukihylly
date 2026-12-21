import 'dart:math';

import '../models/app_settings.dart';
import '../ui/screens/settings/scenes.dart';

/// The scenes the random pick may choose from: the free ones and the ones use
/// has unlocked, narrowed to [style] and, given [date], to the scenes of that
/// season and date (`SceneInfo.inSeason`). A narrowing that leaves no scene is
/// skipped, so the list is never empty.
List<SceneInfo> randomCandidates(
  SceneStyleSet style,
  Iterable<String> unlocked, {
  DateTime? date,
}) {
  final available = [
    for (final scene in allScenes)
      if (scene.isAvailable(unlocked)) scene,
  ];
  final styled = [
    for (final scene in available)
      if (style == SceneStyleSet.both || scene.style.name == style.name) scene,
  ];
  final base = styled.isEmpty ? available : styled;
  if (date == null) return base;
  final seasonal = [
    for (final scene in base)
      if (scene.inSeason(date)) scene,
  ];
  return seasonal.isEmpty ? base : seasonal;
}

/// Picks one scene at random for "change each time" (owner decision Q21).
/// Pass a seeded [random] in tests.
SceneInfo pickScene(
  SceneStyleSet style,
  Iterable<String> unlocked,
  Random random, {
  DateTime? date,
}) {
  final candidates = randomCandidates(style, unlocked, date: date);
  return candidates[random.nextInt(candidates.length)];
}

/// The scene of this app start. A fixed scene in the settings always wins. With
/// "change each time" the first call picks a scene and every later call gives
/// the same one, until the style choice no longer fits it: then a new pick
/// follows the new style.
class SceneSession {
  SceneSession({Random? random, DateTime Function()? clock})
    : _random = random ?? Random(),
      _clock = clock ?? DateTime.now;

  final Random _random;

  /// Today, for the season of "change each time".
  final DateTime Function() _clock;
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
    final date = _clock();
    final candidates = randomCandidates(
      settings.sceneStyle,
      settings.unlockedScenes,
      date: date,
    );
    if (picked != null && candidates.contains(picked)) return picked;
    return _picked = pickScene(
      settings.sceneStyle,
      settings.unlockedScenes,
      _random,
      date: date,
    );
  }
}
