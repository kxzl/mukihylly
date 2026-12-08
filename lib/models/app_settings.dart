/// Light or dark look. [system] follows the phone.
enum ThemeSetting { system, light, dark }

/// How much the app moves. [system] follows the phone, [full] ignores a
/// reduced-motion request from the phone, [reduced] always uses the 150 ms fade.
enum MotionSetting { system, full, reduced }

/// The tab the app opens on.
enum HomeView { shelf, missing }

/// How mug lists are ordered. Year is newest first with undated mugs last, and
/// series puts mugs with no series last (prototype README "Not decided" 2).
enum SortOrder { name, year, series }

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
    this.homeView = HomeView.shelf,
    this.sort = SortOrder.name,
    this.currency = DisplayCurrency.eur,
    this.scenery = randomScenery,
    this.sceneStyle = SceneStyleSet.pencil,
    this.language = 'en',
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
    return AppSettings(
      theme: pick(ThemeSetting.values, 'theme', ThemeSetting.system),
      motion: pick(MotionSetting.values, 'motion', MotionSetting.system),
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
    );
  }

  final ThemeSetting theme;
  final MotionSetting motion;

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

  AppSettings copyWith({
    ThemeSetting? theme,
    MotionSetting? motion,
    HomeView? homeView,
    SortOrder? sort,
    DisplayCurrency? currency,
    String? scenery,
    SceneStyleSet? sceneStyle,
    String? language,
  }) => AppSettings(
    theme: theme ?? this.theme,
    motion: motion ?? this.motion,
    homeView: homeView ?? this.homeView,
    sort: sort ?? this.sort,
    currency: currency ?? this.currency,
    scenery: scenery ?? this.scenery,
    sceneStyle: sceneStyle ?? this.sceneStyle,
    language: language ?? this.language,
  );

  Map<String, dynamic> toJson() => {
    'theme': theme.name,
    'motion': motion.name,
    'homeView': homeView.name,
    'sort': sort.name,
    'currency': currency.code,
    'scenery': scenery,
    'sceneStyle': sceneStyle.name,
    'language': language,
  };

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.theme == theme &&
      other.motion == motion &&
      other.homeView == homeView &&
      other.sort == sort &&
      other.currency == currency &&
      other.scenery == scenery &&
      other.sceneStyle == sceneStyle &&
      other.language == language;

  @override
  int get hashCode => Object.hash(
    theme,
    motion,
    homeView,
    sort,
    currency,
    scenery,
    sceneStyle,
    language,
  );
}
