import '../../../logic/series.dart';
import '../../../models/app_settings.dart';
import '../../../models/collection_entry.dart';
import '../../../models/eur_rates.dart';
import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../widgets/mug_picture.dart';

/// The rate from EUR to the currency with ISO [code], or null if the app has
/// no rate for it (a code a newer app version wrote). [rates] are the
/// catalog's, or the built-in ones.
double? eurRateOf(String code, [EurRates rates = EurRates.builtIn]) =>
    rates.of(code);

/// [amount] in the currency [from] converted to EUR, or null if there is no
/// rate for [from].
num? toEur(num amount, String from, [EurRates rates = EurRates.builtIn]) {
  final rate = eurRateOf(from, rates);
  return rate == null ? null : amount / rate;
}

/// [amount] in the currency with ISO code [from], converted to the display
/// [to] and formatted ("NOK 232"), or null if there is no rate for [from].
String? convertedMoney(
  num amount,
  String from,
  DisplayCurrency to, [
  EurRates rates = EurRates.builtIn,
]) {
  final eur = toEur(amount, from, rates);
  final rate = eurRateOf(to.code, rates);
  return eur == null || rate == null ? null : Strings.money(eur * rate, to);
}

/// What to show next to a value the user typed: "€20 (about NOK 232)". Null when
/// the value is already in the display currency, or when the typed currency or
/// the display currency has no rate. The stored value never changes.
String? valueWithConversion(
  num amount,
  String from,
  DisplayCurrency display, [
  EurRates rates = EurRates.builtIn,
]) {
  if (from == display.code) return null;
  final own = DisplayCurrency.values.where((c) => c.code == from).firstOrNull;
  final converted = convertedMoney(amount, from, display, rates);
  if (own == null || converted == null) return null;
  return Strings.valueConverted(Strings.money(amount, own), converted);
}

/// One mug of a series, as the Overview's mini plank draws it.
class SeriesMug {
  const SeriesMug(this.mug, {required this.owned});

  /// The catalog mug: its id gives the shape and pattern of the small mug.
  final Mug mug;
  final bool owned;

  String get id => mug.id;

  @override
  bool operator ==(Object other) =>
      other is SeriesMug && other.mug == mug && other.owned == owned;

  @override
  int get hashCode => Object.hash(mug, owned);
}

/// How far one series has come: [owned] of [total] catalog mugs.
class SeriesProgress {
  const SeriesProgress({
    required this.name,
    String? label,
    required this.owned,
    required this.total,
    this.mugs = const [],
    this.slot = 0,
  }) : label = label ?? name;

  /// The English series name: the key for filters and routes.
  final String name;

  /// The name in the language in use, for display.
  final String label;
  final int owned;
  final int total;

  /// Every catalog mug of the series ([inSeriesOrder]), owned or not. Empty when
  /// the caller only has the counts: the plank then draws [owned] filled mugs
  /// and the rest as outlines.
  final List<SeriesMug> mugs;

  /// The placeholder colour slot of the series (`MugPicture.seriesSlot`), so
  /// its mugs have the colour they have on the shelf.
  final int slot;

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

  /// Total of the user's own values in the display currency, not rounded.
  final num total;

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
/// in, converted at [rates]), else nothing: the app shows no prices of its own,
/// so a catalog `value_hint` is never counted. A user value in a currency with
/// no rate counts as no value. [total] is shown in [currency]. Wishlist entries
/// add nothing, whatever value they keep. Entries for ids that are not in
/// [mugs] still count as owned or wishlist, with their value.
OverviewStats computeOverviewStats({
  required List<Mug> mugs,
  required Map<String, CollectionEntry> entries,
  DisplayCurrency currency = DisplayCurrency.eur,
  EurRates rates = EurRates.builtIn,
}) {
  final byId = {for (final mug in mugs) mug.id: mug};
  var owned = 0;
  var copies = 0;
  var wishlist = 0;
  var ownedInCatalog = 0;
  var noValue = 0;
  num totalEur = 0;
  final seriesTotal = <String, int>{};
  final seriesOwned = <String, int>{};
  final seriesMugs = <String, List<Mug>>{};
  for (final mug in mugs) {
    final name = mug.series;
    if (name == null) continue;
    seriesTotal[name] = (seriesTotal[name] ?? 0) + 1;
    (seriesMugs[name] ??= []).add(mug);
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
    final perCopy = own == null ? null : toEur(own, entry.currency, rates);
    if (perCopy == null) {
      noValue += 1;
    } else {
      totalEur += perCopy * entry.copies;
    }
  }

  String labelOf(String name) => seriesMugs[name]!.first.localSeries ?? name;
  final names = seriesTotal.keys.toList()
    ..sort((a, b) => compareShownText(labelOf(a), labelOf(b)));
  SeriesProgress progress(String name) {
    // The order of the series page.
    final list = inSeriesOrder(seriesMugs[name]!);
    return SeriesProgress(
      name: name,
      label: labelOf(name),
      owned: seriesOwned[name] ?? 0,
      total: seriesTotal[name]!,
      slot: MugPicture.seriesSlot(list.first),
      mugs: [
        for (final mug in list)
          SeriesMug(mug, owned: entries[mug.id]?.mark == Mark.owned),
      ],
    );
  }

  return OverviewStats(
    owned: owned,
    copies: copies,
    wishlist: wishlist,
    total: totalEur * (rates.of(currency.code) ?? 1),
    noValue: noValue,
    catalog: mugs.length,
    notOwned: mugs.length - ownedInCatalog,
    series: [for (final name in names) progress(name)],
  );
}
