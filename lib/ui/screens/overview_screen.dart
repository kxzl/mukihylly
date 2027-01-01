// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/catalog_repository.dart';
import '../../data/collection_store.dart';
import '../../l10n/l10n.dart';
import '../../models/eur_rates.dart';
import '../../models/mug.dart';
import '../../theme/app_theme.dart';
import '../book/book.dart';
import '../catalog_refresh_scope.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../routes.dart';
import '../widgets/catalog_pending.dart';
import '../widgets/unread_card.dart';
import 'home_screen.dart';
import 'overview/overview_stats.dart';
import 'overview/overview_tiles.dart';
import 'overview/printed.dart';

/// The collection in numbers, as one page of the book (short crease): the
/// worth printed big with a standing price tag, the counts as a printed
/// ruled table, and each series as a mini step of tiny mugs with "n of m"
/// printed over it.
///
/// It builds its own [BookPage]. Home passes the page's [header] (the sign
/// and the Settings ribbon) and the index [tabs]; a page of its own passes a
/// header with the dog-ear corner. With neither, the page has no chrome.
///
/// In "N of M from the rough guide", M is the owned mugs, not the catalog.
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
  String? _language;
  OverviewStats _stats = const OverviewStats();

  /// Counts again only when the catalog, the collection or the language (the
  /// series names and their order) changed. Called by `build`: a change of the
  /// phone's language only rebuilds.
  void _count() {
    final catalog = CatalogScope.of(context);
    final collection = CollectionScope.of(context);
    if (identical(catalog, _catalog) &&
        identical(collection, _collection) &&
        _language == L10n.language) {
      return;
    }
    _catalog = catalog;
    _collection = collection;
    _language = L10n.language;
    final mugs = catalog.catalog?.mugs ?? const <Mug>[];
    // Only mugs of the list count, as My mugs shows them: a mark on any other
    // id is kept, not counted.
    final ids = {for (final mug in mugs) mug.id};
    _stats = computeOverviewStats(
      mugs: mugs,
      entries: {
        for (final e in collection.entries.entries)
          if (ids.contains(e.key)) e.key: e.value,
      },
      currency: collection.settings.currency,
      rates: catalog.catalog?.eurRates ?? EurRates.builtIn,
    );
  }

  /// Opens a home tab, maybe filtered. On Home it is a switch in place, which
  /// keeps the other tabs as they are and lets Back return here; anywhere else
  /// the tab's [route] takes the Overview's place.
  void _openTab(HomeTab tab, String route, {bool wishlist = false}) {
    final tabs = HomeTabs.maybeOf(context);
    tabs == null
        ? Navigator.of(context).pushNamedAndRemoveUntil(route, (_) => false)
        : tabs.shortcut(tab, wishlist: wishlist);
  }

  /// Opens the page of a series. Only while this page is on top: two fingers
  /// on two rows open one.
  void _openSeries(String name) {
    if (ModalRoute.of(context)?.isCurrent ?? true) {
      Navigator.of(context).pushNamed(AppRoutes.series(name));
    }
  }

  @override
  Widget build(BuildContext context) {
    _count();
    final stats = _stats;
    final currency = _collection!.settings.currency;
    final series = stats.series;
    // No list of mugs yet: numbers would all be zero.
    final noList = CatalogRefreshScope.of(context).awaitingFirstCatalog;
    final slivers = [
      // Every number here would say the user has nothing.
      if (CollectionScope.storeOf(context).marksUnknown)
        const SliverToBoxAdapter(child: UnreadCard(stays: true))
      else if (noList)
        SliverToBoxAdapter(child: CatalogPending(state: _catalog!))
      else ...[
        SliverPadding(
          padding: printedSides(top: AppSpacing.m),
          sliver: SliverToBoxAdapter(
            child: OverviewTiles(
              stats: stats,
              currency: currency,
              onOpenShelf: () => _openTab(HomeTab.shelf, AppRoutes.shelf),
              onOpenMissing: () => _openTab(HomeTab.missing, AppRoutes.missing),
              onOpenWishlist: () => _openTab(
                HomeTab.missing,
                AppRoutes.missingWishlist,
                wishlist: true,
              ),
            ),
          ),
        ),
        if (series.isNotEmpty) ...[
          SliverPadding(
            padding: printedSides(top: AppSpacing.l, bottom: AppSpacing.s),
            sliver: const SliverToBoxAdapter(child: SeriesHeading()),
          ),
          SliverPadding(
            padding: printedSides(),
            sliver: SliverList.separated(
              itemCount: series.length,
              separatorBuilder: (_, _) => const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: PrintedRule(),
              ),
              itemBuilder: (context, i) => SeriesRow(
                progress: series[i],
                index: i,
                onTap: () => _openSeries(series[i].name),
              ),
            ),
          ),
        ],
      ],
    ];
    return BookPage(
      pageKey: OverviewBody.pageKey,
      crease: BookCrease.short,
      header: widget.header,
      tabs: widget.tabs,
      gagSpots: const [SeriesRow.seriesStepSpot, SeriesRow.seriesDogSpot],
      slivers: slivers,
    );
  }
}
