import 'config.dart';
import 'l10n/l10n.dart';
import 'models/app_settings.dart';
import 'models/mug.dart';

/// Every text the user can see. Widgets read their text here.
///
/// Add each text as a getter that holds the English text and a key equal to
/// the getter name: `static String get back => _t('back', 'Back');`. The
/// English text is the fallback for a language with no translation of the key
/// (`lib/l10n/`). A text with a number gets one function that returns the whole
/// sentence: never build a sentence from pieces. A getter is not `const`, so a
/// widget that reads one cannot be `const` either.
abstract final class Strings {
  static String _t(String key, String english) => L10n.text(key, english);

  /// A translatable text with values: the translation of [key] (or [english])
  /// with each `{name}` replaced by its value. A translator moves the
  /// placeholders to fit the language.
  static String _f(String key, String english, Map<String, Object> values) {
    var text = L10n.text(key, english);
    values.forEach(
      (name, value) => text = text.replaceAll('{$name}', '$value'),
    );
    return text;
  }

  /// The app name. The Android launcher label is set separately, in
  /// AndroidManifest.xml.
  static String get appName => _t('appName', 'Mukihylly');

  /// The catalog could not be fetched or read.
  static String get catalogLoadFailed =>
      _t('catalogLoadFailed', 'Could not load the latest catalog.');

  /// The catalog has a newer format than this app reads.
  static String get catalogNeedsNewApp =>
      _t('catalogNeedsNewApp', 'Update the app to get the latest catalog.');

  /// The camera page, when its files need a newer app.
  static String get scanNeedsNewApp =>
      _t('scanNeedsNewApp', 'Update the app to use the camera.');

  // Navigation and shared.

  /// Label of every back button.
  static String get back => _t('back', 'Back');

  /// A feature that is not built yet.

  /// Shown while the catalog is read for the first time.
  static String get loading => _t('loading', 'Loading the catalog.');

  /// The phone has no list of mugs yet: the first one comes from the internet.
  static String get firstListNeedsInternet => _t(
    'firstListNeedsInternet',
    'The list of mugs needs internet the first time.',
  );

  /// Shown while that first list is being fetched.
  static String get firstListGetting =>
      _t('firstListGetting', 'Getting the list of mugs.');

  /// Under it, when something is marked already (a copy was brought back).
  static String get firstListMarksKept =>
      _t('firstListMarksKept', 'What you have marked is saved on this phone.');

  /// A mug id that is not in the catalog.
  static String get mugNotFound =>
      _t('mugNotFound', 'That mug is not in the catalog.');

  // Home: My mugs and Missing.

  /// Label of the app bar button that opens the Overview.
  static String get navOverview => _t('navOverview', 'Overview');

  /// Label of the app bar button that opens Settings.
  static String get navSettings => _t('navSettings', 'Settings');

  /// Home tab for the mugs the user owns.
  static String get tabShelf => _t('tabShelf', 'My mugs');

  /// Home tab for the mugs the user does not own yet.
  static String get tabMissing => _t('tabMissing', 'Missing');

  /// Screen reader label of the cat that lies on a step (a tap wakes it).
  static String get petCatLabel =>
      _t('petCatLabel', 'Cat. Double tap to wake it.');

  /// Screen reader label of the bird on a step (a tap makes it hop).
  static String get petBirdLabel =>
      _t('petBirdLabel', 'Bird. Double tap to say hello.');

  /// Screen reader label of the dog (a tap makes it wag or twitch).
  static String get petDogLabel =>
      _t('petDogLabel', 'Dog. Double tap to say hello.');

  /// The whole catalog is owned.
  static String get allOwned =>
      _t('allOwned', 'You own every mug in the catalog.');

  /// Heading of the easter egg shown when the whole catalog is owned.
  static String get allOwnedTitle =>
      _t('allOwnedTitle', 'Collection complete!');

  /// The easter egg shows one of these, picked at random.
  static List<String> get allOwnedQuotes => [
    _t(
      'allOwnedQuote1',
      'Every mug found and home. Your shelf is now a museum, and you are the '
          'proud curator.',
    ),
    _t(
      'allOwnedQuote2',
      'Full set! The kettle has been told, and it is already bracing for a lot '
          'of overtime.',
    ),
    _t(
      'allOwnedQuote3',
      'Complete! The hard part now is choosing which mug gets the first coffee '
          'tomorrow.',
    ),
    _t(
      'allOwnedQuote4',
      'You have them all. Somewhere, a cupboard door is quietly begging for '
          'mercy.',
    ),
    _t(
      'allOwnedQuote5',
      'Not a single mug left to hunt. Invite friends over and pretend you are '
          'not watching how they hold the good ones.',
    ),
  ];

  /// A number on screen. Locale formats come later.
  static String number(int n) => '$n';

  /// How many mugs a list shows.
  static String mugCount(int n) => n == 1
      ? _t('mugCountOne', '1 mug')
      : _f('mugCountMany', '{n} mugs', {'n': n});

  /// The mugs of a kept or current collection: the owned ones, and the
  /// wishlist named apart, so it is never counted as owned.
  static String mugsHeld(int owned, int wanted) {
    if (wanted == 0) return mugCount(owned);
    if (owned == 0) {
      return _f('mugsOnWishlist', '{mugs} on the wishlist', {
        'mugs': mugCount(wanted),
      });
    }
    return _f('mugsAndWishlist', '{mugs}, {wanted} on the wishlist', {
      'mugs': mugCount(owned),
      'wanted': wanted,
    });
  }

  /// The year and series of a mug in a list, or null if it has neither.
  static String? mugMeta(int? year, String? series) => switch ((year, series)) {
    (null, null) => null,
    (final int y, null) => '$y',
    (null, final String s) => s,
    (final int y, final String s) => '$y, $s',
  };

  /// A mug that is no longer sold, with the year it was last sold.
  static String retiredIn(int year) =>
      _f('retiredIn', 'Retired {year}', {'year': year});

  /// A mug that is announced for a later year and not in any shop yet.
  static String comingIn(int year) =>
      _f('comingIn', 'Coming in {year}', {'year': year});

  // Shelf

  /// Sticker on a shelf mug that has extra copies: "x2" for two in all.
  static String copiesBadge(int copies) => 'x$copies';

  // The page of one series.

  /// Top of the page of a series: how many of its mugs the user has.
  static String seriesCount(int owned, int total) => _f(
    'seriesCount',
    'You have {owned} of {total}',
    {'owned': owned, 'total': total},
  );

  /// The same when none is missing; [total] is at least 2.
  static String seriesAll(int total) =>
      _f('seriesAll', 'You have all {total}', {'total': total});

  /// The state of one mug the user does not have, on the page of its series.
  static String get isMissing => _t('isMissing', 'Missing');

  /// Button over a long series.
  static String get showOnlyMissing =>
      _t('showOnlyMissing', 'Show only the missing');

  /// The state after [showOnlyMissing].
  static String get onlyMissingShown =>
      _t('onlyMissingShown', 'Only the missing mugs are shown.');

  /// Button on the page of a mug, and the way back from [showOnlyMissing].
  static String get seeWholeSeries =>
      _t('seeWholeSeries', 'See the whole series');

  /// Button in Find a mug, when the search names a series.
  static String seeSeries(String series) =>
      _f('seeSeries', 'See the whole series: {series}', {'series': series});

  /// Button that opens the page of a missing mug.
  static String get moreAboutMug => _t('moreAboutMug', 'More about this mug');

  /// The page of a series that is no longer in the catalog.
  static String get seriesNotFound =>
      _t('seriesNotFound', 'This series was not found.');

  /// Slip with Undo after a mug was marked on the page of its series.
  static String toastOwnedName(String name) =>
      _f('toastOwnedName', '{name} is on the shelf!', {'name': name});

  static String toastWishlistName(String name) =>
      _f('toastWishlistName', '{name} is on your wishlist.', {'name': name});

  // Mug detail.

  /// Title of the mug detail screen.
  static String get detailTitle => _t('detailTitle', 'Mug');

  /// Fact label.
  static String get detailYear => _t('detailYear', 'Year');

  /// Fact label.
  static String get detailSize => _t('detailSize', 'Size');

  /// How much a mug holds: litres with at most two decimals, and millilitres
  /// below 0.1 litre.
  static String mugSize(num litres) {
    if (litres < 0.1) {
      return _f('millilitres', '{ml} ml', {'ml': (litres * 1000).round()});
    }
    final l = litres.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    return _f('litres', '{l} l', {
      'l': L10n.language == 'en' ? l : l.replaceFirst('.', ','),
    });
  }

  /// Fact label.
  static String get detailSeries => _t('detailSeries', 'Series');

  /// The name of an edition.
  static String edition(MugEdition edition) => switch (edition) {
    MugEdition.regular => _t('editionRegular', 'Regular'),
    MugEdition.seasonal => filterSeasonal,
    MugEdition.limited => filterLimited,
  };

  // Overview.

  /// Overview tile.
  static String get overviewOwned => _t('overviewOwned', 'Mugs I own');

  /// Overview tile.
  static String get overviewCopies => _t('overviewCopies', 'Copies in total');

  /// Overview tile.
  static String get overviewWishlist =>
      _t('overviewWishlist', 'On my wishlist');

  /// Overview tile.
  static String get overviewNotOwned => _t('overviewNotOwned', 'Missing');

  /// Overview tile.
  static String get overviewCatalog =>
      _t('overviewCatalog', 'Mugs in the catalog');

  /// Overview tile for the total value.
  static String get overviewWorth => _t('overviewWorth', 'Total value');

  /// The total value on the worth tile, with [amount] from [money].
  static String overviewAbout(String amount) =>
      _f('overviewAbout', 'about {amount}', {'amount': amount});

  /// The worth tile when no owned mug has a value.
  static String get overviewNoWorth => _t('overviewNoWorth', 'No values yet');

  /// Under the tiles: how many of the [owned] mugs use the catalog range.
  static String overviewFromGuide(int fromGuide, int owned) => _f(
    'overviewFromGuide',
    '{fromGuide} of {owned} from the rough guide',
    {'fromGuide': fromGuide, 'owned': owned},
  );

  /// Under the tiles: owned mugs that add nothing to the total.
  static String overviewNoValue(int count) =>
      _f('overviewNoValue', '{count} with no value', {'count': count});

  /// Under the tiles.
  static String get overviewNote =>
      _t('overviewNote', 'Values are rough guides, not valuations.');

  /// Heading of the list of series.
  static String get overviewSeries => _t('overviewSeries', 'By series');

  /// One series row: how many of its mugs the user owns.
  static String overviewSeriesCount(int owned, int total) => _f(
    'overviewSeriesCount',
    '{owned} of {total}',
    {'owned': owned, 'total': total},
  );

