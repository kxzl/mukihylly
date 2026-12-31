import '../../../logic/series.dart';
import '../../../models/app_settings.dart';
import '../../../models/collection_entry.dart';
import '../../../models/mug.dart';

/// The owned mugs of [catalogMugs], in the order of [sort]. Ids that are
/// owned but not in the catalog are left out. Ties fall back to name, then id,
/// so the order is the same on every run.
///
/// Year is newest first with undated mugs last. Series is A to Z with mugs that
/// have no series last (prototype README "Not decided" 2). Owned is the date
/// the user got the mug ([CollectionEntry.since]), longest owned first, mugs
/// with an unknown date last; it needs [entryOf].
// TODO(design): README "Not decided" 2: is "year newest first, undated last,
// no series last" the order the owner wants?
List<Mug> sortedOwnedMugs(
  Iterable<Mug> catalogMugs,
  bool Function(String id) isOwned,
  SortOrder sort, {
  CollectionEntry? Function(String id)? entryOf,
}) {
  final owned = [
    for (final mug in catalogMugs)
      if (isOwned(mug.id)) mug,
  ];
  owned.sort(switch (sort) {
    SortOrder.name => compareShownNames,
    SortOrder.year => compareShownYears,
    SortOrder.series => compareShownSeries,
    SortOrder.owned => (a, b) => _byOwned(a, b, entryOf),
  });
  return owned;
}

int _byOwned(Mug a, Mug b, CollectionEntry? Function(String id)? entryOf) {
  final ae = entryOf?.call(a.id);
  final be = entryOf?.call(b.id);
  final ad = ae?.since.sortDate(ae.added);
  final bd = be?.since.sortDate(be.added);
  if (ad != bd) {
    if (ad == null) return 1;
    if (bd == null) return -1;
    return ad.compareTo(bd);
  }
  return compareShownNames(a, b);
}
