import '../../../models/app_settings.dart';
import '../../../models/collection_entry.dart';
import '../../../models/mug.dart';

/// Rough rates from EUR, the catalog currency. They are fixed on purpose. A
/// value typed by the user keeps the currency it was typed in (owner decision,
/// 2026-12-08, Q11); these rates only convert it for the Overview total and
/// for the catalog's rough guide.
const Map<DisplayCurrency, double> eurRates = {
  DisplayCurrency.eur: 1,
  DisplayCurrency.nok: 11.6,
  DisplayCurrency.sek: 11.2,
};

/// The rate from EUR to the currency with ISO [code], or null if the app has
/// no rate for it (a code a newer app version wrote).
double? eurRateOf(String code) {
  for (final c in DisplayCurrency.values) {
    if (c.code == code) return eurRates[c];
  }
  return null;
}

/// [amount] in the currency [from] converted to EUR at the fixed rates, or
/// null if there is no rate for [from].
num? toEur(num amount, String from) {
  final rate = eurRateOf(from);
  return rate == null ? null : amount / rate;
}

/// The currency of the catalog's `value_hint`. Hints in another currency are
/// ignored.
const String catalogCurrency = 'EUR';

/// How far one series has come: [owned] of [total] catalog mugs.
class SeriesProgress {
  const SeriesProgress({
    required this.name,
    required this.owned,
    required this.total,
  });

  final String name;
  final int owned;
  final int total;

  /// Between 0 and 1.
  double get fraction => total == 0 ? 0 : owned / total;

  @override
  bool operator ==(Object other) =>
      other is SeriesProgress &&
      other.name == name &&
      other.owned == owned &&
      other.total == total;

  @override
  int get hashCode => Object.hash(name, owned, total);

  @override
  String toString() => 'SeriesProgress($name, $owned of $total)';
}

/// The numbers of the Overview screen.
class OverviewStats {
  const OverviewStats({
    this.owned = 0,
    this.copies = 0,
    this.wishlist = 0,
    this.total = 0,
    this.fromGuide = 0,
    this.noValue = 0,
    this.catalog = 0,
    this.notOwned = 0,
    this.series = const [],
  });

  /// Owned mugs (not copies), also those that are not in the catalog.
  final int owned;

  /// Copies of the owned mugs: each mug once plus its extra copies.
  final int copies;

  /// Mugs on the wishlist.
  final int wishlist;

  /// Rough total value in the display currency, not rounded.
  final num total;

  /// Owned mugs whose value came from the catalog range, not from the user.
  final int fromGuide;

  /// Owned mugs with no value at all. They add 0 to [total].
  final int noValue;

  /// Mugs in the catalog.
  final int catalog;

  /// Catalog mugs the user does not own (a wishlist mug is not owned).
  final int notOwned;

  /// One entry per catalog series, by name. Mugs with no series are left out.
  final List<SeriesProgress> series;
}

/// Counts the collection against the catalog (`docs/SPEC.md`, section 6).
///
/// The value of one copy is the user's `value` (in the currency it was typed
/// in, converted at [eurRates]), else the middle of the catalog `value_hint`
/// (EUR hints only), else nothing. A user value in a currency with no rate
/// counts as no own value. [total] is shown in [currency]. Wishlist entries
/// add nothing, whatever value they keep. Entries for ids that are not in
/// [mugs] still count as owned or wishlist, with their own value only.
OverviewStats computeOverviewStats({
  required List<Mug> mugs,
  required Map<String, CollectionEntry> entries,
  DisplayCurrency currency = DisplayCurrency.eur,
}) {
  final byId = {for (final mug in mugs) mug.id: mug};
  var owned = 0;
  var copies = 0;
  var wishlist = 0;
  var ownedInCatalog = 0;
  var fromGuide = 0;
  var noValue = 0;
  num totalEur = 0;
  final seriesTotal = <String, int>{};
  final seriesOwned = <String, int>{};
  for (final mug in mugs) {
    final name = mug.series;
    if (name != null) seriesTotal[name] = (seriesTotal[name] ?? 0) + 1;
  }

  for (final MapEntry(key: id, value: entry) in entries.entries) {
    if (entry.mark == Mark.wishlist) {
      wishlist += 1;
      continue;
    }
    final mug = byId[id];
    owned += 1;
    copies += entry.copies;
    if (mug != null) {
      ownedInCatalog += 1;
      final name = mug.series;
      if (name != null) seriesOwned[name] = (seriesOwned[name] ?? 0) + 1;
    }
    final own = entry.value;
    final ownEur = own == null ? null : toEur(own, entry.currency);
    final num? perCopy;
    if (ownEur != null) {
      perCopy = ownEur;
    } else {
      perCopy = mug == null ? null : _guideMiddle(mug.valueHint);
      if (perCopy != null) fromGuide += 1;
    }
    if (perCopy == null) {
      noValue += 1;
    } else {
      totalEur += perCopy * entry.copies;
    }
  }

  final names = seriesTotal.keys.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return OverviewStats(
    owned: owned,
    copies: copies,
    wishlist: wishlist,
    total: totalEur * (eurRates[currency] ?? 1),
    fromGuide: fromGuide,
    noValue: noValue,
    catalog: mugs.length,
    notOwned: mugs.length - ownedInCatalog,
    series: [
      for (final name in names)
        SeriesProgress(
          name: name,
          owned: seriesOwned[name] ?? 0,
          total: seriesTotal[name]!,
        ),
    ],
  );
}

/// The middle of the range, or null for no hint or one in another currency.
num? _guideMiddle(ValueHint? hint) {
  if (hint == null || hint.currency != catalogCurrency) return null;
  return (hint.low + hint.high) / 2;
}
