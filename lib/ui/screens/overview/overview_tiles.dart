// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/app_settings.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import 'overview_counts.dart';
import 'overview_stats.dart';
import 'overview_worth.dart';

export 'series_plank.dart' show SeriesRow;

/// The top of the Overview, printed on the floor: the worth with its standing
/// price tag, then the ruled table of counts. Each count line opens the list
/// it counts.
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
      OverviewWorth(stats: stats, currency: currency),
      OverviewCounts(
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
    ],
  );
}

/// The heading above the series list, printed on the page.
class SeriesHeading extends StatelessWidget {
  const SeriesHeading({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      Strings.overviewSeries,
      style: Theme.of(context).textTheme.titleLarge!
          .copyWith(color: context.pencil.colors.ink),
    ),
  );
}
