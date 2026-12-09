// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/catalog_repository.dart';
import '../../data/collection_store.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../book/book.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../routes.dart';
import 'home_screen.dart';
import 'overview/overview_stats.dart';
import 'overview/overview_tiles.dart';
import 'overview/printed.dart';

/// The Overview as a page of its own: the body under a sign, with the
/// dog-ear corner for Back. Home shows [OverviewBody] as its third tab.
class OverviewScreen extends StatelessWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context) => OverviewBody(
    header: BookHeader(title: Strings.overviewTitle, back: true),
  );
}

/// The collection in numbers, as one page of the book (short crease): the
/// worth printed big with a standing price tag, the counts as a printed
/// ruled table, and each series as a mini step of tiny mugs with "n of m"
/// printed over it.
///
/// It builds its own [BookPage]. Home passes the page's [header] (the sign
/// and the Settings ribbon) and the index [tabs]; [OverviewScreen] passes a
/// header with the dog-ear corner. With neither, the page has no chrome.
// TODO(design): "N of M from the rough guide": M is the owned mugs, not the
// catalog (README "Not decided" 4). The issue text does not say.
class OverviewBody extends StatefulWidget {
  const OverviewBody({super.key, this.header, this.tabs});

  /// Pinned on the wall: a [BookHeader], or null.
  final Widget? header;

  /// The index tabs when the page is on Home, else null.
  final BookTabs? tabs;

  /// The page's id: seeds its gags and its print.
  static const String pageKey = 'overview';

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
    final bare =
        widget.header == null &&
        widget.tabs == null &&
        HomeTabs.maybeOf(context) != null;
    EdgeInsets sides({double top = 0, double bottom = 0}) => bare
        ? EdgeInsets.fromLTRB(AppSpacing.m, top, AppSpacing.m, bottom)
        : printedSides(top: top, bottom: bottom);
    final slivers = [
      SliverPadding(
        padding: sides(top: AppSpacing.m),
        sliver: SliverToBoxAdapter(
          child: OverviewTiles(
            stats: stats,
            currency: currency,
            onOpenShelf: () => _openTab(HomeTab.shelf, AppRoutes.shelf),
            onOpenMissing: () => _openTab(HomeTab.missing, AppRoutes.missing),
            onOpenWishlist: () => _open(AppRoutes.missingWishlist),
          ),
        ),
      ),
      if (series.isNotEmpty) ...[
        SliverPadding(
          padding: sides(top: AppSpacing.l, bottom: AppSpacing.s),
          sliver: const SliverToBoxAdapter(child: SeriesHeading()),
        ),
        SliverPadding(
          padding: sides(),
          sliver: SliverList.separated(
            itemCount: series.length,
            separatorBuilder: (_, _) => const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: PrintedRule(),
            ),
            itemBuilder: (context, i) => SeriesRow(
              progress: series[i],
              index: i,
              onTap: () => _open(AppRoutes.shelfSeries(series[i].name)),
            ),
          ),
        ),
      ],
    ];
    if (bare) {
      // Interim, until Home is a book page (package C): today's Home owns
      // the scene, the header and the nav strip, so the body is the printed
      // page on plain paper under them. C passes [OverviewBody.header] and
      // [OverviewBody.tabs] and deletes this branch.
      final paper = Theme.of(context).colorScheme.surface;
      return ColoredBox(
        color: paper,
        child: CustomScrollView(
          slivers: [
            ...slivers,
            SliverToBoxAdapter(
              child: SizedBox(height: HomeNavInset.of(context)),
            ),
          ],
        ),
      );
    }
    return BookPage(
      pageKey: OverviewBody.pageKey,
      crease: BookCrease.short,
      header: widget.header,
      tabs: widget.tabs,
      gagSpots: const [SeriesRow.seriesStepSpot],
      slivers: slivers,
    );
  }
}
