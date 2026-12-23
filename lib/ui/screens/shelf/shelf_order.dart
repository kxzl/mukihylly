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
    SortOrder.name => _byName,
    SortOrder.year => _byYear,
    SortOrder.series => _bySeries,
    SortOrder.owned => (a, b) => _byOwned(a, b, entryOf),
  });
  return owned;
}

int _byName(Mug a, Mug b) {
  final byName = a.localName.toLowerCase().compareTo(b.localName.toLowerCase());
  return byName != 0 ? byName : a.id.compareTo(b.id);
}

int _byYear(Mug a, Mug b) {
  final ay = a.year;
  final by = b.year;
  if (ay != by) {
    if (ay == null) return 1;
    if (by == null) return -1;
    return by.compareTo(ay);
  }
  return _byName(a, b);
}

int _bySeries(Mug a, Mug b) {
  final as = a.localSeries?.toLowerCase();
  final bs = b.localSeries?.toLowerCase();
  if (as != bs) {
    if (as == null) return 1;
    if (bs == null) return -1;
    return as.compareTo(bs);
  }
  return compareShownNames(a, b);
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
  return _byName(a, b);
}
