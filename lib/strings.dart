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

  /// Settings row state.
  static const String sceneryState = 'Changes each time';

  /// Settings row.
  static const String themeTitle = 'Theme';

  /// Settings row state.
  static const String themeState = 'Follows my phone';

  /// Settings row.
  static const String motionTitle = 'Motion';

  /// Settings row state.
  static const String motionState = 'Follows my phone';

  /// Settings row.
  static const String defaultViewTitle = 'Opens with';

  /// Settings row state.
  static const String defaultViewState = 'My shelf';

  /// Settings row.
  static const String sortTitle = 'Sort mugs by';

  /// Settings row state.
  static const String sortState = 'A to Z';

  /// Settings row.
  static const String currencyTitle = 'Currency';

  /// Settings row state.
  static const String currencyState = 'Values shown in EUR';

  /// Settings row.
  static const String languageTitle = 'Language';

  /// Settings row state.
  static const String languageState =
      'English. Norsk, Suomi and Svenska are coming later.';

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
  static const String thanksState = 'Optional tips, nothing is locked';

  /// Settings row and screen title.
  static const String aboutTitle = 'About Mukihylly';

  /// Settings row state.
  static const String aboutState = 'An unofficial fan project';

  /// Scenery screen text until the scene list exists.
  static const String sceneryIntro =
      'Pick the picture at the top of your shelf.';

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

  /// First paragraph of the About screen.
  static const String aboutText1 =
      'Mukihylly is an unofficial fan and passion project. It is not '
      'affiliated with the maker of the mugs or with any rights holder.';

  /// Second paragraph of the About screen.
  static const String aboutText2 =
      'It is non-profit, free, and built with AI coding agents. Your data '
      'stays on your phone.';
}
