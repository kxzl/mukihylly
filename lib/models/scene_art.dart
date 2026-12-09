import 'dart:convert';

/// One cut-out layer of a scene: a picture placed from the bottom of the page.
class SceneStrip {
  const SceneStrip({
    required this.file,
    required this.y,
    required this.x,
    required this.w,
    this.shadow,
  });

  /// Path under `assets/scenes/`.
  final String file;

  /// Path of the strip's flat shadow mask under `assets/scenes/` (same
  /// anchor and box as the strip, half resolution, one ink colour), or null
  /// for no shadow (owner decision D4).
  final String? shadow;

  /// Height of the strip's bottom edge above the page bottom, as a fraction of
  /// the page height. Negative when the strip reaches below the page.
  final double y;

  /// Left edge and width, as fractions of the page width.
  final double x;
  final double w;

  /// True when the strip sits on the bottom edge of the page, so sliding it up
  /// would open a gap under it.
  bool get touchesBottom => y <= 0;
}

/// The layers of one scene in one mode: the sky and the strips from back to
/// front. The whole scene is drawn behind the page. Strip [front] and every
/// strip after it only stay still when the page scrolls; the strips before it
/// slide a little (see `SceneDiorama`). No strip is drawn over the UI.
class SceneArt {
  const SceneArt({
    required this.sky,
    required this.strips,
    required this.front,
  });

  /// Path of the tall sky under `assets/scenes/`.
  final String sky;
  final List<SceneStrip> strips;

  /// Index of the front strip: the first one that does not slide on scroll.
  final int front;

  /// Reads one `diorama` or `diorama_dark` block, or returns null when it is
  /// missing or broken.
  static SceneArt? fromJson(Object? json) {
    if (json is! Map) return null;
    final sky = json['sky'];
    final raw = json['strips'];
    if (sky is! String || raw is! List) return null;
    final strips = <SceneStrip>[];
    for (final item in raw) {
      if (item is! Map) return null;
      final file = item['file'];
      if (file is! String) return null;
      strips.add(
        SceneStrip(
          file: file,
          y: _number(item['y'], 0),
          x: _number(item['x'], 0),
          w: _number(item['w'], 1),
          shadow: item['shadow'] is String ? item['shadow'] as String : null,
        ),
      );
    }
    final front = json['front'];
    return SceneArt(
      sky: sky,
      strips: strips,
      front: front is int && front >= 0 && front < strips.length
          ? front
          : strips.length - 1,
    );
  }

  static double _number(Object? value, double fallback) =>
      value is num ? value.toDouble() : fallback;
}

/// The day and the evening version of one scene.
class SceneArtSet {
  const SceneArtSet({required this.day, required this.dark});

  final SceneArt day;
  final SceneArt dark;

  /// The version for the current mode.
  SceneArt forBrightness({required bool dark}) => dark ? this.dark : day;
}

/// Reads `assets/scenes/scenes.json` into the art of each scene, by scene id.
/// A scene with a missing or broken block is left out, so it shows plain
/// paper. Bad JSON gives an empty map.
Map<String, SceneArtSet> parseSceneArt(String source) {
  final Object? decoded;
  try {
    decoded = jsonDecode(source);
  } on FormatException {
    return const {};
  }
  if (decoded is! List) return const {};
  final result = <String, SceneArtSet>{};
  for (final item in decoded) {
    if (item is! Map) continue;
    final id = item['id'];
    final day = SceneArt.fromJson(item['diorama']);
    final dark = SceneArt.fromJson(item['diorama_dark']);
    if (id is String && day != null && dark != null) {
      result[id] = SceneArtSet(day: day, dark: dark);
    }
  }
  return result;
}
