import '../../../data/scene_pack_library.dart';
import '../../../models/app_settings.dart';
import '../../../models/scene_art.dart';
import '../../../strings.dart';

/// The four seasons of the northern year, by month: December to February is
/// winter, March to May spring, June to August summer, September to November
/// autumn.
enum Season {
  winter,
  spring,
  summer,
  autumn;

  /// The season of [date].
  static Season of(DateTime date) => switch (date.month) {
    12 || 1 || 2 => Season.winter,
    3 || 4 || 5 => Season.spring,
    6 || 7 || 8 => Season.summer,
    _ => Season.autumn,
  };
}

/// A window of days in every year, from one month and day to another, both
/// included. It may not run over the new year.
class DateWindow {
  const DateWindow(this.fromMonth, this.fromDay, this.toMonth, this.toDay);

  final int fromMonth, fromDay, toMonth, toDay;

  /// Whether [date] falls in the window.
  bool contains(DateTime date) {
    final day = date.month * 100 + date.day;
    return day >= fromMonth * 100 + fromDay && day <= toMonth * 100 + toDay;
  }
}

/// A scene the user can pick: its id, title and style, as in
/// `assets/scenes/scenes.json` (or, for a scene of the free scene pack, its
/// `scenes-pack.json`). The pictures are read from the json by the scene art
/// loader. Two infos with the same id are the same scene.
class SceneInfo {
  const SceneInfo(
    this.id,
    this.title,
    this.style, {
    this.treatUnlocks = false,
    this.seasons = const [],
    this.window,
    this.fromPack = false,
  });

  final String id;

  /// The scene name, as in the json. Scene names are data, like the catalog.
  final String title;

  /// The name on the screen: [title] in the app's language. A title this
  /// build does not know (a newer scene pack) stays as it is.
  String get name => _sceneNames[title]?.call() ?? title;

  /// [SceneStyleSet.pencil] or [SceneStyleSet.ink].
  final SceneStyleSet style;

  /// True for the scenes every user unlocks together after 14 days or 10 owned
  /// mugs. They are listed greyed, with the progress, until their ids are in
  /// [AppSettings.unlockedScenes].
  final bool treatUnlocks;

  /// True for a scene of the free scene pack: it is listed only while the
  /// pack is on the phone ([ScenePackLibrary]).
  final bool fromPack;

  /// The seasons this scene belongs to; empty means all year.
  final List<Season> seasons;

  /// A scene with a window shows only inside it (for example Advent), whatever
  /// [seasons] says.
  final DateWindow? window;

  /// Whether "change each time" may pick this scene on [date].
  bool inSeason(DateTime date) {
    final w = window;
    if (w != null) return w.contains(date);
    return seasons.isEmpty || seasons.contains(Season.of(date));
  }

  /// Whether the user can pick this scene, given the [unlocked] ids.
  bool isAvailable(Iterable<String> unlocked) =>
      !treatUnlocks || unlocked.contains(id);

