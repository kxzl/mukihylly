import 'models/app_settings.dart';
import 'models/mug.dart';

/// Every text the user can see. English only. Widgets read their text here.
///
/// Add each text as a `static const`. A text with a number gets one function
/// that returns the whole sentence: never build a sentence from pieces.
abstract final class Strings {
  /// The app name. The Android launcher label is set separately, in
  /// AndroidManifest.xml.
  static const String appName = 'Mukihylly';

  /// The catalog could not be fetched or read.
  static const String catalogLoadFailed = 'Could not load the latest catalog.';

  /// The catalog has a newer format than this app reads.
  static const String catalogNeedsNewApp =
      'Update the app to get the latest catalog.';

  // Navigation and shared.

  /// Label of every back button.
  static const String back = 'Back';

  /// A feature that is not built yet.
  static const String comingLater = 'Coming later';

  /// Shown while the catalog is read for the first time.
  static const String loading = 'Loading the catalog.';

  /// A mug id that is not in the catalog.
  static const String mugNotFound = 'That mug is not in the catalog.';

  // Home: Shelf and Not yet owned.

  /// Label of the app bar button that opens the Overview.
  static const String navOverview = 'Overview';

  /// Label of the app bar button that opens Settings.
  static const String navSettings = 'Settings';

  /// Home tab for the mugs the user owns.
  static const String tabShelf = 'Shelf';

  /// Home tab for the mugs the user does not own yet.
  static const String tabMissing = 'Not yet owned';

  /// The shelf has no mug on it.
  static const String emptyShelfTitle =
      'Your shelf is waiting for its first mug.';

  /// Button under the empty shelf text.
  static const String emptyShelfButton = 'Browse mugs';

  /// The whole catalog is owned.
  static const String allOwned = 'You own every mug in the catalog.';

  /// Heading of the easter egg shown when the whole catalog is owned.
  static const String allOwnedTitle = 'Collection complete!';

  /// The easter egg shows one of these, picked at random.
  static const List<String> allOwnedQuotes = [
    'Every mug found and home. Your shelf is now a museum, and you are the '
        'proud curator.',
    'Full set! The kettle has been told, and it is already bracing for a lot of '
        'overtime.',
    'Complete! The hard part now is choosing which mug gets the first '
        'coffee tomorrow.',
    'You have them all. Somewhere, a cupboard door is quietly begging for '
        'mercy.',
    'Not a single mug left to hunt. Invite friends over and pretend you are '
        'not watching how they hold the good ones.',
  ];

  /// A number on screen. Locale formats come later.
  static String number(int n) => '$n';

  /// How many mugs a list shows.
  static String mugCount(int n) => n == 1 ? '1 mug' : '$n mugs';

  /// The year and series of a mug in a list, or null if it has neither.
  static String? mugMeta(int? year, String? series) => switch ((year, series)) {
    (null, null) => null,
    (final int y, null) => '$y',
    (null, final String s) => s,
    (final int y, final String s) => '$y, $s',
  };

  /// A mug that is still sold.
  static const String inShops = 'In shops now';

  /// A mug that is no longer sold, with the year it was last sold.
  static String retiredIn(int year) => 'Retired $year';

  // Shelf

  /// Sticker on a shelf mug that has extra copies: "x2" for two in all.
  static String copiesBadge(int copies) => 'x$copies';

  /// The shelf is filtered to one series: the chip text.
  static String shelfSeriesFilter(String series) => 'Series: $series';

  /// Tooltip of the cross on the series chip.
  static const String shelfSeriesClear = 'Show every series';

  /// The shelf is filtered to a series the user owns no mug of.
  static const String shelfSeriesEmpty =
      'You do not own a mug from this series yet.';

  // Mug detail.

  /// Title of the mug detail screen.
  static const String detailTitle = 'Mug';

  /// Fact label.
  static const String detailYear = 'Year';

  /// Fact label.
  static const String detailSeries = 'Series';

  /// Fact label.
  static const String detailEdition = 'Edition';

  /// Fact label.
  static const String detailStatus = 'Status';

  /// Mark button.
  static const String markOwned = 'Owned';

  /// Mark button.
  static const String markWishlist = 'Wishlist';

  /// The name of an edition.
  static String edition(MugEdition edition) => switch (edition) {
    MugEdition.regular => 'Regular',
    MugEdition.seasonal => 'Seasonal',
    MugEdition.limited => 'Limited',
  };

  // Overview.

