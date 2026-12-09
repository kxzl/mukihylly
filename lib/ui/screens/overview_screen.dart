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
import '../routes.dart';
import '../widgets/sub_page.dart';
import 'home_screen.dart';
import 'overview/overview_stats.dart';
import 'overview/overview_tiles.dart';

/// The Overview as a page of its own, under a sign: the body and a back
/// button. Home shows [OverviewBody] as its third tab.
class OverviewScreen extends StatelessWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      SubPage(title: Strings.overviewTitle, body: const OverviewBody());
}

/// The collection in numbers: the worth on a lamp note, the counts on one
/// ruled card, and each series as a mini plank of small mugs. It has no page
/// of its own: it sits under a header, on the Home tab or in [OverviewScreen].
// TODO(design): "N of M from the rough guide": M is the owned mugs, not the
// catalog (README "Not decided" 4). The issue text does not say.
class OverviewBody extends StatefulWidget {
  const OverviewBody({super.key});

  @override
  State<OverviewBody> createState() => _OverviewBodyState();
}

class _OverviewBodyState extends State<OverviewBody> {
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

  /// Opens a home tab with no filter. On Home it is a switch in place, which
  /// keeps the other tabs as they are; anywhere else it is [_open].
  void _openTab(HomeTab tab, String route) {
    final tabs = HomeTabs.maybeOf(context);
    tabs == null ? _open(route) : tabs.select(tab);
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    final currency = _collection!.settings.currency;
    final series = stats.series;
    return PopUpScope(
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(AppSpacing.m),
            sliver: SliverToBoxAdapter(
              child: OverviewTiles(
                stats: stats,
                currency: currency,
                onOpenShelf: () => _openTab(HomeTab.shelf, AppRoutes.shelf),
                onOpenMissing: () =>
                    _openTab(HomeTab.missing, AppRoutes.missing),
                onOpenWishlist: () => _open(AppRoutes.missingWishlist),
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
                    onTap: () => _open(AppRoutes.shelfSeries(series[i].name)),
                  ),
                ),
              ),
            ),
          ],
          // The nav strip lies over the page on Home: the last row scrolls
          // clear of it. Zero on the Overview's own page.
          SliverToBoxAdapter(child: SizedBox(height: HomeNavInset.of(context))),
        ],
      ),
    );
  }
}
