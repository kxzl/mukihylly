/// Light or dark look. [system] follows the phone.
enum ThemeSetting { system, light, dark }

/// How much the app moves. [system] follows the phone, [full] ignores a
/// reduced-motion request from the phone, [reduced] always uses the 150 ms fade.
enum MotionSetting { system, full, reduced }

/// How big text, icons and buttons are. [normal] is the large default for
/// older eyes; the other steps multiply it. The phone's own font size still
/// applies on top (see `UiScale`).
enum UiSize {
  normal(1),
  large(1.15),
  extraLarge(1.3);

  const UiSize(this.factor);

  /// What the whole interface is multiplied by.
  final double factor;
}

/// The tab the app opens on.
enum HomeView { shelf, missing }

/// How mug lists are ordered. Year is newest first with undated mugs last, and
/// series puts mugs with no series last (prototype README "Not decided" 2).
/// Owned is the date the user got the mug, longest owned first, unknown last;
/// it only orders the shelf (a mug that is not owned has no such date, so the
/// other lists order those by name).
enum SortOrder { name, year, series, owned }

/// The currency values are shown in. Catalog values are in EUR and converted.
enum DisplayCurrency {
  eur('EUR'),
  nok('NOK'),
  sek('SEK');

  const DisplayCurrency(this.code);

  /// ISO currency code.
  final String code;
}

/// Which scene art the random pick draws from.
enum SceneStyleSet { pencil, ink, both }

/// What the user has chosen in Settings. Immutable. The defaults match the
/// text the Settings screen shows before anything is changed.
class AppSettings {
  const AppSettings({
    this.theme = ThemeSetting.system,
    this.motion = MotionSetting.system,
    this.uiSize = UiSize.normal,
    this.homeView = HomeView.shelf,
    this.sort = SortOrder.name,
    this.currency = DisplayCurrency.eur,
    this.scenery = randomScenery,
    this.sceneStyle = SceneStyleSet.pencil,
    this.language = 'en',
    this.unlockedScenes = const [],
    this.ownedTips = const [],
    this.firstRun,
    this.treatUnlocked = false,
    this.treatMessageShown = false,
    this.reviewAsked = false,
    this.longPressHintViews = 0,
    this.autoAddScans = false,
    this.stampedMilestone = 0,
  });

  /// [scenery] value for "a new scene each time".
  static const String randomScenery = 'random';

  /// Reads settings. Each field that is missing or not a known value gets its
  /// default, so one bad field never costs the others.
  factory AppSettings.fromJson(Object? json) {
    if (json is! Map) return const AppSettings();
    T pick<T extends Enum>(List<T> values, String key, T fallback) =>
        values.asNameMap()[json[key]] ?? fallback;
    final scenery = json['scenery'];
    final language = json['language'];
    final unlocked = json['unlockedScenes'];
    final tips = json['ownedTips'];
    final firstRun = json['firstRun'];
    final hintViews = json['longPressHintViews'];
    final stamped = json['stampedMilestone'];
    return AppSettings(
      theme: pick(ThemeSetting.values, 'theme', ThemeSetting.system),
      motion: pick(MotionSetting.values, 'motion', MotionSetting.system),
      uiSize: pick(UiSize.values, 'uiSize', UiSize.normal),
      homeView: pick(HomeView.values, 'homeView', HomeView.shelf),
      sort: pick(SortOrder.values, 'sort', SortOrder.name),
      currency: DisplayCurrency.values.firstWhere(
        (c) => c.code == json['currency'],
        orElse: () => DisplayCurrency.eur,
      ),
      scenery: scenery is String && scenery.isNotEmpty
          ? scenery
          : randomScenery,
      sceneStyle: pick(
        SceneStyleSet.values,
        'sceneStyle',
        SceneStyleSet.pencil,
      ),
      language: language is String && language.isNotEmpty ? language : 'en',
      unlockedScenes: unlocked is List
          ? [
              for (final id in unlocked)
                if (id is String && id.isNotEmpty) id,
            ]
          : const [],
      ownedTips: tips is List
          ? {
              for (final id in tips)
                if (id is String && id.isNotEmpty) id,
            }.toList()
          : const [],
      firstRun: firstRun is String ? DateTime.tryParse(firstRun) : null,
      treatUnlocked: json['treatUnlocked'] == true,
      treatMessageShown: json['treatMessageShown'] == true,
      reviewAsked: json['reviewAsked'] == true,
      longPressHintViews: hintViews is int && hintViews > 0 ? hintViews : 0,
      autoAddScans: json['autoAddScans'] == true,
      stampedMilestone: stamped is int && stamped > 0 ? stamped : 0,
    );
  }

  final ThemeSetting theme;
  final MotionSetting motion;

  /// "Text and button size": how big the whole interface is.
  final UiSize uiSize;

  /// "Opens with": the shelf or Not yet owned.
  final HomeView homeView;
  final SortOrder sort;
  final DisplayCurrency currency;

  /// A scene id from the scene list, or [randomScenery].
  final String scenery;
  final SceneStyleSet sceneStyle;