  /// Title of the Overview screen.
  static const String overviewTitle = 'Overview';

  /// Overview tile.
  static const String overviewOwned = 'Mugs I own';

  /// Overview tile.
  static const String overviewCopies = 'Copies in total';

  /// Overview tile.
  static const String overviewWishlist = 'On my wishlist';

  /// Overview tile.
  static const String overviewNotOwned = 'Not yet owned';

  /// Overview tile.
  static const String overviewCatalog = 'Mugs in the catalog';

  /// Overview tile for the total value.
  static const String overviewWorth = 'Roughly worth';

  /// The total value on the worth tile, with [amount] from [money].
  static String overviewAbout(String amount) => 'about $amount';

  /// The worth tile when no owned mug has a value.
  static const String overviewNoWorth = 'No values yet';

  /// Under the tiles: how many of the [owned] mugs use the catalog range.
  static String overviewFromGuide(int fromGuide, int owned) =>
      '$fromGuide of $owned from the rough guide';

  /// Under the tiles: owned mugs that add nothing to the total.
  static String overviewNoValue(int count) => '$count with no value';

  /// Under the tiles.
  static const String overviewNote = 'Values are rough guides, not valuations.';

  /// Heading of the list of series.
  static const String overviewSeries = 'By series';

  /// One series row: how many of its mugs the user owns.
  static String overviewSeriesCount(int owned, int total) => '$owned of $total';

