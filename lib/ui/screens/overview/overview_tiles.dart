// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/app_settings.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../motion/pop_up.dart';
import '../../pencil/pencil.dart';
import 'overview_counts.dart';
import 'overview_stats.dart';
import 'overview_worth.dart';

export 'series_plank.dart' show SeriesRow;

/// The top of the Overview: the worth on one lamp note, then one ruled card
/// with the counts. Each count line opens the list it counts.
class OverviewTiles extends StatelessWidget {
  const OverviewTiles({
    super.key,
    required this.stats,
    required this.currency,
    required this.onOpenShelf,
    required this.onOpenMissing,
    required this.onOpenWishlist,
  });

  final OverviewStats stats;
  final DisplayCurrency currency;

  /// Owned and copies open the shelf.
  final VoidCallback onOpenShelf;

  /// Not yet owned and the catalog open the Not yet owned tab.
  final VoidCallback onOpenMissing;

  /// The Wishlist line opens Not yet owned with the Wishlist chip on (owner
  /// decisions 2026-12-08, Q8 and Q16: no screen of its own).
  final VoidCallback onOpenWishlist;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.m,
    children: [
      PopUp(
        child: OverviewWorth(stats: stats, currency: currency),
      ),
      PopUp(
        child: OverviewCounts(
          lines: [
            CountLine(
              label: Strings.overviewOwned,
              number: Strings.number(stats.owned),
              onTap: onOpenShelf,
            ),
            CountLine(
              label: Strings.overviewCopies,
              number: Strings.number(stats.copies),
              onTap: onOpenShelf,
            ),
            CountLine(
              label: Strings.overviewWishlist,
              number: Strings.number(stats.wishlist),
              onTap: onOpenWishlist,
            ),
            CountLine(
              label: Strings.overviewNotOwned,
              number: Strings.number(stats.notOwned),
              onTap: onOpenMissing,
            ),
            CountLine(
              label: Strings.overviewCatalog,
              number: Strings.number(stats.catalog),
              onTap: onOpenMissing,
            ),
          ],
        ),
      ),
    ],
  );
}

/// The heading above the series list, on a non-hanging tag: the Overview
/// stands on the scene, and no text stands straight on it.
class SeriesHeading extends StatelessWidget {
  const SeriesHeading({super.key});

  @override
  Widget build(BuildContext context) =>
      PencilSectionTitle(Strings.overviewSeries, onScene: true);
}
