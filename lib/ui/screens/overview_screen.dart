// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/catalog_repository.dart';
import '../../data/collection_store.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../motion/pop_up.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../widgets/coming_later.dart';
import '../widgets/sub_page.dart';
import 'overview/overview_stats.dart';
import 'overview/overview_tiles.dart';

/// The numbers of the collection: tiles with a big number and a label, and
/// the progress of each series.
// TODO(design): "N of M from the rough guide": M is the owned mugs, not the
// catalog (README "Not decided" 4). The issue text does not say.
class OverviewScreen extends StatefulWidget {
  const OverviewScreen({super.key});

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  CatalogState? _catalog;
  CollectionState? _collection;
  OverviewStats _stats = const OverviewStats();

  /// Counts again only when the catalog or the collection is a new object, so
  /// `build` does no counting.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final catalog = CatalogScope.of(context);
    final collection = CollectionScope.of(context);
    if (identical(catalog, _catalog) && identical(collection, _collection)) {
      return;
    }
    _catalog = catalog;
    _collection = collection;
    _stats = computeOverviewStats(
      mugs: catalog.catalog?.mugs ?? const <Mug>[],
      entries: collection.entries,
      currency: collection.settings.currency,
    );
  }

  /// Leaves the Overview for a home tab, so the back button does not return
  /// to a stale page.
  void _open(String route) =>
      Navigator.of(context).pushNamedAndRemoveUntil(route, (_) => false);

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    final currency = _collection!.settings.currency;
    final series = stats.series;
    // The snapped palette: appColors blends through the theme fade.
    final palette = context.pencil.colors.series;
    return SubPage(
      title: Strings.overviewTitle,
      body: PaperPage(
        child: PopUpScope(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(AppSpacing.m),
                sliver: SliverToBoxAdapter(
                  child: OverviewTiles(
                    stats: stats,
                    currency: currency,
                    onOpenShelf: () => _open(AppRoutes.shelf),
                    onOpenMissing: () => _open(AppRoutes.missing),
                    onOpenWishlist: () => _open(AppRoutes.missingWishlist),
                    onComingLater: () => showComingLater(context),
                  ),
                ),
              ),
              if (series.isNotEmpty) ...[
                const SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: AppSpacing.m),
                  sliver: SliverToBoxAdapter(child: SeriesHeading()),
                ),
                SliverPadding(
                  padding: const EdgeInsets.all(AppSpacing.m),
                  sliver: SliverList.separated(
                    itemCount: series.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.s),
                    itemBuilder: (context, i) => PopUp(
                      child: SeriesRow(
                        progress: series[i],
                        index: i,
                        color: palette[(i + 1) % palette.length],
                        onTap: () =>
                            _open(AppRoutes.shelfSeries(series[i].name)),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
