import 'day.dart';

/// Light or dark look. [system] follows the phone.
enum ThemeSetting { system, light, dark }

/// How much the app moves. [system] follows the phone, [full] ignores a
/// reduced-motion request from the phone, [reduced] always uses the 150 ms fade.
enum MotionSetting { system, full, reduced }

/// "Lines and letters". [clear] is high contrast and plain letters, [normal]
/// the pencil look. [system] is clear when the phone asks for high contrast.
enum ClearSetting { system, normal, clear }

/// How big text, icons and buttons are. [normal] is the large default for
/// older eyes; the other steps multiply it ([compact] makes it smaller, so
/// more fits on a page). The phone's own font size still applies on top (see
/// `UiScale`). Saved by name, so the order is only the order of the choices.
enum UiSize {
  compact(0.87),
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

/// The currency values are shown in. Values in another currency are converted.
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
    this.clear = ClearSetting.system,
    this.uiSize = UiSize.normal,
    this.homeView = HomeView.shelf,
    this.sort = SortOrder.name,
    this.currency = DisplayCurrency.eur,
    this.scenery = randomScenery,
    this.sceneStyle = SceneStyleSet.pencil,
    this.language = phoneLanguage,
    this.unlockedScenes = const [],
    this.firstRun,
    this.treatUnlocked = false,
    this.treatMessageShown = false,
    this.reviewAsked = false,
    this.stampedMilestone = 0,
    this.picturesOfferDismissed = false,
    this.picturesAsked = false,
  });

  /// [scenery] value for "a new scene each time".
  static const String randomScenery = 'random';

  /// [language] while the user has not chosen one: the phone's. Settings saved
  /// by earlier versions always name a language (`en` by default), and keep it.
  static const String phoneLanguage = 'system';

  /// Reads settings. Each field that is missing or not a known value gets its
  /// default, so one bad field never costs the others.
  factory AppSettings.fromJson(Object? json) {
    if (json is! Map) return const AppSettings();
    T pick<T extends Enum>(List<T> values, String key, T fallback) =>
        values.asNameMap()[json[key]] ?? fallback;
    final scenery = json['scenery'];
    final language = json['language'];
    final unlocked = json['unlockedScenes'];
    final firstRun = json['firstRun'];
    final stamped = json['stampedMilestone'];
    return AppSettings(
      theme: pick(ThemeSetting.values, 'theme', ThemeSetting.system),
      motion: pick(MotionSetting.values, 'motion', MotionSetting.system),
      clear: pick(ClearSetting.values, 'clear', ClearSetting.system),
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
      language: language is String && language.isNotEmpty
          ? language
          : phoneLanguage,
      unlockedScenes: unlocked is List
          ? [
              for (final id in unlocked)
                if (id is String && id.isNotEmpty) id,
            ]
          : const [],
      firstRun: firstRun is String ? DateTime.tryParse(firstRun) : null,
      treatUnlocked: json['treatUnlocked'] == true,
      treatMessageShown: json['treatMessageShown'] == true,
      reviewAsked: json['reviewAsked'] == true,
      stampedMilestone: stamped is int && stamped > 0 ? stamped : 0,
      picturesOfferDismissed: json['picturesOfferDismissed'] == true,
      picturesAsked: json['picturesAsked'] == true,
    );
  }

  final ThemeSetting theme;
  final MotionSetting motion;

  /// "Lines and letters": the pencil look or the Clear one.
  final ClearSetting clear;

  /// "Text and button size": how big the whole interface is.
  final UiSize uiSize;

  /// "Opens with": the shelf or Not yet owned.
  final HomeView homeView;
  final SortOrder sort;
  final DisplayCurrency currency;

  /// A scene id from the scene list, or [randomScenery].
  final String scenery;
  final SceneStyleSet sceneStyle;

  /// A language code the user chose, or [phoneLanguage].
  final String language;

  /// Ids of the scenes that use has unlocked (the treat).
  final List<String> unlockedScenes;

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

  /// The highest owned-count milestone (25, 50, ...) that got its stamp on the
  /// "Owned" slip, 0 for none. A milestone is stamped once, so marking and
  /// un-marking the same mug never stamps again.
  final int stampedMilestone;

  /// True once "No thanks" was said to the pictures offer, or the pictures
  /// were removed.
  final bool picturesOfferDismissed;

  /// True once the question about the mug pictures was asked. It is asked
  /// once; "Not now" leaves the offers on the pages.
  final bool picturesAsked;

  /// These settings, from a copy or from kept mugs that may be older, with
  /// what [phone] has earned and been asked kept: an unlocked scene stays
  /// unlocked, and the rating and the mug pictures are asked about once per
  /// install. "No thanks" to the pictures is not here: Undo gives that back as
  /// it was, for it may have come from the copy.
  AppSettings keepingEarned(AppSettings phone) => copyWith(
    unlockedScenes: {...unlockedScenes, ...phone.unlockedScenes}.toList(),
    treatUnlocked: treatUnlocked || phone.treatUnlocked,
    treatMessageShown: treatMessageShown || phone.treatMessageShown,
    reviewAsked: reviewAsked || phone.reviewAsked,
    picturesAsked: picturesAsked || phone.picturesAsked,
  );

  AppSettings copyWith({
    ThemeSetting? theme,
    MotionSetting? motion,
    ClearSetting? clear,
    UiSize? uiSize,
    HomeView? homeView,
    SortOrder? sort,
    DisplayCurrency? currency,
    String? scenery,
    SceneStyleSet? sceneStyle,
    String? language,
    List<String>? unlockedScenes,
    DateTime? firstRun,
    bool? treatUnlocked,
    bool? treatMessageShown,
    bool? reviewAsked,
    int? stampedMilestone,
    bool? picturesOfferDismissed,
    bool? picturesAsked,
  }) => AppSettings(
    theme: theme ?? this.theme,
    motion: motion ?? this.motion,
    clear: clear ?? this.clear,
    uiSize: uiSize ?? this.uiSize,
    homeView: homeView ?? this.homeView,
    sort: sort ?? this.sort,
    currency: currency ?? this.currency,
    scenery: scenery ?? this.scenery,
    sceneStyle: sceneStyle ?? this.sceneStyle,
    language: language ?? this.language,
    unlockedScenes: unlockedScenes ?? this.unlockedScenes,
    firstRun: firstRun ?? this.firstRun,
    treatUnlocked: treatUnlocked ?? this.treatUnlocked,
    treatMessageShown: treatMessageShown ?? this.treatMessageShown,
    reviewAsked: reviewAsked ?? this.reviewAsked,
    stampedMilestone: stampedMilestone ?? this.stampedMilestone,
    picturesOfferDismissed:
        picturesOfferDismissed ?? this.picturesOfferDismissed,
    picturesAsked: picturesAsked ?? this.picturesAsked,
  );

  Map<String, dynamic> toJson() => {
    'theme': theme.name,
    'motion': motion.name,
    'clear': clear.name,
    'uiSize': uiSize.name,
    'homeView': homeView.name,
    'sort': sort.name,
    'currency': currency.code,
    'scenery': scenery,
    'sceneStyle': sceneStyle.name,
    'language': language,
    'unlockedScenes': unlockedScenes,
    'firstRun': firstRun == null ? null : formatDay(firstRun!),
    'treatUnlocked': treatUnlocked,
    'treatMessageShown': treatMessageShown,
    'reviewAsked': reviewAsked,
    'stampedMilestone': stampedMilestone,
    if (picturesOfferDismissed) 'picturesOfferDismissed': true,
    if (picturesAsked) 'picturesAsked': true,
  };

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.theme == theme &&
      other.motion == motion &&
      other.clear == clear &&
      other.uiSize == uiSize &&
      other.homeView == homeView &&
      other.sort == sort &&
      other.currency == currency &&
      other.scenery == scenery &&
      other.sceneStyle == sceneStyle &&
      other.language == language &&
      _sameIds(other.unlockedScenes, unlockedScenes) &&
      other.firstRun == firstRun &&
      other.treatUnlocked == treatUnlocked &&
      other.treatMessageShown == treatMessageShown &&
      other.reviewAsked == reviewAsked &&
      other.stampedMilestone == stampedMilestone &&
      other.picturesOfferDismissed == picturesOfferDismissed &&
      other.picturesAsked == picturesAsked;

  @override
  int get hashCode => Object.hash(
    theme,
    motion,
    clear,
    uiSize,
    homeView,
    sort,
    currency,
    scenery,
    sceneStyle,
    language,
    Object.hashAll(unlockedScenes),
    firstRun,
    treatUnlocked,
    treatMessageShown,
    reviewAsked,
    stampedMilestone,
    picturesOfferDismissed,
    picturesAsked,
  );
}

bool _sameIds(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