  @override
  bool operator ==(Object other) => other is SceneInfo && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// The translated name of each scene title this build knows.
final Map<String, String Function()> _sceneNames = {
  'Snowy Pond': () => Strings.sceneSnowyPond,
  'Meadow Day': () => Strings.sceneMeadowDay,
  'Sea Rocks': () => Strings.sceneSeaRocks,
  'Spruce Wood': () => Strings.sceneSpruceWood,
  'Harbour Morning': () => Strings.sceneHarbourMorning,
  'Snowy Yard': () => Strings.sceneSnowyYard,
  'Winter Village': () => Strings.sceneWinterVillage,
  'Kitchen Table': () => Strings.sceneKitchenTable,
  'Northern Lights': () => Strings.sceneNorthernLights,
  'Starry Verandah': () => Strings.sceneStarryVerandah,
  'Midsummer Night': () => Strings.sceneMidsummerNight,
  'Bonfire Shore': () => Strings.sceneBonfireShore,
  'Midsummer Meadow': () => Strings.sceneMidsummerMeadow,
  'Autumn Lake': () => Strings.sceneAutumnLake,
  'Blueberry Forest': () => Strings.sceneBlueberryForest,
  'Rainy Window': () => Strings.sceneRainyWindow,
  'Summer Verandah': () => Strings.sceneSummerVerandah,
  'Bookshop Window': () => Strings.sceneBookshopWindow,
  'Foggy Skerries': () => Strings.sceneFoggySkerries,
  'Wood Anemones': () => Strings.sceneWoodAnemones,
  'Apple Harvest': () => Strings.sceneAppleHarvest,
  'Blue Hour Ski Track': () => Strings.sceneBlueHourSkiTrack,
  'Sauna Jetty': () => Strings.sceneSaunaJetty,
  'Advent Window': () => Strings.sceneAdventWindow,
};

/// The scenes that are free to pick. A test checks this list against
/// `assets/scenes/scenes.json`.
const List<SceneInfo> scenes = [
  SceneInfo(
    'pencil-snowy-pond',
    'Snowy Pond',
    SceneStyleSet.pencil,
    seasons: [Season.winter],
  ),
  SceneInfo(
    'pencil-meadow-day',
    'Meadow Day',
    SceneStyleSet.pencil,
    seasons: [Season.spring, Season.summer],
  ),
  SceneInfo('pencil-sea-rocks', 'Sea Rocks', SceneStyleSet.pencil),
  SceneInfo('ink-spruce-wood', 'Spruce Wood', SceneStyleSet.ink),
  SceneInfo('ink-sea-rocks', 'Sea Rocks', SceneStyleSet.ink),
  SceneInfo(
    'ink-meadow-day',
    'Meadow Day',
    SceneStyleSet.ink,
    seasons: [Season.spring, Season.summer],
  ),
  SceneInfo(
    'pencil-harbour-morning',
    'Harbour Morning',
    SceneStyleSet.pencil,
    seasons: [Season.summer],
  ),
  SceneInfo(
    'pencil-snowy-yard',
    'Snowy Yard',
    SceneStyleSet.pencil,
    seasons: [Season.winter],
  ),
  SceneInfo('pencil-kitchen-table', 'Kitchen Table', SceneStyleSet.pencil),
  SceneInfo(
    'pencil-northern-lights',
    'Northern Lights',
    SceneStyleSet.pencil,
    seasons: [Season.autumn, Season.winter],
  ),
  SceneInfo(
    'pencil-winter-village',
    'Winter Village',
    SceneStyleSet.pencil,
    seasons: [Season.winter],
  ),
  SceneInfo('pencil-starry-verandah', 'Starry Verandah', SceneStyleSet.pencil),
];

/// Scenes that are gone, and the scene that took the place of each. A choice
/// saved with an old id (on the phone or in a copy) shows the new scene. The
/// saved id itself stays as it is until the user picks again, so an older
/// version of the app still finds its own scene.
const Map<String, String> replacedScenes = {
  'ink-northern-lights': 'pencil-northern-lights',
  'ink-aurora-curtains': 'pencil-northern-lights',
  'ink-paper-aurora': 'pencil-northern-lights',
  'ink-starry-verandah': 'pencil-starry-verandah',
};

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

/// The scenes of the free scene pack this build knows, in the order the
/// Scenery screen lists them, with their seasons. They are not bundled: one
/// shows only while the downloaded pack holds it. A scene the pack has but
/// this list lacks (a newer pack) is listed after these, with the title and
/// style of the pack and no season. A test checks that none of them is in
/// `assets/scenes/scenes.json`.
const List<SceneInfo> packScenes = [
  SceneInfo(
    'pencil-autumn-lake',
    'Autumn Lake',
    SceneStyleSet.pencil,
    seasons: [Season.autumn],
    fromPack: true,
  ),
  SceneInfo(
    'pencil-blueberry-forest',
    'Blueberry Forest',
    SceneStyleSet.pencil,
    seasons: [Season.summer, Season.autumn],
    fromPack: true,
  ),
  SceneInfo(
    'pencil-rainy-window',
    'Rainy Window',
    SceneStyleSet.pencil,
    seasons: [Season.spring, Season.autumn],
    fromPack: true,
  ),
  SceneInfo(
    'pencil-summer-verandah',
    'Summer Verandah',
    SceneStyleSet.pencil,
    seasons: [Season.summer],
    fromPack: true,
  ),
  SceneInfo(
    'pencil-bookshop-window',
    'Bookshop Window',
    SceneStyleSet.pencil,
    seasons: [Season.autumn, Season.winter],
    fromPack: true,
  ),
  SceneInfo(
    'pencil-foggy-skerries',
    'Foggy Skerries',
    SceneStyleSet.pencil,
    seasons: [Season.spring, Season.autumn],
    fromPack: true,
  ),
  SceneInfo(
    'pencil-wood-anemones',
    'Wood Anemones',
    SceneStyleSet.pencil,
    seasons: [Season.spring],
    fromPack: true,
  ),
  SceneInfo(
    'pencil-apple-harvest',
    'Apple Harvest',
    SceneStyleSet.pencil,
    seasons: [Season.autumn],
    fromPack: true,
  ),
  SceneInfo(
    'pencil-blue-hour-ski',
    'Blue Hour Ski Track',
    SceneStyleSet.pencil,
    seasons: [Season.winter],
    fromPack: true,
  ),
  SceneInfo(
    'pencil-sauna-jetty',
    'Sauna Jetty',
    SceneStyleSet.pencil,
    seasons: [Season.summer],
    fromPack: true,
  ),
  SceneInfo(
    'pencil-advent-window',
    'Advent Window',
    SceneStyleSet.pencil,
    window: DateWindow(12, 1, 12, 24),
    fromPack: true,
  ),
];

/// Every scene the Scenery screen lists: the free ones, the treat ones, then
/// the ones of the scene pack on the phone. It changes when the pack comes or
/// goes ([ScenePackLibrary.installed]).
List<SceneInfo> get allScenes {
  final installed = ScenePackLibrary.installed.value;
  if (!identical(installed, _listedFor)) {
    _listedFor = installed;
    _listed = List.unmodifiable([
      ...scenes,
      ...treatScenes,
      ...installedPackScenes(installed),
    ]);
  }
  return _listed;
}

InstalledScenes? _listedFor;
List<SceneInfo> _listed = const [];

/// The scenes of [installed] as list entries: the ones [packScenes] knows in
/// its order and with its titles and seasons, then the others in the pack's
/// order. A scene the app bundles, or one that is replaced ([replacedScenes]),
/// is not listed a second time.
List<SceneInfo> installedPackScenes(InstalledScenes installed) {
  final byId = {for (final s in installed.scenes) s.id: s};
  return [
    for (final known in packScenes)
      if (byId.containsKey(known.id)) known,
    for (final s in installed.scenes)
      if (!packScenes.any((known) => known.id == s.id) &&
          !replacedScenes.containsKey(s.id) &&
          !scenes.any((bundled) => bundled.id == s.id) &&
          !treatScenes.any((bundled) => bundled.id == s.id))
        _infoOf(s),
  ];
}

SceneInfo _infoOf(PackScene scene) => SceneInfo(
  scene.id,
  scene.title,
  scene.style == 'ink' ? SceneStyleSet.ink : SceneStyleSet.pencil,
  fromPack: true,
);

/// The scene with [id] that the user can pick given the [unlocked] ids, or
/// null for the random choice, an id that is gone or a scene still locked. An
/// id in [replacedScenes] gives the scene that took its place.
SceneInfo? sceneById(String id, {Iterable<String> unlocked = const []}) {
  final wanted = replacedScenes[id] ?? id;
  for (final scene in allScenes) {
    if (scene.id == wanted && scene.isAvailable(unlocked)) return scene;
  }
  return null;
}