  /// A language code. Only `en` is built so far.
  // TODO(design): the Language row is English only until more languages exist.
  final String language;

  /// Ids of the scenes a tip has unlocked.
  final List<String> unlockedScenes;

  /// Ids of the tip products the store has confirmed (`tip_small` and so on).
  /// Each one is a credit for one scene; [unlockedScenes] says which scenes
  /// have been picked. Only the Thanks screen reads this.
  final List<String> ownedTips;

  /// The day of the first run, set once. The treat counts its days from here.
  final DateTime? firstRun;

  /// True once the everyone's-treat scene has unlocked (14 days or 10 owned
  /// mugs). Stays true.
  final bool treatUnlocked;

  /// True once the message about the new scene has been shown.
  final bool treatMessageShown;

  /// True once the store's rating prompt has been requested. It is asked for
  /// once per install.
  final bool reviewAsked;

  /// How many times a mug list has shown the "press and hold" hint. The hint
  /// stops after a few times (`LongPressHint.maxViews`).
  final int longPressHintViews;

  /// True when the quick scan adds a mug the matcher is sure of without
  /// asking "is this the right mug?". Off by default.
  final bool autoAddScans;

  /// The highest owned-count milestone (25, 50, ...) that got its stamp on the
  /// "Owned" slip, 0 for none. A milestone is stamped once, so marking and
  /// un-marking the same mug never stamps again.
  final int stampedMilestone;

  AppSettings copyWith({
    ThemeSetting? theme,
    MotionSetting? motion,
    UiSize? uiSize,
    HomeView? homeView,
    SortOrder? sort,
    DisplayCurrency? currency,
    String? scenery,
    SceneStyleSet? sceneStyle,
    String? language,
    List<String>? unlockedScenes,
    List<String>? ownedTips,
    DateTime? firstRun,
    bool? treatUnlocked,
    bool? treatMessageShown,
    bool? reviewAsked,
    int? longPressHintViews,
    bool? autoAddScans,
    int? stampedMilestone,
  }) => AppSettings(
    theme: theme ?? this.theme,
    motion: motion ?? this.motion,
    uiSize: uiSize ?? this.uiSize,
    homeView: homeView ?? this.homeView,
    sort: sort ?? this.sort,
    currency: currency ?? this.currency,
    scenery: scenery ?? this.scenery,
    sceneStyle: sceneStyle ?? this.sceneStyle,
    language: language ?? this.language,
    unlockedScenes: unlockedScenes ?? this.unlockedScenes,
    ownedTips: ownedTips ?? this.ownedTips,
    firstRun: firstRun ?? this.firstRun,
    treatUnlocked: treatUnlocked ?? this.treatUnlocked,
    treatMessageShown: treatMessageShown ?? this.treatMessageShown,
    reviewAsked: reviewAsked ?? this.reviewAsked,
    longPressHintViews: longPressHintViews ?? this.longPressHintViews,
    autoAddScans: autoAddScans ?? this.autoAddScans,
    stampedMilestone: stampedMilestone ?? this.stampedMilestone,
  );

  Map<String, dynamic> toJson() => {
    'theme': theme.name,
    'motion': motion.name,
    'uiSize': uiSize.name,
    'homeView': homeView.name,
    'sort': sort.name,
    'currency': currency.code,
    'scenery': scenery,
    'sceneStyle': sceneStyle.name,
    'language': language,
    'unlockedScenes': unlockedScenes,
    'ownedTips': ownedTips,
    'firstRun': firstRun == null ? null : _day(firstRun!),
    'treatUnlocked': treatUnlocked,
    'treatMessageShown': treatMessageShown,
    'reviewAsked': reviewAsked,
    'longPressHintViews': longPressHintViews,
    'autoAddScans': autoAddScans,
    'stampedMilestone': stampedMilestone,
  };

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.theme == theme &&
      other.motion == motion &&
      other.uiSize == uiSize &&
      other.homeView == homeView &&
      other.sort == sort &&
      other.currency == currency &&
      other.scenery == scenery &&
      other.sceneStyle == sceneStyle &&
      other.language == language &&
      _sameIds(other.unlockedScenes, unlockedScenes) &&
      _sameIds(other.ownedTips, ownedTips) &&
      other.firstRun == firstRun &&
      other.treatUnlocked == treatUnlocked &&
      other.treatMessageShown == treatMessageShown &&
      other.reviewAsked == reviewAsked &&
      other.longPressHintViews == longPressHintViews &&
      other.autoAddScans == autoAddScans &&
      other.stampedMilestone == stampedMilestone;

  @override
  int get hashCode => Object.hash(
    theme,
    motion,
    uiSize,
    homeView,
    sort,
    currency,
    scenery,
    sceneStyle,
    language,
    Object.hashAll(unlockedScenes),
    Object.hashAll(ownedTips),
    firstRun,
    treatUnlocked,
    treatMessageShown,
    reviewAsked,
    longPressHintViews,
    autoAddScans,
    stampedMilestone,
  );
}

bool _sameIds(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A day as `2026-12-08`.
String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
