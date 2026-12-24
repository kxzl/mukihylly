import '../models/app_settings.dart';
import '../models/catalog.dart';
import '../models/collection_entry.dart';
import '../ui/screens/settings/scenes.dart';

/// What the web preview shows, read from the URL query parameters.
///
/// `?theme=light|dark`, `?lang=en|nb|fi|sv`, `?owned=none|some|all`,
/// `?scene=<scene id>`, `?unlocked=1` (every treat scene unlocked),
/// `?motion=reduced|full`, `?clear=normal|clear` ("Lines and letters"), `?turn=<from>&t=<0..1>` (freeze a page change
/// from tab `<from>`, an index or a Home tab name, into the shown page at
/// `t`; motion is then full unless `motion=` says otherwise), `?scroll=<dp>`
/// (book pages start scrolled), `?platform=android|ios` (scroll like that
/// platform: a desktop browser would bounce), `?page=<n>` (the `#/book`
/// gallery's first page), `?pack=local` (give the sample mugs the pictures of
/// a folder baked by `tools/photos/cutout.py` and served as `localpack/`, see
/// `LocalPackImages`), `?scenes=offer` (the manifest offers the scene pack,
/// of `&scenebytes=<n>` bytes) or `?scenes=local` (the scene pack is on the
/// phone: the unpacked folder served as `localscenes/`, see
/// `loadLocalScenes`). The route is the hash: `#/missing`. The real app has
/// none of this: it is read only by `lib/main_preview.dart`.
class PreviewConfig {
  const PreviewConfig({
    this.theme = ThemeSetting.light,
    this.language = 'en',
    this.uiSize = UiSize.normal,
    this.phoneText = 1,
    this.owned = PreviewOwned.some,
    this.scene,
    this.unlocked = false,
    this.motion = MotionSetting.reduced,
    this.clear = ClearSetting.normal,
    this.turnFrom,
    this.turnT = 1,
    this.scroll = 0,
    this.page = 0,
    this.platform,
    this.localPack = false,
    this.scenePack,
    this.scenePackBytes,
  });

  /// Reads [query], the query parameters of the page address.
  factory PreviewConfig.fromQuery(Map<String, String> query) {
    T pick<T extends Enum>(List<T> values, String key, T fallback) =>
        values.asNameMap()[query[key]] ?? fallback;
    final turn = query['turn'];
    final turnFrom = turn == null
        ? null
        : int.tryParse(turn) ?? _tabNames.indexOf(turn);
    final frozen = turnFrom != null && turnFrom >= 0;
    return PreviewConfig(
      turnFrom: frozen ? turnFrom : null,
      turnT: (double.tryParse(query['t'] ?? '') ?? 1).clamp(0.0, 1.0),
      scroll: double.tryParse(query['scroll'] ?? '') ?? 0,
      page: int.tryParse(query['page'] ?? '') ?? 0,
      platform: query['platform'],
      localPack: query['pack'] == 'local',
      scenePack: switch (query['scenes']) {
        'offer' => PreviewScenePack.offered,
        'local' => PreviewScenePack.local,
        _ => null,
      },
      scenePackBytes: int.tryParse(query['scenebytes'] ?? ''),
      theme: pick(ThemeSetting.values, 'theme', ThemeSetting.light),
      language: query['lang'] ?? 'en',
      uiSize: pick(UiSize.values, 'size', UiSize.normal),
      phoneText: double.tryParse(query['text'] ?? '') ?? 1,
      owned: pick(PreviewOwned.values, 'owned', PreviewOwned.some),
      scene: query['scene'],
      unlocked: query['unlocked'] == '1',
      clear: pick(ClearSetting.values, 'clear', ClearSetting.normal),
      motion: pick(
        MotionSetting.values,
        'motion',
        frozen ? MotionSetting.full : MotionSetting.reduced,
      ),
    );
  }

  /// Home's tabs by name, in tab order (`HomeTab`).
  static const List<String> _tabNames = ['shelf', 'missing', 'overview'];

  /// The page a frozen change starts from, or null for none.
  final int? turnFrom;

  /// Where the frozen change stands, 0 to 1.
  final double turnT;

  /// How far book pages start scrolled, in dp.
  final double scroll;

  /// The first page of the `#/book` gallery.
  final int page;

  /// A `TargetPlatform` name to scroll like, or null for the browser's own.
  final String? platform;

  /// True to load the local pack folder next to the page (see [LocalPackImages]).
  final bool localPack;

  /// What the preview shows of the scene pack, or null for nothing.
  final PreviewScenePack? scenePack;

  /// The scene pack size the manifest names, or null for unknown.
  final int? scenePackBytes;

  final ThemeSetting theme;
  final String language;

  /// The "Text size" setting, and the phone's own font scale.
  final UiSize uiSize;
  final double phoneText;
  final PreviewOwned owned;

  /// A scene id, or null for the app's own "change each time" pick.
  final String? scene;

  /// True to unlock the scenes the treat unlocks.
  final bool unlocked;

  /// Reduced by default, so a screenshot never catches a half-played motion.
  final MotionSetting motion;
  final ClearSetting clear;

  /// The settings these parameters stand for.
  AppSettings get settings => AppSettings(
    theme: theme,
    language: language,
    uiSize: uiSize,
    motion: motion,
    clear: clear,
    scenery: scene ?? AppSettings.randomScenery,
    unlockedScenes: unlocked
        ? [
            for (final s in allScenes)
              if (s.treatUnlocks) s.id,
          ]
        : const [],
    treatUnlocked: unlocked,
  );

  /// The sample entries these parameters stand for: owned mugs with a value,
  /// a duplicate and a note, and a few on the wishlist.
  Map<String, CollectionEntry> entries(Catalog catalog) {
    final added = DateTime(2026, 11, 1);
    final ids = [for (final mug in catalog.mugs) mug.id];
    CollectionEntry ownedEntry(int i) => CollectionEntry(
      mark: Mark.owned,
      added: added,
      everOwned: true,
      value: i.isEven ? 20 + i * 5 : null,
      duplicates: i == 1 ? 2 : 0,
      note: i == 0 ? 'Found at a market, chipped handle.' : null,
    );
    CollectionEntry wishEntry() =>
        CollectionEntry(mark: Mark.wishlist, added: added);
    return switch (owned) {
      PreviewOwned.none => const {},
      PreviewOwned.all => {
        for (var i = 0; i < ids.length; i++) ids[i]: ownedEntry(i),
      },
      PreviewOwned.some => {
        for (var i = 0; i < ids.length; i++)
          if (i < 5) ids[i]: ownedEntry(i) else if (i < 7) ids[i]: wishEntry(),
      },
    };
  }
}

/// How much of the sample catalog the preview owner owns.
enum PreviewOwned { none, some, all }

/// The scene pack in the preview: offered for download, or on the phone.
enum PreviewScenePack { offered, local }