  /// An amount of money, rounded to whole units. English: "€1,234" and
  /// "NOK 1,234". The other languages: "1 234 €", with spaces that do not
  /// break.
  static String money(num amount, DisplayCurrency currency) {
    final english = L10n.language == 'en';
    final digits = amount.round().abs().toString();
    final grouped = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        grouped.write(english ? ',' : '\u00a0');
      }
      grouped.write(digits[i]);
    }
    final sign = amount.round() < 0 ? '-' : '';
    final euro = currency == DisplayCurrency.eur;
    if (!english) {
      return '$sign$grouped\u00a0${euro ? '€' : currency.code}';
    }
    return euro ? '$sign€$grouped' : '$sign${currency.code} $grouped';
  }

  /// A value the user typed, with its rough amount in the display currency:
  /// "€20 (about NOK 232)". [own] and [converted] come from [money].
  static String valueConverted(String own, String converted) => _f(
    'valueConverted',
    '{own} (about {converted})',
    {'own': own, 'converted': converted},
  );

  // Settings.

  /// Title of the Settings screen.
  static String get settingsTitle => _t('settingsTitle', 'Settings');

  /// Settings note title.
  static String get groupLook => _t('groupLook', 'Look');

  /// Settings note title.
  static String get groupLanguage => _t('groupLanguage', 'Language');

  /// Settings row and screen title.
  static String get sceneryTitle => _t('sceneryTitle', 'Scenery');

  /// Settings row state: the scene changes at each start.
  static String get sceneryRandomState =>
      _t('sceneryRandomState', 'Changes each time');

  /// Settings row state: one scene is chosen. [name] is the scene title.
  static String sceneryFixedState(String name) =>
      _f('sceneryFixedState', 'Always {name}', {'name': name});

  /// Settings row.
  static String get themeTitle => _t('themeTitle', 'Light or dark');

  /// Theme pill and state: follow the phone.
  static String get themeSystem => _t('themeSystem', 'Automatic');
  static String get themeSystemState =>
      _t('themeSystemState', 'Follows my phone');

  /// Theme pill and state: always light.
  static String get themeLight => _t('themeLight', 'Light');
  static String get themeLightState => _t('themeLightState', 'Light paper');

  /// Theme pill and state: always dark.
  static String get themeDark => _t('themeDark', 'Dark');
  static String get themeDarkState => _t('themeDarkState', 'Night paper');

  /// Settings row: the pencil look, or the Clear one for people who find it
  /// hard to read. "High contrast" is what the phone calls it.
  static String get clearTitle => _t('clearTitle', 'Lines and letters');
  static String get clearSystemState =>
      _t('clearSystemState', 'High contrast when my phone asks for it');
  static String get clearOff => _t('clearOff', 'Normal');
  static String get clearOffState =>
      _t('clearOffState', 'Pencil lines, handwritten titles');
  static String get clearOn => _t('clearOn', 'Clear');
  static String get clearOnState =>
      _t('clearOnState', 'High contrast, plain letters');

  /// Settings row.
  static String get motionTitle => _t('motionTitle', 'Motion');

  /// Motion pill and state: follow the phone.
  static String get motionSystem => _t('motionSystem', 'Automatic');
  static String get motionSystemState =>
      _t('motionSystemState', 'Follows my phone');

  /// Motion pill and state: full movement even if the phone asks for less.
  static String get motionFull => _t('motionFull', 'Full');
  static String get motionFullState =>
      _t('motionFullState', 'Always full movement');

  /// Motion pill and state: no movement, only fades.
  static String get motionReduced => _t('motionReduced', 'Reduced');
  static String get motionReducedState =>
      _t('motionReducedState', 'Calm, no movement');

  /// Settings row: how big text, icons and buttons are.
  static String get uiSizeTitle => _t('uiSizeTitle', 'Text size');

  /// Size pill and state: a step smaller.
  static String get uiSizeCompact => _t('uiSizeCompact', 'Compact');

  /// Size pill and state: the default.
  static String get uiSizeNormal => _t('uiSizeNormal', 'Normal');

  /// Size pill and state: a step bigger.
  static String get uiSizeLarge => _t('uiSizeLarge', 'Large');

  /// Size pill and state: the biggest step.
  static String get uiSizeExtraLarge => _t('uiSizeExtraLarge', 'Extra large');

  /// Settings row.
  static String get defaultViewTitle => _t('defaultViewTitle', 'Opens with');

  static String get defaultViewShelfState =>
      _t('defaultViewShelfState', 'My mugs');

  static String get defaultViewMissingState =>
      _t('defaultViewMissingState', 'Mugs I do not have yet');

  /// Settings row.
  static String get sortTitle => _t('sortTitle', 'Sort mugs by');

  /// Sort pill and state: by name.
  static String get sortName => _t('sortName', 'Name');
  static String get sortNameState => _t('sortNameState', 'A to Z');

  /// Sort pill and state: by year.
  static String get sortYear => _t('sortYear', 'Year');
  static String get sortYearState => _t('sortYearState', 'Newest first');

  /// Sort pill and state: by series.
  static String get sortSeries => _t('sortSeries', 'Series');
  static String get sortSeriesState =>
      _t('sortSeriesState', 'Grouped by series');

  /// Settings row.
  static String get currencyTitle => _t('currencyTitle', 'Currency');

  /// Settings row state. [code] is the currency code, like EUR.
  static String currencyState(String code) =>
      _f('currencyState', 'Values shown in {code}', {'code': code});

  /// Small note under the Currency pills.
  static String get currencyNote =>
      _t('currencyNote', 'Values in another currency are converted roughly.');

  /// Language pills. Each language is named in itself, in every language.
  static String get languageEnglish => _t('languageEnglish', 'English');
  static String get languageNorwegian => _t('languageNorwegian', 'Norsk');
  static String get languageFinnish => _t('languageFinnish', 'Suomi');
  static String get languageSwedish => _t('languageSwedish', 'Svenska');

  /// Settings row.
  static String get catalogTitle => _t('catalogTitle', 'Mug catalog');

  /// Settings row state.
  static String get catalogCheck => _t('catalogCheck', 'Check for new mugs');

  /// Settings row state while the check runs.
  static String get catalogChecking =>
      _t('catalogChecking', 'Checking for new mugs');

  /// Settings row state after a check that found nothing new.
  static String get catalogUpToDate => _t('catalogUpToDate', 'Up to date');

  /// Settings row state after a check that brought in a new catalog.
  /// [date] is the publish date.
  static String catalogUpdatedTo(String date) =>
      _f('catalogUpdatedTo', 'Updated to {date}', {'date': date});

  /// Settings row state after a new catalog came in and the manifest has no
  /// date.
  static String get catalogUpdated => _t('catalogUpdated', 'Updated');

  /// Settings row state when this build has no catalog address.
  static String get catalogNoSource =>
      _t('catalogNoSource', 'This build has no catalog address.');

  /// Settings row state.
  static String get exportState => _t(
    'exportState',
    'You choose where to put it, for example e-mail or Google Drive.',
  );

  /// Settings row.
  static String get importTitle => _t('importTitle', 'Bring a copy back');

  /// Settings row state.
  static String get importState =>
      _t('importState', 'Get your mugs from a copy you saved');

  /// Sticky note: the backup file could not be made.
  static String get exportFailed =>
      _t('exportFailed', 'The copy could not be made.');

  /// Sticky note: the file the user chose to replace could not be written, nor
  /// given its old content back.
  static String get saveDamaged => _t(
    'saveDamaged',
    'The copy could not be made, and the old copy may be damaged. Save a new copy with another name.',
  );

  /// Sticky note: the picked file is not a backup.
  static String get importNotAPack =>
      _t('importNotAPack', 'This file is not a copy from Mukihylly.');

  /// Sticky note: the picked file begins as a backup, but is cut off or damaged.
  static String get importDamaged => _t(
    'importDamaged',
    'This file is damaged or not whole. Try another copy if you have one.',
  );

  /// Sticky note: the backup holds no collection.
  static String get importNoCollection =>
      _t('importNoCollection', 'There are no mugs in this copy.');

  /// Sticky note: the collection in the backup cannot be read.
  static String get importBadCollection =>
      _t('importBadCollection', 'This copy is damaged.');

  /// Sticky note: the backup was made by a newer app.
  static String get importNewer => _t(
    'importNewer',
    'This copy is from a newer Mukihylly. Update the app to open it.',
  );

  /// Sticky note: the file could not be read or written.
  static String get importUnreadable =>
      _t('importUnreadable', 'The file could not be read.');

  /// Sticky note: restoring failed half way and the old data is back.
  static String get importFailed => _t(
    'importFailed',
    'The copy could not be used. Your mugs are as before.',
  );

  /// Title of the confirm dialog of an import.
  static String get importConfirmTitle =>
      _t('importConfirmTitle', 'Replace the mugs on this phone?');

  /// Body of the confirm dialog of an import.
  static String get importConfirmBody => _t(
    'importConfirmBody',
    'Your mugs and photos here are replaced by the ones in the copy. You can undo this for 30 days.',
  );

  /// The same on a phone with no mug: nothing is replaced, and there is no
  /// Undo to promise.
  static String get importConfirmEmpty => _t(
    'importConfirmEmpty',
    'This phone has no mugs yet. You get the mugs and photos in the copy.',
  );

  /// Confirm dialog: what the copy holds, in numbers.
  static String importFileHas(int mugs, int wanted, int photos) => _f(
    'importFileHas',
    'In the copy: {mugs}, {wanted} on the wishlist, {photos}.',
    {'mugs': mugCount(mugs), 'wanted': wanted, 'photos': photoCount(photos)},
  );

  /// Confirm dialog: what the phone holds now and will lose.
  static String importYouHave(int mugs, int wanted) => _f(
    'importYouHave',
    'On this phone now: {mugs}, {wanted} on the wishlist.',
    {'mugs': mugCount(mugs), 'wanted': wanted},
  );

  /// How many photos.
  static String photoCount(int n) => n == 1
      ? _t('photoCountOne', '1 photo')
      : _f('photoCountMany', '{n} photos', {'n': n});

  /// Confirm dialog button that goes ahead.
  static String get importReplace => _t('importReplace', 'Replace');

  /// Confirm dialog button that stops.
  static String get importCancel => _t('importCancel', 'Cancel');

  /// Sticky note: the page was left before the copy could be brought back.
  static String get importLeft => _t(
    'importLeft',
    'The copy was not brought back, because you left the page.',
  );

  /// Confirm dialog text while the backup is being restored.
  static String get fetchingCopy => _t('fetchingCopy', 'Fetching the copy...');
  static String get fetchingCopyWait =>
      _t('fetchingCopyWait', 'Still fetching the copy. Wait a little.');
  static String get fetchStalled => _t(
    'fetchStalled',
    'The copy did not arrive. Check the internet and try again.',
  );
  static String get importWorking =>
      _t('importWorking', 'Getting your mugs...');

  /// Sticky note after a restore.
  static String importDone(int mugs, int photos, {int wanted = 0}) => _f(
    'importDone',
    'Your mugs are back: {mugs}, {photos}.',
    {'mugs': mugsHeld(mugs, wanted), 'photos': photoCount(photos)},
  );

  /// Title of the note after a copy replaced the mugs. It waits for an answer.
  static String get importDoneTitle =>
      _t('importDoneTitle', 'The copy is back');

  /// On that note: how long the mugs from before are kept, and where.
  static String importUndoKept(DateTime until) => _f(
    'importUndoKept',
    'The mugs you had before are kept at least until {date}. You find them in Settings, under "{page}".',
    {'date': date(until), 'page': safeTitle},
  );

  /// Button on that note: the mugs from the copy stay.
  static String get importKeep => _t('importKeep', 'Keep these');

  /// Settings row and its question: the undo of bringing a copy back.
  static String get undoRestoreTitle =>
      _t('undoRestoreTitle', 'Undo: get back the mugs you had before');

  /// The same for the mugs that an Undo replaced.
  static String get switchBackTitle =>
      _t('switchBackTitle', 'Get back the mugs you had before you tapped Undo');

  /// Button of that question.
  static String get switchBackYes => _t('switchBackYes', 'Get them back');

  /// Undo row state: which mugs, and how long they are kept at least. The time
  /// of day tells two rows of one day apart.
  static String undoRestoreState(
    DateTime day,
    int mugs,
    DateTime until, {
    int wanted = 0,
  }) => _f(
    'undoRestoreState',
    'What you had on {date} ({mugs}). Kept at least until {until}.',
    {
      'date': dateAndTime(day),
      'mugs': mugsHeld(mugs, wanted),
      'until': date(until),
    },
  );

  /// What the undo does, also with changes made since.
  static String undoRestoreBody(
    DateTime day,
    int mugs,
    DateTime until, {
    int wanted = 0,
  }) => _f(
    'undoRestoreBody',
    'You get back what you had on {date} ({mugs}). The mugs you have now, with your changes, are kept at least until {until}, so you can switch back.',
    {
      'date': dateAndTime(day),
      'mugs': mugsHeld(mugs, wanted),
      'until': date(until),
    },
  );

  /// Undo row state when the promised day is over: they stay until the user
  /// deletes them (or the app no longer needs them).
  static String keptPastState(DateTime day, int mugs, {int wanted = 0}) => _f(
    'keptPastState',
    'The mugs from before: what you had on {date} ({mugs}). You can delete them if you do not need them.',
    {'date': dateAndTime(day), 'mugs': mugsHeld(mugs, wanted)},
  );

  /// Button in that row, and in its question.
  static String get deleteKept => _t('deleteKept', 'Delete these');

  /// Title of the question.
  static String get deleteKeptTitle =>
      _t('deleteKeptTitle', 'Delete these mugs?');

  /// What the delete takes away, and what stays.
  static String deleteKeptBody(DateTime day, int mugs, {int wanted = 0}) => _f(
    'deleteKeptBody',
    'What you had on {date} ({mugs}) is deleted from this phone, with the photos. The mugs you have now stay. This cannot be undone.',
    {'date': dateAndTime(day), 'mugs': mugsHeld(mugs, wanted)},
  );

  /// Sticky note after the delete.
  static String get deleteKeptDone =>
      _t('deleteKeptDone', 'The mugs from before are deleted.');

  /// Sticky note when the delete failed.
  static String get deleteKeptFailed =>
      _t('deleteKeptFailed', 'They could not be deleted. Nothing is changed.');

  /// Sticky note: mugs are being swapped or a copy is being made.
  static String get mugsBusy =>
      _t('mugsBusy', 'The app is busy with your mugs. Try again in a moment.');

  /// Sticky note after the undo.
  static String get undoRestoreDone =>
      _t('undoRestoreDone', 'You have the mugs from before again.');

  /// Sticky note: no space to bring a copy back or to undo it.
  static String get phoneFull => _t(
    'phoneFull',
    'The phone is full. Nothing is changed. Free some space and try again.',
  );

  /// Sticky note: a copy is being saved, so the mugs cannot be swapped.
  static String get copyBusy =>
      _t('copyBusy', 'A copy is being saved. Try again in a moment.');

  /// Notice when the collection file could not be read this session.
  static String get collectionReadOnly => _t(
    'collectionReadOnly',
    'Your mugs could not be read. Nothing is changed until this is fixed.',
  );

  /// Notice when the start could not move files it has to move first.
  static String get collectionMoveFailed => _t(
    'collectionMoveFailed',
    'Nothing can be saved right now. The phone may be full. Free some space, then close the app and open it again.',
  );

  /// The notice of a session that saves nothing, by its cause.
  static String collectionLocked({required bool moveFailed}) =>
      moveFailed ? collectionMoveFailed : collectionReadOnly;

  /// Notice when the collection file was damaged and set aside.
  static String get collectionSetAside => _t(
    'collectionSetAside',
    'Your saved mugs could not be read. They are kept aside on this phone, and My mugs starts empty.',
  );

  /// The card on My mugs when the collection file was damaged and set aside.
  static String get unreadCardBody => _t(
    'unreadCardBody',
    'Your saved mugs could not be read. They are kept on this phone.',
  );

  /// Button that puts that card away. Nothing is deleted.
  static String get unreadCardHide => _t('unreadCardHide', 'Hide this message');

  /// Notice when a change could not be saved.
  static String get saveFailed =>
      _t('saveFailed', 'Not saved. The phone may be full.');

  /// Button on those notices that opens Settings, where the restore row is.
  static String get collectionNoticeAction =>
      _t('collectionNoticeAction', 'Open Settings');

  /// Settings, Backup: row to put back a collection the app set aside.
  static String get restoreAsideTitle =>
      _t('restoreAsideTitle', 'Bring back the mugs kept aside');

  /// Restore row state: when it was set aside and how many mugs it has.
  static String restoreAsideState(DateTime day, int mugs, {int wanted = 0}) =>
      _f('restoreAsideState', 'Kept aside {date}, {mugs}', {
        'date': date(day),
        'mugs': mugsHeld(mugs, wanted),
      });

  /// Confirm dialog of the restore: what happens.
  static String restoreAsideBody(int mugs, {int wanted = 0}) => _f(
    'restoreAsideBody',
    'This puts back what was kept aside on this phone: {mugs}. The mugs you have now are kept aside too, so you can switch back.',
    {'mugs': mugsHeld(mugs, wanted)},
  );

  /// Sticky note after the restore.
  static String get restoreAsideDone =>
      _t('restoreAsideDone', 'The mugs kept aside are back.');

  /// Sticky note when the restore failed.
  static String get restoreAsideFailed => _t(
    'restoreAsideFailed',
    'They could not be brought back. Your mugs are as before.',
  );

  // Backup layers.

  /// Settings, Backup: what "no account, nothing collected" means for a lost phone.
  static String get backupStaysBody => _t(
    'backupStaysBody',
    'Your mugs, notes and photos are yours alone. Mukihylly has no account. We cannot see them, so we cannot bring them back. A copy can.',
  );

  /// Settings, Backup: Android backs up too, but the app cannot see whether it worked.
  static String get backupAndroidNote => _t(
    'backupAndroidNote',
    'Your phone may also keep its own copy, but we cannot see if it did.',
  );

  /// Settings row: the automatic copy to a folder the user picks.
  static String get copyTitle => _t('copyTitle', 'Save a copy automatically');

  /// Settings: what the automatic copy does.
  static String get copyBody => _t(
    'copyBody',
    'Choose a folder, for example in Google Drive or on your phone. After you change something, the app puts a new copy there, at most once a day. Your phone does the sending.',
  );

  /// Automatic copy row: when the last copy worked. [day] is a day.
  static String copyLast(DateTime day) =>
      _f('copyLast', 'Last copy: {date}', {'date': date(day)});

  /// Automatic copy row: the folder in use.
  static String copyFolder(String name) =>
      _f('copyFolder', 'Folder: {name}', {'name': name});

  /// Automatic copy row: no copy yet.
  static String get copyNever => _t('copyNever', 'No copy saved yet.');

  /// Automatic copy row: the folder cannot be used any more.
  static String get copyProblemLost =>
      _t('copyProblemLost', 'Couldn\'t save to your folder. Pick it again?');

  /// Automatic copy row: one copy did not work.
  static String get copyProblemFailed => _t(
    'copyProblemFailed',
    'Couldn\'t save a copy this time. Mukihylly will try again later.',
  );

  /// Button: open the folder picker.
  static String get copyPick => _t('copyPick', 'Pick a folder');

  /// Button: pick another folder.
  static String get copyChange => _t('copyChange', 'Pick another folder');

  /// Button: save a copy now.
  static String get copyNow => _t('copyNow', 'Save a copy now');

  /// Button: turn the automatic copy off.
  static String get copyTurnOff => _t('copyTurnOff', 'Turn off');

  /// The line under the note and the price once they are on the phone.
  static String get fieldSaved => _t('fieldSaved', 'Saved');

  /// Sticky note: a copy was saved.
  static String get copySaved => _t('copySaved', 'Copy saved.');

  /// Automatic copy row: the collection is empty, so nothing was copied.
  static String get copyNothingYet =>
      _t('copyNothingYet', 'Nothing to copy yet. Add a mug first.');

  /// Automatic copy row: another job runs, or the collection cannot be read.
  static String get copyNotNow =>
      _t('copyNotNow', 'No copy was made just now.');

  /// Backup reminder: the automatic copy has failed for a week.
  static String get remindCopyStopped => _t(
    'remindCopyStopped',
    'The automatic copy has not worked for a week. Check the folder in Settings.',
  );

  /// Automatic copy row while a copy is written.
  static String get copyWorking => _t('copyWorking', 'Saving...');

  /// Settings row: how much space the collection and photos use.
  static String get sizeTitle => _t('sizeTitle', 'Space used');

  /// Size row state. [size] is like "4.2 MB".
  static String sizeState(String size) =>
      _f('sizeState', 'Your mugs and photos take {size}.', {'size': size});

  /// Size row warning: Android's Auto Backup skips an app over 25 MB.
  static String get sizeLarge => _t(
    'sizeLarge',
    "The phone's own copy may skip the app when it is this big. Save a copy.",
  );

  /// Size row: photos still in the older PNG format. [photos] is a count text.
  static String sizeLegacy(int photos) => _f(
    'sizeLegacy',
    'Older, larger format: {photos}. They shrink by themselves when the app starts.',
    {'photos': photoCount(photos)},
  );

  /// Settings row: the backup reminders.
  static String get remindTitle =>
      _t('remindTitle', 'Remind me to save a copy');

  /// Reminder row state when on.
  static String get remindOnState =>
      _t('remindOnState', 'A small note now and then');

  /// Reminder row state when off.
  static String get remindOffState => _t('remindOffState', 'No reminders');

  /// Chip: reminders on.
  static String get remindOn => _t('remindOn', 'On');

  /// Chip: reminders off.
  static String get remindOff => _t('remindOff', 'Off');

  /// Reminder note: many changes since the last backup.
  static String remindChanges(int n) => _f(
    'remindChanges',
    'You have made {n} changes since your last copy. It takes one tap.',
    {'n': n},
  );

  /// Reminder note: a month since the last backup.
  static String remindMonth(DateTime day) => _f(
    'remindMonth',
    'Your last copy is from {date}. Your mugs deserve a fresh one.',
    {'date': date(day)},
  );

  /// Reminder note: ten mugs and no backup yet.
  static String remindNever(int mugs, {int wanted = 0}) => _f(
    'remindNever',
    'Only on this phone: {mugs}. Save a copy so they survive a lost phone.',
    {'mugs': mugsHeld(mugs, wanted)},
  );

  /// Reminder note button: make a backup file now.
  static String get remindAction => _t('remindAction', 'Save a copy now');

  /// Settings row and screen title: moving to a new phone.
  static String get newPhoneTitle =>
      _t('newPhoneTitle', 'Moving to a new phone');

  /// Settings row state of the new phone checklist.
  static String get newPhoneState => _t('newPhoneState', 'Three steps');

  /// New phone checklist, step 1 (old phone).
  static String get newPhoneStep1 => _t(
    'newPhoneStep1',
    'On the old phone: send your mugs to yourself, for example by e-mail or Google Drive.',
  );

  /// New phone checklist, step 2 (send the file).
  static String get newPhoneStep2 => _t(
    'newPhoneStep2',
    'On the new phone: get Mukihylly from the app store and open it.',
  );

  /// New phone checklist, step 3 (keep the old phone).
  static String get newPhoneStep3 => _t(
    'newPhoneStep3',
    'On the new phone: open Settings, then "Keep my mugs safe" and "Moving to a new phone". Tap "Get my mugs back". If your mugs are already there, you are done.',
  );

  /// About: nothing is collected, so a backup is the only way back.
  static String get aboutNoData => _t(
    'aboutNoData',
    'We collect nothing about you, and we can\'t see what you save. That also means we can\'t get it back for you: if your phone is lost or broken, a copy is the only way to keep your mugs.',
  );

  /// About: made with love, offered as it is, no guarantees.
  static String get aboutNoGuarantee => _t(
    'aboutNoGuarantee',
    'Mukihylly is made with love by a small group of fans and offered as it is. We do our best, but we can\'t promise that everything always works, that the catalog is always up to date, or that the app will be around forever. There are no guarantees and no promised uptime. Thank you for understanding, and thank you for collecting with us.',
  );

  /// Settings row.
  static String get picturesTitle => _t('picturesTitle', 'Mug pictures');

  /// Settings row state.
  static String get picturesState => _t('picturesState', 'Not downloaded');

  /// Pictures row state while the pack comes in.
  static String picturesDownloading(int percent) =>
      _f('picturesDownloading', 'Downloading {percent}%', {'percent': percent});

  /// Pictures row state while the pack comes in and its size is not known.
  static String get picturesDownloadingNoSize =>
      _t('picturesDownloadingNoSize', 'Downloading');

  /// Pictures row state when the pack is on the phone.
  static String get picturesDownloaded =>
      _t('picturesDownloaded', 'Downloaded');

  /// Pictures row state when the catalog has switched the pictures off.
  static String get picturesSwitchedOff =>
      _t('picturesSwitchedOff', 'Not available right now');

  /// Pictures row error line after a failed download.
  static String get picturesDownloadFailed => _t(
    'picturesDownloadFailed',
    'Could not download the pictures. Nothing was changed.',
  );

  /// Pictures row error line after a failed removal.
  static String get picturesRemoveFailed =>
      _t('picturesRemoveFailed', 'Could not remove the pictures.');

  /// Pictures row button.
  static String get picturesRemoveButton =>
      _t('picturesRemoveButton', 'Remove');

  /// Title of the dialog that asks before the pictures are removed.
  static String get picturesRemoveAskTitle =>
      _t('picturesRemoveAskTitle', 'Remove mug pictures?');

  /// Body of the dialog that asks before the pictures are removed.
  static String get picturesRemoveAsk => _t(
    'picturesRemoveAsk',
    'They are deleted from this phone. You can download them again later.',
  );

  /// Scene pack row: the free download of extra scenes.
  static String get scenePackTitle => _t('scenePackTitle', 'Extra scenes');

  /// Scene pack row state before the download, when the size is not known.
  static String get scenePackNotDownloadedNoSize =>
      _t('scenePackNotDownloadedNoSize', 'Free, not downloaded');

  /// Scene pack row state once the pack is on the phone.
  static String get scenePackDownloaded =>
      _t('scenePackDownloaded', 'Downloaded. The scenes are in Scenery.');

  /// Scene pack row error after a failed download.
  static String get scenePackDownloadFailed => _t(
    'scenePackDownloadFailed',
    'Could not download the scenes. Nothing was changed.',
  );

  /// Scene pack row error after a failed removal.
  static String get scenePackRemoveFailed =>
      _t('scenePackRemoveFailed', 'Could not remove the scenes.');

  /// Title of the dialog that asks before the scene pack is removed.
  static String get scenePackRemoveAskTitle =>
      _t('scenePackRemoveAskTitle', 'Remove the extra scenes?');

  /// Body of the dialog that asks before the scene pack is removed.
  static String get scenePackRemoveAsk => _t(
    'scenePackRemoveAsk',
    'They are deleted from this phone. If one of them is your scene, the '
        'scene changes each time instead. You can download them again later.',
  );

  /// Quick scan row.
  static String get quickScanTitle =>
      _t('quickScanTitle', 'What the camera needs');

  /// Quick scan row state when the host offers nothing yet.
  static String get quickScanUnavailable =>
      _t('quickScanUnavailable', 'Not available yet');

  /// Quick scan row error line after a failed download.
  static String get quickScanDownloadFailed => _t(
    'quickScanDownloadFailed',
    'Could not download what the camera needs. Nothing was changed.',
  );

  /// Quick scan row error line after a failed removal.
  static String get quickScanRemoveFailed =>
      _t('quickScanRemoveFailed', 'Could not remove what the camera needs.');

  /// Title of the dialog that asks before the files are removed.
  static String get quickScanRemoveAskTitle =>
      _t('quickScanRemoveAskTitle', 'Remove what the camera needs?');

  /// Body of the dialog that asks before the files are removed.
  static String get quickScanRemoveAsk => _t(
    'quickScanRemoveAsk',
    'It is deleted from this phone. You can download it again later.',
  );

  /// Button that closes a dialog without doing anything.
  static String get dialogCancel => _t('dialogCancel', 'Cancel');

  /// A file size for the user in the app language: whole kilobytes under one
  /// megabyte, else megabytes with one decimal.
  static String fileSize(int bytes) {
    final kb = (bytes / 1000).ceil();
    if (kb < 1000) return _f('kilobytes', '{kb} KB', {'kb': kb});
    final mb = (bytes / 1000000).toStringAsFixed(1);
    return _f('megabytes', '{mb} MB', {
      'mb': L10n.language == 'en' ? mb : mb.replaceFirst('.', ','),
    });
  }

  /// Settings row and screen title.
  static String get aboutTitle => _t('aboutTitle', 'About Mukihylly');

  /// Settings row state.
  static String get aboutState => _t('aboutState', 'An unofficial fan project');

  /// Scenery screen: heading of the style pills.
  static String get sceneryStyleHeading =>
      _t('sceneryStyleHeading', 'Style for changing scenes');

  /// Scenery screen: line under the style pills.
  static String get sceneryStyleNote =>
      _t('sceneryStyleNote', 'Used when the scene changes each time.');

  /// Scenery screen: style pill.
  static String get sceneStylePencil => _t('sceneStylePencil', 'Pencil');

  /// Scenery screen: style pill.
  static String get sceneStyleInk => _t('sceneStyleInk', 'Ink');

  /// Scenery screen: style pill.
  static String get sceneStyleBoth => _t('sceneStyleBoth', 'Both');

  /// Scenery screen: line under the random choice.
  static String get sceneryRandomNote =>
      _t('sceneryRandomNote', 'A new picture every start');

  /// Scenery screen, plate grid: short title of the choice that picks a scene
  /// at each start. Its subtitle is [sceneryRandomNote].
  static String get sceneryPlateRandomTitle =>
      _t('sceneryPlateRandomTitle', 'Change each time');

  /// Scenery screen, plate grid: first short line on a locked treat plate,
  /// e.g. "5 of 10 mugs".
  static String sceneryLockedMugs(int mugs, int mugsNeeded) => _f(
    'sceneryLockedMugs',
    '{mugs} of {mugsNeeded} mugs',
    {'mugs': mugs, 'mugsNeeded': mugsNeeded},
  );

  /// Scenery screen, plate grid: second short line on a locked treat plate,
  /// e.g. "14 days left".
  static String sceneryLockedDays(int daysLeft) => daysLeft == 1
      ? _t('sceneryLockedDayOne', '1 day left')
      : _f('sceneryLockedDaysMany', '{days} days left', {'days': daysLeft});

  /// Scenery screen: the unlock rule, once on a small paper tag above the
  /// first group with a locked plate. [mugsNeeded] and [daysNeeded] are the
  /// rule. It says nothing about ratings.
  static String sceneryUnlockRule(int mugsNeeded, int daysNeeded) => _f(
    'sceneryUnlockRule',
    'Add {mugsNeeded} mugs or wait {daysNeeded} days to unlock scenes',
    {'mugsNeeded': mugsNeeded, 'daysNeeded': daysNeeded},
  );

  /// Scenery screen: line under a pencil scene.
  static String get sceneryPencilNote =>
      _t('sceneryPencilNote', 'Coloured pencil');

  /// Scenery screen: line under an ink scene.
  static String get sceneryInkNote => _t('sceneryInkNote', 'Ink print');

  /// Scenery screen: the name of the scene with the kick sled and the houses.
  static String get sceneWinterVillage =>
      _t('sceneWinterVillage', 'Winter Village');

  /// Scenery screen: the names of the other scenes this build knows.
  static String get sceneSnowyPond => _t('sceneSnowyPond', 'Snowy Pond');
  static String get sceneMeadowDay => _t('sceneMeadowDay', 'Meadow Day');
  static String get sceneSeaRocks => _t('sceneSeaRocks', 'Sea Rocks');
  static String get sceneSpruceWood => _t('sceneSpruceWood', 'Spruce Wood');
  static String get sceneHarbourMorning =>
      _t('sceneHarbourMorning', 'Harbour Morning');
  static String get sceneSnowyYard => _t('sceneSnowyYard', 'Snowy Yard');
  static String get sceneKitchenTable =>
      _t('sceneKitchenTable', 'Kitchen Table');
  static String get sceneNorthernLights =>
      _t('sceneNorthernLights', 'Northern Lights');
  static String get sceneStarryVerandah =>
      _t('sceneStarryVerandah', 'Starry Verandah');
  static String get sceneMidsummerNight =>
      _t('sceneMidsummerNight', 'Midsummer Night');
  static String get sceneBonfireShore =>
      _t('sceneBonfireShore', 'Bonfire Shore');
  static String get sceneMidsummerMeadow =>
      _t('sceneMidsummerMeadow', 'Midsummer Meadow');
  static String get sceneAutumnLake => _t('sceneAutumnLake', 'Autumn Lake');
  static String get sceneBlueberryForest =>
      _t('sceneBlueberryForest', 'Blueberry Forest');
  static String get sceneRainyWindow => _t('sceneRainyWindow', 'Rainy Window');
  static String get sceneSummerVerandah =>
      _t('sceneSummerVerandah', 'Summer Verandah');
  static String get sceneBookshopWindow =>
      _t('sceneBookshopWindow', 'Bookshop Window');
  static String get sceneFoggySkerries =>
      _t('sceneFoggySkerries', 'Foggy Skerries');
  static String get sceneWoodAnemones =>
      _t('sceneWoodAnemones', 'Wood Anemones');
  static String get sceneAppleHarvest =>
      _t('sceneAppleHarvest', 'Apple Harvest');
  static String get sceneBlueHourSkiTrack =>
      _t('sceneBlueHourSkiTrack', 'Blue Hour Ski Track');
  static String get sceneSaunaJetty => _t('sceneSaunaJetty', 'Sauna Jetty');
  static String get sceneAdventWindow =>
      _t('sceneAdventWindow', 'Advent Window');

  /// Note shown once when the everyone's scenes unlock. [title] is the scene
  /// names, joined. It says nothing about ratings.
  static String treatReady(String title) => _f(
    'treatReady',
    'New scenes are ready: {title}. Find them in Settings.',
    {'title': title},
  );

  // About.

  /// About: what the app is.
  static String get aboutWhat => _t(
    'aboutWhat',
    'Mukihylly is a free, unofficial fan project for people who collect '
        'Arabia character mugs. It is made with love, not for profit.',
  );

  /// About: unofficial fan app, not affiliated, and who owns the name. The
  /// only UI text allowed to name the character rights holder (AGENTS.md).
  static String get aboutRights => _t(
    'aboutRights',
    'Mukihylly is an unofficial fan app for collectors. It is not affiliated '
        'with or endorsed by Moomin Characters Oy or Arabia/Fiskars. Moomin is '
        'a trademark of Moomin Characters Oy.',
  );

  /// About: who owns the mug pictures, and how to ask for one to go.
  static String get aboutPictures => _t(
    'aboutPictures',
    'Mug pictures belong to their owners. If you own a picture and want it '
        'removed, contact us.',
  );

  /// [aboutReport] in a build with no catalog pictures.
  static String get aboutContact => _t('aboutContact', 'Contact');

  /// About: the AI note.
  static String get aboutAi => _t(
    'aboutAi',
    'The app is built and maintained with the help of AI coding tools. A '
        'human owner reviews the work and decides.',
  );

  /// About: privacy.
  static String get aboutPrivacy => _t(
    'aboutPrivacy',
    'Your mugs stay on your phone. There is no account and no tracking.',
  );

  /// About: no money in the app.
  static String get aboutFree => _t(
    'aboutFree',
    'Mukihylly is free. It has no ads, no purchases and no paid features.',
  );

  /// About: the bundled fonts and their licence.
  static String get aboutFonts => _t(
    'aboutFonts',
    'The fonts are Patrick Hand and Nunito, used under the SIL Open Font '
        'License 1.1. The full text is under Licenses.',
  );

  /// About: the button that opens the licence page.
  static String get aboutLicenses => _t('aboutLicenses', 'Licenses');

  /// About: heading line of the source code link.
  static String get aboutSource =>
      _t('aboutSource', 'Source code and contributions');

  /// About: heading line of the contact link.
  static String get aboutReport =>
      _t('aboutReport', 'Contact / report a picture');

  /// About: heading line of the e-mail link.
  static String get aboutMail => _t('aboutMail', 'Send us an e-mail');

  /// Settings row, About button and the title of the choice it opens.
  static String get feedbackTitle => _t('feedbackTitle', 'Send feedback');

  /// Settings row state.
  static String get feedbackState =>
      _t('feedbackState', 'Something wrong or missing? Tell us');

  /// Feedback choice: the e-mail button and the line under it.
  static String get feedbackByMail => _t('feedbackByMail', 'Write an e-mail');
  static String get feedbackByMailLine => _t(
    'feedbackByMailLine',
    'No account needed. It goes to the developer and is not public.',
  );

  /// Feedback choice: the GitHub button and the line under it.
  static String get feedbackOnGitHub =>
      _t('feedbackOnGitHub', 'Write on GitHub');
  static String get feedbackOnGitHubLine => _t(
    'feedbackOnGitHubLine',
    'Needs a GitHub account. Everyone can read it.',
  );

  /// Feedback e-mail: where to write.
  static String get feedbackWriteHere => _t('feedbackWriteHere', 'Write here:');

  /// Feedback e-mail: the heading of the filled-in details.
  static String get feedbackDetailsHeading => _t(
    'feedbackDetailsHeading',
    'About the app and phone (delete what you do not want to send):',
  );
  static String feedbackVersion(String version) =>
      _f('feedbackVersion', 'App version: {version}', {'version': version});
  static String feedbackAndroid(String version) =>
      _f('feedbackAndroid', 'Android {version}', {'version': version});
  static String feedbackPhone(String phone) =>
      _f('feedbackPhone', 'Phone: {phone}', {'phone': phone});
  static String feedbackLanguage(String language) => _f(
    'feedbackLanguage',
    'App language: {language}',
    {'language': language},
  );
  static String feedbackTextSize(int percent) =>
      _f('feedbackTextSize', 'Text size: {percent} %', {'percent': percent});

  // The feedback form: the choice that opens it, then the page.
  static String get feedbackInApp =>
      _t('feedbackInApp', 'Write here in the app');
  static String get feedbackFormProblem =>
      _t('feedbackFormProblem', 'Something is wrong');
  static String get feedbackFormIdea =>
      _t('feedbackFormIdea', 'I have an idea');
  static String get feedbackFormText =>
      _t('feedbackFormText', 'What do you want to tell us?');
  static String feedbackFormCount(int count, int max) => _f(
    'feedbackFormCount',
    '{count} of {max} characters',
    {'count': count, 'max': max},
  );
  static String feedbackFormTooLong(int count, int max) => _f(
    'feedbackFormTooLong',
    'Too long: {count} of {max} characters. Shorten it, or send it by e-mail.',
    {'count': count, 'max': max},
  );
  static String get feedbackFormEmail =>
      _t('feedbackFormEmail', 'Your e-mail (only if you want an answer)');
  static String get feedbackFormBadEmail => _t(
    'feedbackFormBadEmail',
    'Check the e-mail address, or leave it empty.',
  );
  static String get feedbackFormDetails =>
      _t('feedbackFormDetails', 'Also send the app version and phone model');
  static String get feedbackFormPrivate => _t(
    'feedbackFormPrivate',
    'It goes to the developer and is not public. Do not write anything secret.',
  );
  static String get feedbackFormAi => _t(
    'feedbackFormAi',
    'We may let an AI helper (Claude from Anthropic) read it.',
  );
  static String get feedbackFormPrivacy =>
      _t('feedbackFormPrivacy', 'Privacy policy');
  static String get feedbackFormSend => _t('feedbackFormSend', 'Send');
  static String get feedbackFormNeedText =>
      _t('feedbackFormNeedText', 'Write something first.');
  static String get feedbackFormSending =>
      _t('feedbackFormSending', 'Sending…');
  static String get feedbackFormRetry => _t('feedbackFormRetry', 'Try again');
  static String get feedbackFormMail =>
      _t('feedbackFormMail', 'Write an e-mail instead');
  static String get feedbackFormLater => _t(
    'feedbackFormLater',
    'We cannot receive this right now. Your text is saved.',
  );
  static String get feedbackFormNoAnswer => _t(
    'feedbackFormNoAnswer',
    'We got no answer. Your text is saved. Check the connection and try again. It is safe to try again without changing anything.',
  );
  static String feedbackFormMaybeSent(String code) => _f(
    'feedbackFormMaybeSent',
    'If it did reach us, the code is {code}.',
    {'code': code},
  );
  static String get feedbackFormFull => _t(
    'feedbackFormFull',
    'We cannot take more today. Your text is saved. Try again tomorrow.',
  );
  static String get feedbackFormRefused => _t(
    'feedbackFormRefused',
    'The app cannot send this. Your text is saved. Send it by e-mail instead.',
  );
  static String get feedbackFormNotSaved => _t(
    'feedbackFormNotSaved',
    'Your phone could not save the text, so it was not sent. Free some space, or send it by e-mail.',
  );
  static String get feedbackFormUnsaved => _t(
    'feedbackFormUnsaved',
    'Your phone cannot save this text now. Copy it before you leave this page.',
  );
  static String get feedbackFormDelete =>
      _t('feedbackFormDelete', 'Delete this draft');
  static String get feedbackFormDeleted =>
      _t('feedbackFormDeleted', 'The draft is deleted.');
  static String get feedbackFormNotDeleted => _t(
    'feedbackFormNotDeleted',
    'The draft could not be deleted. Try again.',
  );
  static String get feedbackFormSent =>
      _t('feedbackFormSent', 'Thank you. We have got it.');
  static String get feedbackFormCode => _t('feedbackFormCode', 'Your code is:');
  static String get feedbackFormLastCode =>
      _t('feedbackFormLastCode', 'We got your last message. Its code is:');
  static String get feedbackFormKeep => _t(
    'feedbackFormKeep',
    'Keep this code. You need it if you want us to delete your message later.',
  );
  static String get feedbackFormCopy => _t('feedbackFormCopy', 'Copy the code');
  static String get feedbackFormCopied =>
      _t('feedbackFormCopied', 'The code is copied.');

  /// About: the version of the app, as in "0.2.1 (2026)".
  static String aboutVersion(String version) =>
      _f('aboutVersion', 'Version {version}', {'version': version});

  /// The button on About and the title of the page it opens.
  static String get whatsNewTitle => _t('whatsNewTitle', "What's new");

  /// Marks the version on the phone in that list.
  static String get whatsNewYours =>
      _t('whatsNewYours', 'You have this version');

  /// The bundled notes could not be read.
  static String get whatsNewFailed =>
      _t('whatsNewFailed', 'Could not show what is new.');

  /// The About paragraphs, in reading order.
  static List<String> get aboutParagraphs => [
    aboutWhat,
    aboutRights,
    if (AppConfig.catalogPictures) aboutPictures,
    aboutAi,
    aboutPrivacy,
    aboutNoData,
    aboutFree,
    aboutNoGuarantee,
    aboutFonts,
  ];

  // Thank you, sponsors.

  /// The title of the sponsors page, and the Settings row and About button
  /// that open it.
  static String get sponsorsTitle => _t('sponsorsTitle', 'Thank you, sponsors');

  /// Settings row state of the sponsors page.
  static String get sponsorsState =>
      _t('sponsorsState', 'Optional sponsoring, every feature is free');

  /// Sponsors page: what sponsors pay for.
  static String get sponsorsIntro => _t(
    'sponsorsIntro',
    'Mukihylly is free for everyone. Sponsors cover the store fees and the '
        'hosting of the catalog and pictures. Thank you!',
  );

  /// [sponsorsIntro] in a build with no catalog pictures.
  static String get sponsorsIntroNoPictures => _t(
    'sponsorsIntroNoPictures',
    'Mukihylly is free for everyone. Sponsors cover the store fees and the '
        'hosting of the catalog. Thank you!',
  );

  /// Sponsors page: sponsoring buys nothing in the app.
  static String get sponsorsUnlocks => _t(
    'sponsorsUnlocks',
    'Sponsoring unlocks nothing. Everything in the app stays free for '
        'everyone.',
  );

  /// Sponsors page: the line over the list of names.
  static String get sponsorsListHeading =>
      _t('sponsorsListHeading', 'With thanks to');

  /// Sponsors page: only people who chose to be public are named.
  static String get sponsorsPublicOnly => _t(
    'sponsorsPublicOnly',
    'Only sponsors who choose to be public are listed.',
  );

  /// Sponsors page: nobody is listed yet.
  static String get sponsorsEmpty =>
      _t('sponsorsEmpty', 'No sponsors yet. You could be the first.');

  /// Sponsors page: the button that opens the sponsor page in the browser.
  static String get sponsorsBecome => _t('sponsorsBecome', 'Become a sponsor');

  // Not yet owned.

  /// Hint inside the search field of Not yet owned.
  static String get searchHint => _t('searchHint', 'Search by name');

  /// Nothing in the list matches the search or the filters.

  /// Nothing in the list matches the filters, and the search is empty.
  static String get noMatchFilters =>
      _t('noMatchFilters', 'No mugs match these filters.');

  /// The wishlist filter with nothing on the wishlist.
  static String get wishlistEmpty => _t(
    'wishlistEmpty',
    'Your wishlist is empty. Tap the heart on a mug to add it.',
  );

  /// Filter chip: no availability filter.
  static String get filterAll => _t('filterAll', 'All');

  /// Filter chip: mugs that are still sold.
  static String get filterShops => _t('filterShops', 'In shops now');

  /// Filter chip: mugs that are no longer sold.
  static String get filterRetired => _t('filterRetired', 'Retired');

  /// Filter chip: seasonal editions.
  static String get filterSeasonal => _t('filterSeasonal', 'Seasonal');

  /// Filter chip: limited editions.
  static String get filterLimited => _t('filterLimited', 'Limited');

  /// Filter chip: only the mugs on the wishlist.
  static String get filterWishlist => _t('filterWishlist', 'Wishlist');

  /// A quiet hint above a mug list, shown the first few times.

  /// Screen reader action on a mug that opens the quick actions menu.
  static String get menuAction => _t('menuAction', 'Quick actions');

  /// Quick actions menu: own the mug.
  static String get menuMarkOwned => _t('menuMarkOwned', 'I have this mug');

  /// Quick actions menu: an owned mug goes to the wishlist instead.
  static String get menuMoveToWishlist =>
      _t('menuMoveToWishlist', 'Move to wishlist');

  /// Quick actions menu: take an owned mug off the shelf.
  static String get menuRemoveOwned =>
      _t('menuRemoveOwned', 'Remove from my shelf');

  /// Tooltip of the heart on a mug that is not on the wishlist.
  static String get wishAdd => _t('wishAdd', 'Put on my wishlist');

  /// Tooltip of the heart on a mug that is on the wishlist.
  static String get wishRemove => _t('wishRemove', 'Take off my wishlist');

  /// Spoken for the heart in a list row: [wishAdd] with the mug's name.
  static String wishAddFor(String name) =>
      _f('wishAddFor', 'Put {name} on my wishlist', {'name': name});

  /// Spoken for the filled heart in a list row.
  static String wishRemoveFor(String name) =>
      _f('wishRemoveFor', 'Take {name} off my wishlist', {'name': name});

  // Mug detail: marks, value and copies.

  /// Who took the catalog picture. The pictures are cut out, and CC BY asks
  /// that a change is named.
  static String photoCreditName(String name) => _f(
    'photoCreditName',
    'Photo: {name}. Background removed.',
    {'name': name},
  );
  static String get photoCreditNobody =>
      _t('photoCreditNobody', 'Photo: a collector. Background removed.');

  /// Fact label of the rough value from the catalog.
  static String get detailGuide => _t('detailGuide', 'Rough value');

  /// A rough value range, both ends already formatted as money.
  static String guideRange(String low, String high) =>
      _f('guideRange', '{low} to {high}', {'low': low, 'high': high});

  /// Under the facts when the rough value is shown.
  static String get guideNote =>
      _t('guideNote', 'A rough guide, not a valuation.');

  /// Label of the note field on the mug detail screen.
  static String get detailNote => _t('detailNote', 'My note');

  /// Hint inside the empty note field.
  static String get noteHint =>
      _t('noteHint', 'Where you found it, who gave it to you');

  /// Fact label of the day a mug was marked.
  static String get detailAdded => _t('detailAdded', 'Date added');

  /// What a screen reader says for a mug on the shelf: the name and that it
  /// is owned.
  static String shelfMugOwned(String name) =>
      _f('shelfMugOwned', '{name}, owned', {'name': name});

  /// The same for a mug with extra copies; [copies] is the number in all.
  static String shelfMugOwnedCopies(String name, int copies) => _f(
    'shelfMugOwnedCopies',
    '{name}, owned, {copies} copies',
    {'name': name, 'copies': '$copies'},
  );

  /// Value when only the year is known: "Since 2015".
  static String ownedSinceYear(int year) =>
      _f('ownedSinceYear', 'Since {year}', {'year': year});

  /// Value when the user does not know when they got the mug.
  static String get ownedDateUnknown =>
      _t('ownedDateUnknown', 'Date not known');

  /// Button next to the owned date.
  static String get ownedChange => _t('ownedChange', 'Change date');

  /// Title of the sheet where the owned date is edited.
  static String get ownedSheetTitle =>
      _t('ownedSheetTitle', 'When did you get this mug?');

  /// Sheet choice: an exact day.
  static String get ownedExact => _t('ownedExact', 'Exact date');

  /// Sheet choice: only a year.
  static String get ownedYearOnly => _t('ownedYearOnly', 'Only the year');

  /// Sheet choice: no date at all.
  static String get ownedUnknown => _t('ownedUnknown', 'I do not know');

  /// Button in the sheet that opens the calendar.
  static String get ownedPickDay => _t('ownedPickDay', 'Choose a day');

  /// Label of the year list in the sheet (screen readers).
  static String get ownedYearList => _t('ownedYearList', 'Year');

  /// Save button of the sheet.
  static String get ownedSave => _t('ownedSave', 'Save');

  /// Sort pill and state: by the date the user got the mug.
  static String get sortOwned => _t('sortOwned', 'Owned');
  static String get sortOwnedState =>
      _t('sortOwnedState', 'Longest owned first');

  /// Tooltip of the plus button of the copies stepper.
  static String get moreCopies => _t('moreCopies', 'More copies');

  /// Tooltip of the minus button of the copies stepper.
  static String get fewerCopies => _t('fewerCopies', 'Fewer copies');

  /// Sticky note when a mug is marked owned.
  static String get toastOwned => _t('toastOwned', 'On the shelf!');

  /// The back of the title sign, shown for a moment after five taps on it.
  static String get signBack => _t('signBack', 'Back soon, gone for coffee');

  /// The "On this day" slip: one mug came to the shelf [years] years ago today
  /// ([years] is 1 or more; [mug] is its name).
  static String anniversaryMug(int years, String mug) => years == 1
      ? _f('anniversaryMugOne', 'A year ago today, {mug} joined your shelf.', {
          'mug': mug,
        })
      : _f(
          'anniversaryMugMany',
          '{years} years ago today, {mug} joined your shelf.',
          {'years': years, 'mug': mug},
        );

  /// The "On this day" slip when [count] mugs (2 or more) came that day.
  static String anniversaryGroup(int years, int count) => years == 1
      ? _f(
          'anniversaryGroupOne',
          'A year ago today, {count} mugs joined your shelf.',
          {'count': count},
        )
      : _f(
          'anniversaryGroupMany',
          '{years} years ago today, {count} mugs joined your shelf.',
          {'years': years, 'count': count},
        );

  /// The red rubber stamp on the "Owned" slip at a round number of mugs.
  static String stampNumber(int n) => _f('stampNumber', 'No. {n}', {'n': n});

  /// Title of the bookplate under the page.
  static String get bookplateTitle => _t('bookplateTitle', 'Ex libris');

  /// The bookplate's line: how many mugs are on the shelf.
  static String bookplateMugs(int n) => n == 1
      ? _t('bookplateMugsOne', '1 mug, kept with care.')
      : _f('bookplateMugsMany', '{n} mugs, kept with care.', {'n': n});

  /// The last page of a long shelf: the end mark.
  static String get colophonFin => _t('colophonFin', 'Fin.');

  /// The last page of a long shelf: what it says.
  static String get colophonEnd =>
      _t('colophonEnd', 'That is every mug on your shelf.');

  /// The last page of a long shelf: the small print of the book.
  static String get colophonPrint => _t(
    'colophonPrint',
    'Set in Patrick Hand and Nunito. Drawn in pencil, printed on your phone.',
  );

  /// The slip shown once when the app is opened between 1 and 5 at night.
  static String get lateNight =>
      _t('lateNight', 'It is late. The mugs will keep.');

  /// The slip after the user picked a bigger text and button size.
  static String get answerBigText => _t('answerBigText', 'Ah. Much better.');

  /// The slip after the user chose reduced motion.
  static String get answerStill => _t('answerStill', 'We will sit still.');

  /// Last page of a long shelf: the line over the sponsors' names.
  static String get sponsorsThanksLine =>
      _t('sponsorsThanksLine', 'With thanks to our sponsors');

  /// Last page of a long shelf, when there are no sponsors yet.
  static String get sponsorsNameHere =>
      _t('sponsorsNameHere', 'Your name could be here.');

  /// Under [sponsorsNameHere]: opens the sponsors page.
  static String get sponsorsNameHereMore =>
      _t('sponsorsNameHereMore', 'Read about sponsoring.');

  /// Sticky note when a mug is put on the wishlist.
  static String get toastWishlist =>
      _t('toastWishlist', 'Added to your wishlist.');

  /// The question before a removal that loses something of the user's own.
  static String get removeAskOwned =>
      _t('removeAskOwned', 'Remove it from your shelf?');

  static String get removeAskWishlist =>
      _t('removeAskWishlist', 'Take it off your wishlist?');

  /// Above the list of what a removal loses.
  static String get removeLoses => _t('removeLoses', 'This is lost:');

  static String get removeLosesNote => _t('removeLosesNote', 'Your note');

  static String get removeLosesPhoto => _t('removeLosesPhoto', 'Your photo');

  static String removeLosesCount(int count) =>
      _f('removeLosesCount', 'How many you have: {count}', {'count': '$count'});

  static String get removeLosesValue =>
      _t('removeLosesValue', 'The value you typed');

  /// Sticky note when an owned mug was taken off the shelf.
  static String get toastRemovedOwned =>
      _t('toastRemovedOwned', 'Taken off your shelf.');

  /// Sticky note when a mug was taken off the wishlist.
  static String get toastRemovedWishlist =>
      _t('toastRemovedWishlist', 'Taken off your wishlist.');

  /// The button on a sticky note that puts a removed mug back.
  static String get undo => _t('undo', 'Undo');

  /// The slip whose one Undo takes back several changes (2 or more).
  static String undoChanges(int count) => _f(
    'undoChanges',
    'Undo takes back {count} changes.',
    {'count': '$count'},
  );

  // The mug page in words.

  /// The state of a mug that is not owned, on its page.
  static String get notHaveMug => _t('notHaveMug', 'You do not have this mug.');

  /// The state of an owned mug, after a tick.
  static String get haveMug => _t('haveMug', 'You have this mug');

  /// The button that puts the mug on the shelf.
  static String get iHaveMug => _t('iHaveMug', 'I have this mug');

  /// Under [notHaveMug] for a mug on the wishlist.
  static String get onWishlist => _t('onWishlist', 'It is on your wishlist.');

  /// Button on the mug page.
  static String get wishPut => _t('wishPut', 'Put on my wishlist');

  /// Button on the mug page.
  static String get wishTake => _t('wishTake', 'Take off my wishlist');

  /// In the mug page, after [menuRemoveOwned].
  static String get removedHere =>
      _t('removedHere', 'Removed from your shelf.');

  /// In the mug page, after [wishTake].
  static String get removedWishHere =>
      _t('removedWishHere', 'Removed from your wishlist.');

  /// What a screen reader hears for [removedHere] or [removedWishHere]
  /// ([removed]).
  static String removedSpoken(String removed) => _f(
    'removedSpoken',
    '{removed} You can undo this until you leave this page.',
    {'removed': removed},
  );

  /// Under [removedHere] and [removedWishHere].
  static String get undoUntilLeave =>
      _t('undoUntilLeave', 'You can undo this until you leave this page.');

  /// The stepper of all the copies of an owned mug.
  static String get howMany => _t('howMany', 'How many');

  /// Under [howMany].
  static String get howManyHint => _t('howManyHint', 'In total');

  /// Label of the value the user types.
  static String get worth => _t('worth', 'Worth');

  /// Label of the date a mug came into the user's hands.
  static String get ownedWhen => _t('ownedWhen', 'When you got it');

  /// Note with Undo after an owned mug went to the wishlist.
  static String get movedToWishlist =>
      _t('movedToWishlist', 'Moved to your wishlist.');

  /// Under [worth]: whose value it is.
  static String get forOneMug => _t('forOneMug', 'For one mug');

  /// The hint of the value field for a screen reader, with the currency.
  static String worthHint(String currencyCode) =>
      _f('worthHint', 'For one mug, in {currency}', {'currency': currencyCode});

  // Guided capture.

  /// Short reason under the capture screen while the camera starts (and the
  /// phone may ask for permission).
  static String get captureOpening => _t(
    'captureOpening',
    'Starting the camera. The photo stays on your phone.',
  );

  /// Hint under the mug outline on the capture screen.
  static String get captureHint =>
      _t('captureHint', 'Point the print at the camera, handle to the right.');

  /// A zoom button on the capture screen: "1x", "2x".
  static String zoomTimes(double times) {
    final n = times.toStringAsFixed(1).replaceFirst('.0', '');
    return _f('zoomTimes', '{times}x', {
      'times': L10n.language == 'en' ? n : n.replaceFirst('.', ','),
    });
  }

  /// What a screen reader says for a zoom button, with [zoomTimes].
  static String zoomSpoken(String times) =>
      _f('zoomSpoken', 'Zoom {times}', {'times': times});

  /// Label of the round shutter button.
  static String get captureShutter => _t('captureShutter', 'Take photo');

  /// Label of the close button on the capture screen.
  static String get captureClose => _t('captureClose', 'Close');

  /// The user said no to the camera permission.
  static String get capturePermissionDenied => _t(
    'capturePermissionDenied',
    'The camera is switched off for this app. Turn it on in the phone settings to take a photo.',
  );

  /// The button on the camera-off page.
  static String get captureOpenSettings =>
      _t('captureOpenSettings', 'Open phone settings');

  /// The phone has no usable camera.
  static String get captureNoCamera =>
      _t('captureNoCamera', 'This phone has no camera we can use.');

  /// The camera failed to start or to take the picture.
  static String get captureError => _t(
    'captureError',
    'The camera did not work. Close this page and try again.',
  );

  // My photo of a mug.

  /// Button on the detail screen of an owned mug that has no photo yet.
  static String get photoAdd => _t('photoAdd', 'Add my photo');

  /// Button on the detail screen of a mug that already has a photo.
  static String get photoReplace => _t('photoReplace', 'Retake my photo');

  /// Button on the detail screen that deletes the photo.
  static String get photoRemove => _t('photoRemove', 'Remove my photo');

  /// Title of the confirm dialog for removing the photo.
  static String get photoRemoveTitle =>
      _t('photoRemoveTitle', 'Remove your photo?');

  /// Text of the confirm dialog for removing the photo.
  static String get photoRemoveBody => _t(
    'photoRemoveBody',
    'The photo is deleted from this phone. The catalog picture comes back.',
  );

  /// [photoRemoveBody] in a build with no catalog pictures.
  static String get photoRemoveBodyAlone =>
      _t('photoRemoveBodyAlone', 'The photo is deleted from this phone.');

  /// Button on the page of a mug with the user's own photo.
  static String get photoShare => _t('photoShare', 'Share my photo');

  /// Under the buttons when the picture could not be shared.
  static String get photoShareFailed => _t(
    'photoShareFailed',
    'The photo could not be shared. Check that the phone has free space, then try again.',
  );

  /// Confirm button of the remove dialog.
  static String get photoRemoveConfirm => _t('photoRemoveConfirm', 'Remove');

  /// Cancel button of the remove dialog.
  static String get photoCancel => _t('photoCancel', 'Cancel');

  /// Title of the my photo screen.
  static String get photoTitle => _t('photoTitle', 'My photo');

  /// Shown while the mug is cut out and the picture is made.
  static String get photoWorking =>
      _t('photoWorking', 'Making your picture. One moment.');

  /// Saves the previewed picture.
  static String get photoKeep => _t('photoKeep', 'Keep');

  /// Throws the picture away and opens the camera again.
  static String get photoRetake => _t('photoRetake', 'Retake');

  /// Question on Back from a picture that is not saved yet.
  static String get photoLeaveTitle =>
      _t('photoLeaveTitle', 'Keep this photo?');

  /// The answer that leaves and saves nothing.
  static String get photoLeave => _t('photoLeave', 'Leave without it');

  /// Saves the photo without a cutout, cropped to a square.
  static String get photoUseAsIs =>
      _t('photoUseAsIs', 'Use the photo as it is');

  /// This phone cannot cut a mug out of a picture.
  static String get photoNoCutout => _t(
    'photoNoCutout',
    'This phone cannot cut the mug out of the picture. You can use the photo as it is.',
  );

  /// Google Play is still fetching what cuts the mug out (my photo).
  static String get photoGettingReady => _t(
    'photoGettingReady',
    'Google Play is fetching a part of the camera. This needs internet. Meanwhile you can use the photo as it is.',
  );

  /// The cutout took too long (the model may still be downloading).
  static String get photoCutoutSlow => _t(
    'photoCutoutSlow',
    'The cutout is taking too long. Check your connection (Wi-Fi works best), then retake the photo, or use it as it is.',
  );

  /// The camera would not start the live view; the shutter and Gallery stay.
  static String get scanLiveFailed => _t(
    'scanLiveFailed',
    'The live view could not start. Tap "Take photo" or "Gallery".',
  );

  /// The live scan failed several times in a row (its data cannot be read).
  static String get scanLiveBroken => _t(
    'scanLiveBroken',
    'The camera cannot recognise mugs right now. Close the app and open it again, or add the mug with Find by name.',
  );

  /// The cutout failed on this photo.
  static String get photoCutoutFailed => _t(
    'photoCutoutFailed',
    'The mug could not be cut out of this photo. Retake it, or use it as it is.',
  );

  /// The cutout found no single clear mug (too small, too big or in pieces).
  static String get photoRefused => _t(
    'photoRefused',
    'We could not see one clear mug. Try a plain, darker background away from windows, or use the photo as it is.',
  );

  /// The finished picture could not be saved.
  static String get photoFailed =>
      _t('photoFailed', 'The photo could not be saved. Please try again.');

  /// The photo file could not be read.
  static String get photoUnreadable => _t(
    'photoUnreadable',
    'The photo could not be read. Please take it again.',
  );

  /// Label of the picture preview, for a screen reader.
  static String get photoPreviewLabel =>
      _t('photoPreviewLabel', 'Preview of your photo');

  // Quick scan.

  /// The ghost mug at the end of the shelf: the word under it, and what a
  /// screen reader says.
  static String get addLabel => _t('addLabel', 'Add a mug');

  /// Title of the choice that opens from the ghost mug on the shelf.
  static String get addChoiceTitle => _t('addChoiceTitle', 'Add a mug');

  /// The Add choice: scan with the camera. Title of the first big button.
  static String get addCameraTitle =>
      _t('addCameraTitle', 'Show a mug to the camera');

  /// The Add choice: the line under [addCameraTitle].
  static String get addCameraLine => _t('addCameraLine', 'Point at your mug.');

  /// The Add choice: pick from the catalog list. Title of the second button.
  static String get addListTitle => _t('addListTitle', 'Find by name');

  /// The Add choice: the line under [addListTitle].
  static String get addListLine =>
      _t('addListLine', 'Type a name or year to find it.');

  /// Pill on the scan screen while the outline is empty.
  static String get scanHint => _t('scanHint', 'Fit a mug in the outline');

  /// The same on a phone that cannot cut the mug out: what is beside the mug
  /// is looked at too, so the mug should take all the room.
  static String get scanHintFill =>
      _t('scanHintFill', 'Hold the mug so it fills the outline');

  /// Button on the scan screen that scans a photo from the gallery.
  static String get scanGallery => _t('scanGallery', 'Gallery');

  /// The same, on the screen for a camera that is refused or broken.
  static String get scanChoosePhoto => _t('scanChoosePhoto', 'Choose a photo');

  /// Button that ends the scan session and shows what was added.
  static String get scanDone => _t('scanDone', 'Done');

  /// Shown while a scan is cut out and looked up.
  static String get scanLooking =>
      _t('scanLooking', 'Looking for your mug. One moment.');

  /// The running count on the scan screen: how many mugs this session added.
  static String scanCount(int n) => _f('scanCount', '{n} added', {'n': n});

  /// The chip after a mug was added by a scan; the button next to it is Undo.
  static String scanAdded(String name) =>
      _f('scanAdded', 'Added {name}', {'name': name});

  /// The chip after one more copy of an owned mug was added.
  static String scanCopyAdded(String name) =>
      _f('scanCopyAdded', 'Added another {name}', {'name': name});

  /// Title of the list of likely mugs, when the scan is not sure.
  static String get scanWhich => _t('scanWhich', 'Which mug is this?');

  /// Closes the list of likely mugs without adding any.
  static String get scanNone => _t('scanNone', 'None of these');

  /// The scan found no mug in the catalog that looks like the photo.
  static String get scanNoMatch => _t(
    'scanNoMatch',
    'We could not tell which mug this is. Try again, or use a photo.',
  );

  /// The cutout found no single clear mug.
  static String get scanRefused => _t(
    'scanRefused',
    'We could not see one clear mug. Try a plain, darker background away from windows.',
  );

  /// The cutout took too long.
  static String get scanSlow => _t(
    'scanSlow',
    'The cutout is taking too long. Check your connection (Wi-Fi works best), then try again.',
  );

  /// Google Play is still fetching what cuts the mug out (the camera).
  static String get scanGettingReady => _t(
    'scanGettingReady',
    'Google Play is fetching a part of the camera. This needs internet. Meanwhile, find the mug by name.',
  );

  /// The cutout failed on this photo.
  /// After about two minutes of getting ready, on My photo.
  static String get photoStillNotReady => _t(
    'photoStillNotReady',
    'The camera is still not ready. You can use the photo as it is.',
  );

  /// A gallery photo was picked while the camera was getting ready.
  static String get scanPhotoWaits => _t(
    'scanPhotoWaits',
    'Google Play is fetching a part of the camera. This needs internet. Then we look at your photo.',
  );

  /// The gallery could not be opened from the scan screen.
  static String get scanGalleryFailed =>
      _t('scanGalleryFailed', 'The gallery could not be opened.');

  /// While a chosen photo comes from a cloud folder, and when it did not.
  static String get fetchingPhoto =>
      _t('fetchingPhoto', 'Fetching the photo...');
  static String get photoStalled => _t(
    'photoStalled',
    'The photo did not arrive. Check the internet and try again.',
  );

  static String get scanCutoutFailed => _t(
    'scanCutoutFailed',
    'The mug could not be cut out of this photo. Try again.',
  );

  /// Title of the question when a scanned mug is already owned.
  static String scanHaveTitle(String name) =>
      _f('scanHaveTitle', 'You already have {name}', {'name': name});

  /// The question when a scanned mug is already owned.
  static String get scanHaveBody => _t('scanHaveBody', 'Add another copy?');

  /// Confirm button of that question.
  static String get scanHaveYes => _t('scanHaveYes', 'Add a copy');

  /// Cancel button of that question.
  static String get scanHaveNo => _t('scanHaveNo', 'No');

  /// A scanned mug is owned and already has the most copies the app counts.
  static String scanCopyLimit(String name) => _f(
    'scanCopyLimit',
    'You already have the most copies of {name} the app can count.',
    {'name': name},
  );

  /// Under a mug on the summary page: this add was one more of a mug the user
  /// already owned.
  static String get scanSummaryCopy => _t('scanSummaryCopy', 'Extra copy');

  /// Title of the page that lists what a scan session added.
  static String get scanSummaryTitle => _t('scanSummaryTitle', 'Added mugs');

  /// Button on that page that goes back to the shelf.
  static String get scanSummaryClose =>
      _t('scanSummaryClose', 'Back to My mugs');

  /// Pill on the scan screen when the picture moves or is blurry.
  static String get scanHold => _t('scanHold', 'Hold still');

  /// Pill on the scan screen while a mug in the outline is looked up.
  static String get scanSearching => _t('scanSearching', 'Looking...');

  /// Pill on the scan screen after a mug was dealt with, while it is still in the outline.
  static String get scanNext => _t('scanNext', 'Show the next mug');

  /// Tick box over the list of likely mugs: a tap then adds the mug with the
  /// user's own picture instead of the catalog one.
  static String get scanOwnPhoto => _t('scanOwnPhoto', 'Add with my own photo');

  /// The catalog's rough price of a scanned mug, under its name. [price] is
  /// text such as "€30 to €40".
  static String scanPrice(String price) =>
      _f('scanPrice', 'Rough price: {price}', {'price': price});

  /// Heading of the live strip of likely mugs on the scan screen.
  static String get scanMaybe => _t('scanMaybe', 'Maybe one of these?');

  /// Button on that strip that opens the list of the five likeliest mugs.
  static String get scanMore => _t('scanMore', 'More');
  static String get scanAgain => _t('scanAgain', 'Show it again');

  /// Button on that strip that opens a search of the whole catalog by name.
  static String get scanSearch => _t('scanSearch', 'Search');

  /// Heading of the scan screen's search of the catalog.
  static String get scanSearchTitle => _t('scanSearchTitle', 'Find the mug');

  /// Shown in that search when no mug name has the text.
  static String get scanSearchEmpty =>
      _t('scanSearchEmpty', 'No mug by that name');

  /// The mug was added, but the user's own photo could not be made or saved.
  static String get scanOwnPhotoFailed => _t(
    'scanOwnPhotoFailed',
    'Added with the catalog picture: your photo could not be saved.',
  );

  /// [scanOwnPhotoFailed] in a build with no catalog pictures.
  static String get scanOwnPhotoFailedNoPicture => _t(
    'scanOwnPhotoFailedNoPicture',
    'Added without a photo: your photo could not be saved.',
  );

  /// A day, as in "8 Dec 2026". The order and the month names are the
  /// language's own: `dateFormat` has `{day}`, `{month}` (the short name),
  /// `{monthNumber}` and `{year}`.
  static String date(DateTime day) => _f('dateFormat', '{day} {month} {year}', {
    'day': day.day,
    'month': _months[day.month - 1],
    'monthNumber': day.month,
    'year': day.year,
  });

  /// A day and the time of day: `22 Dec 2026 at 10:04`.
  static String dateAndTime(DateTime at) =>
      _f('dateTimeFormat', '{date} at {hour}:{minute}', {
        'date': date(at),
        'hour': at.hour.toString().padLeft(2, '0'),
        'minute': at.minute.toString().padLeft(2, '0'),
      });

  /// The twelve short month names, January first, joined by commas.
  static List<String> get _months => _t(
    'monthsShort',
    'Jan,Feb,Mar,Apr,May,Jun,Jul,Aug,Sep,Oct,Nov,Dec',
  ).split(',');
  // Plain words: page names, keeping the mugs safe, the new phone, Settings.

  static String get safeTitle => _t('safeTitle', 'Keep my mugs safe');

  static String get onlyOnPhone =>
      _t('onlyOnPhone', 'Your mugs are only on this phone.');

  static String get lastCopyNever => _t('lastCopyNever', 'No copy yet.');

  static String lastCopyOn(DateTime day) =>
      _f('lastCopyOn', 'Last copy: {date}.', {'date': date(day)});

  static String get changesSinceCopy =>
      _t('changesSinceCopy', 'Changes made since then are only on this phone.');

  /// The button that saves a copy as a file on the phone.
  static String get copyOnPhone => _t('copyOnPhone', 'Save on this phone');

  static String get copyMade =>
      _t('copyMade', 'The copy was made. Check that you can find it.');

  static String get copyNotSent =>
      _t('copyNotSent', 'No copy was saved. Try again and choose a place.');

  static String get copyFolderNow =>
      _t('copyFolderNow', 'Copy to the folder now');

  static String get newPhoneSend => _t('newPhoneSend', 'Send my mugs');

  static String get newPhoneGet => _t('newPhoneGet', 'Get my mugs back');

  static String get newPhoneKeep => _t(
    'newPhoneKeep',
    'Keep the old phone until you see your mugs on the new one.',
  );

  static String get picturesPageTitle =>
      _t('picturesPageTitle', 'Pictures and camera');

  static String get picturesPageState =>
      _t('picturesPageState', 'New mugs, pictures, scenes and the camera');

  /// [picturesPageTitle] and [picturesPageState] in a build with no catalog
  /// pictures.
  static String get scenesPageTitle =>
      _t('scenesPageTitle', 'Scenes and camera');

  static String get scenesPageState =>
      _t('scenesPageState', 'New mugs, scenes and the camera');

  static String get lookState =>
      _t('lookState', 'Scenery, light or dark, lines and letters');

  /// The Settings line and page of the order, the money and the first page.
  static String get orderTitle => _t('orderTitle', 'Order and money');

  static String get myMugsState =>
      _t('myMugsState', 'Sorting, currency and first page');

  // Find a mug, and the buttons that lead there.
  static String get findMug => _t('findMug', 'Find a mug');
  static String get findHint => _t('findHint', 'Name or year');
  static String get findClear => _t('findClear', 'Clear');
  static String get youHaveIt => _t('youHaveIt', 'You have it');
  static String youHaveCount(int n) =>
      _f('youHaveCount', 'You have it: {n}', {'n': n});
  static String get youDoNotHaveIt =>
      _t('youDoNotHaveIt', 'You do not have it');
  static String get onYourWishlist =>
      _t('onYourWishlist', 'It is on your wishlist');
  static String get iHaveIt => _t('iHaveIt', 'I have it');
  static String get iWantIt => _t('iWantIt', 'I want it');
  static String iHaveItFor(String name) =>
      _f('iHaveItFor', 'I have it, {name}', {'name': name});
  static String iWantItFor(String name) =>
      _f('iWantItFor', 'I want it, {name}', {'name': name});
  static String undoFor(String name) =>
      _f('undoFor', 'Undo, {name}', {'name': name});
  static String get noSuchMug => _t('noSuchMug', 'No mug found.');
  static String get tryShorter =>
      _t('tryShorter', 'Try one word, or fewer letters.');
  static String get closeNames => _t('closeNames', 'These are close:');
  static String get addWithCamera => _t('addWithCamera', 'Add with the camera');
  static String seeAllMugs(int n) =>
      _f('seeAllMugs', 'See all {n} mugs', {'n': n});
  static String get showOnly => _t('showOnly', 'Show only...');
  static String showOnlyChosen(String chosen) =>
      _f('showOnlyChosen', 'Show only: {chosen}', {'chosen': chosen});
  static String get showOnlyDone => _t('showOnlyDone', 'Done');
  static String get showAll => _t('showAll', 'Show all');

  // First start: the add choice, the empty shelf and the camera's download.

  /// Heading of the empty shelf.
  static String get addFirstTitle => _t('addFirstTitle', 'Add your first mug');

  /// The Add choice: the line under the camera before its download.
  static String addCameraNeeds(String size) => _f(
    'addCameraNeeds',
    'The camera must learn the mugs first ({size}).',
    {'size': size},
  );

  /// A download size in whole megabytes.
  static String megabytes(int bytes) =>
      _f('megabytes', '{mb} MB', {'mb': (bytes / 1000000).ceil()});

  /// Sign of the page that gets what the camera needs.
  static String get scanSign => _t('scanSign', 'Camera');

  static String get scanGetTitle =>
      _t('scanGetTitle', 'The camera must learn the mugs first');

  static String scanGetBody(String size) => _f(
    'scanGetBody',
    'About {size}, downloaded once. After that the camera knows your mugs.',
    {'size': size},
  );

  static String get scanGet => _t('scanGet', 'Download now');

  static String scanGetting(int percent) =>
      _f('scanGetting', 'Downloading: {percent}%', {'percent': percent});

  static String get scanGettingNoSize => _t('scanGettingNoSize', 'Downloading');

  static String get scanStayNote =>
      _t('scanStayNote', 'Stay on this page and the camera opens by itself.');

  static String get scanOffline =>
      _t('scanOffline', 'No internet. Check your connection, then try again.');

  static String get scanNoSpace =>
      _t('scanNoSpace', 'The phone is full. Make some room, then try again.');

  static String get scanFailed =>
      _t('scanFailed', 'That did not work. Try again in a while.');

  static String get scanRetry => _t('scanRetry', 'Try again');

  static String get scanReady => _t('scanReady', 'The camera is ready.');

  static String get scanOpen => _t('scanOpen', 'Open the camera');

  static String get picturesOfferTitle =>
      _t('picturesOfferTitle', 'Mug pictures too?');

  static String picturesOfferBody(String size, String total) => _f(
    'picturesOfferBody',
    'They are {size}. With the camera it is {total} in all.',
    {'size': size, 'total': total},
  );

  static String get downloadStop => _t('downloadStop', 'Stop the download');

  static String get downloadMeanwhile =>
      _t('downloadMeanwhile', 'You can use the app meanwhile.');

  static String get picturesHere =>
      _t('picturesHere', 'The pictures are on your phone.');

  /// The offer on My mugs, while the mugs are drawings.
  static String get picturesOffer => _t(
    'picturesOffer',
    'The mugs are drawings. Do you want pictures of them?',
  );

  static String get picturesNoThanks => _t('picturesNoThanks', 'No thanks');

  /// The question asked once, under "Mug pictures too?".
  static String get picturesAskBody => _t(
    'picturesAskBody',
    'The mugs are drawings. With pictures you see which one is which.',
  );

  static String get picturesNotNow => _t('picturesNotNow', 'Not now');

  static String get picturesWhy =>
      _t('picturesWhy', 'See your mugs as they are, not as drawings.');

  static String get picturesNew =>
      _t('picturesNew', 'There are new mug pictures.');

  // The number and its unit never part at the end of a line.
  static Map<String, Object> _unbroken(String size) => {
    'size': size.replaceAll(' ', '\u00a0'),
  };

  static String picturesGet(String size) =>
      _f('picturesGet', 'Get the mug pictures, {size}', _unbroken(size));

  /// Where the words over the button have said that they are of mugs.
  static String picturesGetShort(String size) =>
      _f('picturesGetShort', 'Get the pictures, {size}', _unbroken(size));

  static String get picturesGetNoSize =>
      _t('picturesGetNoSize', 'Get the mug pictures');

  static String picturesGetNew(String size) =>
      _f('picturesGetNew', 'Get the new pictures, {size}', _unbroken(size));

  static String get picturesGetNewNoSize =>
      _t('picturesGetNewNoSize', 'Get the new pictures');

  static String get scenesWhy =>
      _t('scenesWhy', 'More free drawings behind the pages.');

  static String get scenesNew => _t('scenesNew', 'There are new scenes.');

  static String scenesGet(String size) =>
      _f('scenesGet', 'Get more scenes, {size}', _unbroken(size));

  static String get scenesGetNoSize => _t('scenesGetNoSize', 'Get more scenes');

  static String scenesGetNew(String size) =>
      _f('scenesGetNew', 'Get the new scenes, {size}', _unbroken(size));

  static String get scenesGetNewNoSize =>
      _t('scenesGetNewNoSize', 'Get the new scenes');

  static String get cameraWhy =>
      _t('cameraWhy', 'Needed before the camera can know your mugs.');

  static String get cameraNew =>
      _t('cameraNew', 'There is an update for the camera.');

  static String cameraGet(String size) =>
      _f('cameraGet', 'Get what the camera needs, {size}', _unbroken(size));

  static String get cameraGetNoSize =>
      _t('cameraGetNoSize', 'Get what the camera needs');

  static String cameraGetNew(String size) =>
      _f('cameraGetNew', 'Get the update, {size}', _unbroken(size));

  static String get cameraGetNewNoSize =>
      _t('cameraGetNewNoSize', 'Get the update');

  /// Asked before a download on a connection that may cost money.
  static String get meteredTitle => _t('meteredTitle', 'Download now?');

  static String meteredAsk(String size) => _f(
    'meteredAsk',
    'Your phone says this connection may cost money. The download is {size}.',
    _unbroken(size),
  );

  static String get meteredAskNoSize =>
      _t('meteredAskNoSize', 'Your phone says this connection may cost money.');

  static String get meteredYes => _t('meteredYes', 'Yes, download');

  static String get meteredNo => _t('meteredNo', 'No, not now');

  static String get roomTitle => _t('roomTitle', 'Make room on the phone');

  static String get roomState =>
      _t('roomState', 'Remove pictures, scenes or what the camera needs');

  static String get roomStateNoPictures =>
      _t('roomStateNoPictures', 'Remove scenes or what the camera needs');

  static String get roomEmpty => _t('roomEmpty', 'There is nothing to remove.');

  static String get roomBack => _t('roomBack', 'Go back');

  static String get picturesRemove =>
      _t('picturesRemove', 'Remove the pictures');

  static String get scenesRemove => _t('scenesRemove', 'Remove the scenes');

  static String get cameraRemove =>
      _t('cameraRemove', 'Remove what the camera needs');
}
