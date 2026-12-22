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
    this.folder,
    this.open = false,
  });

  /// True when the sky is drawn with loose ends and wants no frame: a book
  /// page then stands it up with the strips, over the wall panel, instead of
  /// cutting it to the panel. False for a sky that is a whole sheet.
  final bool open;

  /// Path of the tall sky under `assets/scenes/` (or under [folder]).
  final String sky;

  /// Where the files of a scene from the downloaded scene pack are: a folder
  /// on the phone (or, in the web preview only, a web address ending in `/`).
  /// Null for a bundled scene, whose files are assets under `assets/scenes/`.
  final String? folder;

  /// Every file this art names: the sky, then each strip and its shadow.
  Iterable<String> get files sync* {
    yield sky;
    for (final strip in strips) {
      yield strip.file;
      final shadow = strip.shadow;
      if (shadow != null) yield shadow;
    }
  }

  final List<SceneStrip> strips;

  /// Index of the front strip: the first one that does not slide on scroll.
  final int front;

  /// Reads one `diorama` or `diorama_dark` block, or returns null when it is
  /// missing or broken. [folder] is set for a scene of the scene pack.
  static SceneArt? fromJson(Object? json, {String? folder}) {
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
      folder: folder,
      open: json['open'] == true,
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

/// One scene of the downloaded scene pack: what the Scenery list shows and
/// its art, whose files are under [SceneArt.folder].
class PackScene {
  const PackScene({
    required this.id,
    required this.title,
    required this.style,
    required this.art,
  });

  final String id;

  /// The scene name, as data (like the bundled scene titles).
  final String title;

  /// `pencil` or `ink`.
  final String style;
  final SceneArtSet art;
}

/// Reads `scenes-pack.json`, the index of the scene pack
/// (`{"schema":1,"scenes":[{id, title, style, diorama, diorama_dark}]}`),
/// with the files under [folder]. Strict, unlike [parseSceneArt]: a pack
/// with a bad index is refused whole, so it throws a [FormatException] for a
/// wrong schema, a scene without a plain id, title, known style or both
/// blocks, a repeated id, or a file outside the scene's own folder.
List<PackScene> parseScenePackIndex(String source, {required String folder}) {
  final Object? decoded = jsonDecode(source);
  final list = decoded is Map && decoded['schema'] == 1
      ? decoded['scenes']
      : null;
  if (list is! List) {
    throw const FormatException('Scene pack index needs schema 1 and scenes');
  }
  final plainId = RegExp(r'^[a-z0-9-]+$');
  final seen = <String>{};
  final out = <PackScene>[];
  for (final item in list) {
    if (item is! Map) throw const FormatException('Bad scene pack entry');
    final id = item['id'];
    final title = item['title'];
    final style = item['style'];
    if (id is! String || !plainId.hasMatch(id) || !seen.add(id)) {
      throw FormatException('Bad or repeated scene id', id);
    }
    if (title is! String || title.trim().isEmpty) {
      throw FormatException('Scene has no title', id);
    }
    if (style != 'pencil' && style != 'ink') {
      throw FormatException('Scene has no known style', id);
    }
    final day = SceneArt.fromJson(item['diorama'], folder: folder);
    final dark = SceneArt.fromJson(item['diorama_dark'], folder: folder);
    if (day == null || dark == null) {
      throw FormatException('Scene has no day and evening art', id);
    }
    for (final file in [...day.files, ...dark.files]) {
      final parts = file.split('/');
      if (parts.length < 2 ||
          parts.first != id ||
          parts.any((p) => p.isEmpty || p == '.' || p == '..') ||
          file.contains(r'\')) {
        throw FormatException('Scene file outside its folder', file);
      }
    }
    out.add(
      PackScene(
        id: id,
        title: title,
        style: style as String,
        art: SceneArtSet(day: day, dark: dark),
      ),
    );
  }
  return out;
}
