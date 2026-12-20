import 'package:flutter/foundation.dart';

import '../../../models/app_settings.dart';
import '../../../models/mug.dart';

/// The availability filter of Not yet owned: pick one.
enum Availability { all, shops, retired }

/// The filters of Not yet owned: one availability, any of the seasonal and
/// limited editions, and whether to show only the wishlist. The three groups
/// combine with AND (owner decisions 2026-12-08, Q7 and Q8). Inside the edition
/// group the chosen editions are alternatives: none chosen means every edition.
@immutable
class MissingFilters {
  const MissingFilters({
    this.availability = Availability.all,
    this.editions = const {},
    this.wishlistOnly = false,
  });

  final Availability availability;

  /// Editions to show. Empty means all of them.
  final Set<MugEdition> editions;

  /// True shows only the mugs on the wishlist.
  final bool wishlistOnly;

  /// True when no filter is on.
  bool get isAll =>
      availability == Availability.all && editions.isEmpty && !wishlistOnly;

  MissingFilters withAvailability(Availability next) => MissingFilters(
    availability: next,
    editions: editions,
    wishlistOnly: wishlistOnly,
  );

  /// Adds [edition] to the chosen ones, or removes it if it is chosen.
  MissingFilters toggleEdition(MugEdition edition) => MissingFilters(
    availability: availability,
    editions: editions.contains(edition)
        ? (Set.of(editions)..remove(edition))
        : {...editions, edition},
    wishlistOnly: wishlistOnly,
  );

  /// Turns the wishlist filter on, or off if it is on.
  MissingFilters toggleWishlist() => MissingFilters(
    availability: availability,
    editions: editions,
    wishlistOnly: !wishlistOnly,
  );

  /// Whether [mug] passes every group. [wishlisted] says if it is on the
  /// wishlist; it only matters when [wishlistOnly] is on.
  bool allows(Mug mug, {bool wishlisted = false}) {
    if (wishlistOnly && !wishlisted) return false;
    if (availability == Availability.shops && !mug.inShops) return false;
    if (availability == Availability.retired && mug.inShops) return false;
    return editions.isEmpty || editions.contains(mug.edition);
  }
}

/// Whether the name of [mug], in any language, contains [lowerQuery],
/// ignoring case. The caller
/// lowercases and trims the query once.
bool matchesQuery(Mug mug, String lowerQuery) =>
    lowerQuery.isEmpty || mug.nameContains(lowerQuery);

/// [mugs] in the order of the sort setting. By name is A to Z, by year is
/// newest first with undated mugs last, by series is A to Z with mugs that
/// have no series last. Ties fall back to the name.
// TODO(design): sort by name, year or series (README "Not decided" 2).
List<Mug> sortedMugs(Iterable<Mug> mugs, SortOrder order) {
  int byName(Mug a, Mug b) {
    final c = a.localName.toLowerCase().compareTo(b.localName.toLowerCase());
    return c != 0 ? c : a.id.compareTo(b.id);
  }

  int compare(Mug a, Mug b) {
    switch (order) {
      case SortOrder.name:
      case SortOrder.owned:
        return byName(a, b);
      case SortOrder.year:
        final ay = a.year;
        final by = b.year;
        if (ay == null || by == null) {
          if (ay != by) return ay == null ? 1 : -1;
        } else if (ay != by) {
          return by.compareTo(ay);
        }
        return byName(a, b);
      case SortOrder.series:
        final as = a.localSeries;
        final bs = b.localSeries;
        if (as == null || bs == null) {
          if (as != bs) return as == null ? 1 : -1;
        } else {
          final c = as.toLowerCase().compareTo(bs.toLowerCase());
          if (c != 0) return c;
        }
        return byName(a, b);
    }
  }

  return mugs.toList()..sort(compare);
}