  /// An amount of money, rounded to whole units, with thousands separated by
  /// a comma. EUR gets its sign in front, the others their code.
  static String money(num amount, DisplayCurrency currency) {
    final digits = amount.round().abs().toString();
    final grouped = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) grouped.write(',');
      grouped.write(digits[i]);
    }
    final sign = amount.round() < 0 ? '-' : '';
    return switch (currency) {
      DisplayCurrency.eur => '$sign€$grouped',
      _ => '$sign${currency.code} $grouped',
    };
  }

  // Settings.

  /// Title of the Settings screen.
  static const String settingsTitle = 'Settings';

  /// Settings note title.
  static const String groupLook = 'Look';

  /// Settings note title.
  static const String groupCollection = 'Collection';

  /// Settings note title.
  static const String groupLanguage = 'Language';

  /// Settings note title.
  static const String groupCatalog = 'Catalog';

  /// Settings note title.
  static const String groupBackup = 'Backup';

  /// Settings note title.
  static const String groupPictures = 'Pictures';

  /// Settings note title.
  static const String groupThanks = 'Thanks';

  /// Settings note title.
  static const String groupAbout = 'About';

  /// Settings row and screen title.
  static const String sceneryTitle = 'Scenery';

  /// Settings row state: the scene changes at each start.
  static const String sceneryRandomState = 'Changes each time';

  /// Settings row state: one scene is chosen. [name] is the scene title.
  static String sceneryFixedState(String name) => 'Always $name';

  /// Settings row.
  static const String themeTitle = 'Theme';

  /// Theme pill and state: follow the phone.
  static const String themeSystem = 'System';
  static const String themeSystemState = 'Follows my phone';

  /// Theme pill and state: always light.
  static const String themeLight = 'Light';
  static const String themeLightState = 'Light paper';

  /// Theme pill and state: always dark.
  static const String themeDark = 'Dark';
  static const String themeDarkState = 'Night paper';

  /// Settings row.
  static const String motionTitle = 'Motion';

  /// Motion pill and state: follow the phone.
  static const String motionSystem = 'System';
  static const String motionSystemState = 'Follows my phone';

  /// Motion pill and state: full movement even if the phone asks for less.
  static const String motionFull = 'Full';
  static const String motionFullState = 'Always full movement';

  /// Motion pill and state: no movement, only fades.
  static const String motionReduced = 'Reduced';
  static const String motionReducedState = 'Calm, no movement';

  /// Settings row.
  static const String defaultViewTitle = 'Opens with';

  /// Opens-with pill and state: the shelf.
  static const String defaultViewShelf = 'Shelf';
  static const String defaultViewShelfState = 'My shelf';

  /// Opens-with pill and state: Not yet owned.
  static const String defaultViewMissing = 'Not yet owned';
  static const String defaultViewMissingState = 'Mugs I do not have yet';

  /// Settings row.
  static const String sortTitle = 'Sort mugs by';

  /// Sort pill and state: by name.
  static const String sortName = 'Name';
  static const String sortNameState = 'A to Z';

  /// Sort pill and state: by year.
  static const String sortYear = 'Year';
  static const String sortYearState = 'Newest first';

  /// Sort pill and state: by series.
  static const String sortSeries = 'Series';
  static const String sortSeriesState = 'Grouped by series';

  /// Settings row.
  static const String currencyTitle = 'Currency';

  /// Settings row state. [code] is the currency code, like EUR.
  static String currencyState(String code) => 'Values shown in $code';

  /// Small note under the Currency pills.
  static const String currencyNote =
      'Catalog values are in EUR and converted roughly.';

  /// Settings row state.
  static const String languageState =
      'English. Norsk, Suomi and Svenska are coming later.';

  /// Language pill. Only English can be picked so far.
  static const String languageEnglish = 'English';

  /// Language pill, not available yet.
  static const String languageNorwegian = 'Norsk';

  /// Language pill, not available yet.
  static const String languageFinnish = 'Suomi';

  /// Language pill, not available yet.
  static const String languageSwedish = 'Svenska';

  /// Settings row.
  static const String catalogTitle = 'Mug catalog';

  /// Settings row state.
  static const String catalogCheck = 'Check for new mugs';

  /// Settings row.
  static const String exportTitle = 'Export my collection';

  /// Settings row state.
  static const String exportState = 'Save a backup file';

  /// Settings row.
  static const String importTitle = 'Import a backup';

  /// Settings row state.
  static const String importState = 'Bring a collection back';

  /// Settings row.
  static const String picturesTitle = 'Mug pictures';

  /// Settings row state.
  static const String picturesState = 'Not downloaded';

  /// Settings row and screen title.
  static const String thanksTitle = 'Say thanks';

  /// Settings row state.
  static const String thanksState = 'Optional tips, every feature is free';

  /// Settings row and screen title.
  static const String aboutTitle = 'About Mukihylly';

  /// Settings row state.
  static const String aboutState = 'An unofficial fan project';

  /// Scenery screen: heading of the style pills.
  static const String sceneryStyleHeading = 'Style for changing scenes';

  /// Scenery screen: line under the style pills.
  static const String sceneryStyleNote =
      'Used when the scene changes each time.';

  /// Scenery screen: style pill.
  static const String sceneStylePencil = 'Pencil';

  /// Scenery screen: style pill.
  static const String sceneStyleInk = 'Ink';

  /// Scenery screen: style pill.
  static const String sceneStyleBoth = 'Both';

  /// Scenery screen: line under the style choice while one scene is fixed.
  static const String sceneryStyleFixedNote =
      'Not used while one scene is picked.';

  /// Scenery screen: heading of the scene list.
  static const String sceneryScenesHeading = 'Scene';

  /// Scenery screen: the choice that picks a scene at each start.
  static const String sceneryRandomTitle = 'Change each time I open the app';

  /// Scenery screen: line under the random choice.
  static const String sceneryRandomNote = 'A new picture every start';

  /// Scenery screen: line under a pencil scene.
  static const String sceneryPencilNote = 'Coloured pencil';

  /// Scenery screen: line under an ink scene.
  static const String sceneryInkNote = 'Ink print';

  /// Scenery screen: hint on a scene that a tip unlocks.
  static const String sceneryLockedHint =
      'A tip on the Thanks screen unlocks this scene.';

  // Thanks.

  /// First paragraph of the Thanks screen.
  static const String thanksText1 =
      'Mukihylly is free. It has no limit on mugs and no account.';

  /// Second paragraph of the Thanks screen.
  static const String thanksText2 =
      'If you like it, you can leave a small tip. A tip unlocks one extra '
      'scene. No feature is ever locked, with or without a tip.';

  /// Tip button.
  static const String tipSmall = 'Small tip';

  /// Tip button.
  static const String tipMedium = 'Medium tip';

  /// Tip button.
  static const String tipBig = 'Big tip';

  // About.

  /// About: what the app is.
  static const String aboutWhat =
      'Mukihylly is a free, unofficial fan project for people who collect '
      'Arabia character mugs. It is made with love, not for profit.';

  /// About: not affiliated, and who owns the names and characters. The only
  /// UI text allowed to name the character rights holder (AGENTS.md).
  static const String aboutRights =
      'Mukihylly is not affiliated with, endorsed by or sponsored by Arabia, '
      'Fiskars, Moomin Characters or any other rights holder. All product '
      'names, characters and trademarks belong to their owners. They appear '
      'here only to describe the mugs that collectors own.';

  /// About: the AI note.
  static const String aboutAi =
      'The app is built and maintained with the help of AI coding tools. A '
      'human owner reviews the work and decides.';

  /// About: privacy.
  static const String aboutPrivacy =
      'Your collection stays on your phone. There is no account and no '
      'tracking.';

  /// About: tips.
  static const String aboutTips =
      'Tips are optional. Every feature is free; a tip only adds a small '
      'extra scene as a thank-you.';

  /// The About paragraphs, in reading order.
  static const List<String> aboutParagraphs = [
    aboutWhat,
    aboutRights,
    aboutAi,
    aboutPrivacy,
    aboutTips,
  ];

  // Not yet owned.

  /// Hint inside the search field of Not yet owned.
  static const String searchHint = 'Search by name';

  /// Nothing in the list matches the search or the filters.
  static const String noMatch = 'No mugs match your search.';

  /// Nothing in the list matches the filters, and the search is empty.
  static const String noMatchFilters = 'No mugs match these filters.';

  /// Filter chip: no availability filter.
  static const String filterAll = 'All';

  /// Filter chip: mugs that are still sold.
  static const String filterShops = 'In shops now';

  /// Filter chip: mugs that are no longer sold.
  static const String filterRetired = 'Retired';

  /// Filter chip: seasonal editions.
  static const String filterSeasonal = 'Seasonal';

  /// Filter chip: limited editions.
  static const String filterLimited = 'Limited';

  /// Filter chip: only the mugs on the wishlist.
  static const String filterWishlist = 'Wishlist';

  /// A quiet hint above a mug list, shown the first few times.
  static const String longPressHint =
      'Tip: press and hold a mug for quick actions.';

  /// Screen reader action on a mug that opens the quick actions menu.
  static const String menuAction = 'Quick actions';

  /// Quick actions menu: own the mug.
  static const String menuMarkOwned = 'Mark as owned';

  /// Quick actions menu: an owned mug goes to the wishlist instead.
  static const String menuMoveToWishlist = 'Move to wishlist';

  /// Quick actions menu: take an owned mug off the shelf.
  static const String menuRemoveOwned = 'Remove from my shelf';

  /// Tooltip of the heart on a mug that is not on the wishlist.
  static const String wishAdd = 'Add to wishlist';

  /// Tooltip of the heart on a mug that is on the wishlist.
  static const String wishRemove = 'Remove from wishlist';

  // Mug detail: marks, value and copies.

  /// Fact label of the rough value from the catalog.
  static const String detailGuide = 'Rough value';

  /// A rough value range, both ends already formatted as money.
  static String guideRange(String low, String high) => '$low to $high';

  /// Under the facts when the rough value is shown.
  static const String guideNote = 'A rough guide, not a valuation.';

  /// Accessibility label of the two mark buttons.
  static const String detailMark = 'My mark';

  /// Label of the value the user types.
  static const String detailValue = 'My value per copy';

  /// Under the value label: the currency, and what an empty field means.
  static String valueHint(String currencyCode) =>
      'In $currencyCode. Empty uses the rough guide.';

  /// Label of the note field on the mug detail screen.
  static const String detailNote = 'My note';

  /// Hint inside the empty note field.
  static const String noteHint = 'Where you found it, who gave it to you';

  /// Label of the copies stepper.
  static const String detailCopies = 'Extra copies';

  /// Under the copies label.
  static const String copiesHint = 'Besides the first one';

  /// Fact label of the day a mug was marked.
  static const String detailAdded = 'Date added';

  /// Tooltip of the plus button of the copies stepper.
  static const String moreCopies = 'More copies';

  /// Tooltip of the minus button of the copies stepper.
  static const String fewerCopies = 'Fewer copies';

  /// Sticky note when a mug is marked owned.
  static const String toastOwned = 'On the shelf!';

  /// Sticky note when a mug is put on the wishlist.
  static const String toastWishlist = 'Added to your wishlist.';

  /// Sticky note when an owned mug was taken off the shelf.
  static const String toastRemovedOwned = 'Taken off your shelf.';

  /// Sticky note when a mug was taken off the wishlist.
  static const String toastRemovedWishlist = 'Taken off your wishlist.';

  /// The button on a sticky note that puts a removed mug back.
  static const String undo = 'Undo';

  /// A day, as in "8 Dec 2026".
  static String date(DateTime day) =>
      '${day.day} ${_months[day.month - 1]} ${day.year}';

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
}
