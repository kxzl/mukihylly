import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

export '../widgets/home_nav_inset.dart' show HomeNavInset;

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../../models/app_settings.dart';
import '../book/book.dart';
import '../collection_scope.dart';
import '../icons/pencil_icons.dart';
import '../routes.dart';
import '../scene/scene_front.dart';
import '../widgets/home_nav_inset.dart';
import '../widgets/treat_message.dart';
import 'missing/missing_body.dart';
import 'overview_screen.dart';
import 'shelf/home_gags.dart';
import 'shelf/shelf_view.dart';

/// The three pages of the home screen, in the order of the index tabs.
enum HomeTab { shelf, missing, overview }

/// Home with the tab the "Opens with" setting names. The setting is read once,
/// when the screen is first built, so changing it never flips a screen that is
/// already open.
class OpeningHome extends StatefulWidget {
  const OpeningHome({super.key});

  @override
  State<OpeningHome> createState() => _OpeningHomeState();
}

class _OpeningHomeState extends State<OpeningHome> {
  late final HomeTab _tab = switch (CollectionScope.storeOf(context)
      .value
      .settings
      .homeView) {
    HomeView.shelf => HomeTab.shelf,
    HomeView.missing => HomeTab.missing,
  };

  @override
  Widget build(BuildContext context) => HomeScreen(tab: _tab);
}

/// Home: three pages of the pop-up book (Shelf, Not yet owned, Overview), each
/// a [BookPage] with the app name on its paper sign, the Settings ribbon
/// bookmark and the index tabs at the foot of the page stack. The scene of the
/// session stands on each page's back wall and slides a little as its list
/// scrolls.
///
/// A [BookTurnSwitcher] changes the page in place: a page is built the first
/// time it is shown and then kept, so its scroll position, search and filters
/// survive a change. A tap during a change is never blocked.
// TODO(design): search over the list (not built yet).
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.tab,
    this.series,
    this.wishlistOnly = false,
  });

  /// The tab shown first.
  final HomeTab tab;

  /// The Shelf starts filtered to this series (from an Overview series bar).
  final String? series;

  /// Not yet owned starts with the Wishlist chip on (from the Overview tile).
  final bool wishlistOnly;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late HomeTab _tab = widget.tab;

  /// The tab the "Opens with" setting names: back from any other tab goes
  /// here first, and back on it leaves Home. Read once, like [OpeningHome].
  late final HomeTab _opening = switch (CollectionScope.storeOf(context)
      .value
      .settings
      .homeView) {
    HomeView.shelf => HomeTab.shelf,
    HomeView.missing => HomeTab.missing,
  };

  void _select(HomeTab next) {
    if (next == _tab) return;
    setState(() => _tab = next);
  }

  /// The sliver of the floor of [tab]'s page.
  Widget _floor(HomeTab tab) => switch (tab) {
    HomeTab.shelf => ShelfView(series: widget.series),
    HomeTab.missing => MissingBody(wishlistOnly: widget.wishlistOnly),
    HomeTab.overview => const _OverviewFloor(),
  };

  /// One page of the book. The tabs and the header are the same on all
  /// three; only the crease, the floor and the gag spots differ.
  Widget _page(BuildContext context, int index) {
    final tab = HomeTab.values[index];
    return BookPage(
      pageKey: tab.name,
      crease: tab == HomeTab.shelf ? BookCrease.tall : BookCrease.short,
      header: BookHeader(
        title: Strings.appName,
        signSize: AppTextSizes.headline,
        // The strings of the sign stay short: they only need to reach the top.
        stringLength: 6,
        ribbon: RibbonBookmark(
          label: Strings.navSettings,
          onPressed: () => Navigator.of(context).pushNamed(AppRoutes.settings),
        ),
      ),
      tabs: BookTabs(
        selected: _tab.index,
        onSelected: (i) => _select(HomeTab.values[i]),
        items: [
          BookTabItem(PencilGlyph.mug, Strings.tabShelf, PencilTint.lamp),
          BookTabItem(
            PencilGlyph.wishlistOutline,
            Strings.tabMissing,
            PencilTint.heart,
          ),
          BookTabItem(
            PencilGlyph.overview,
            Strings.navOverview,
            PencilTint.spruce,
          ),
        ],
      ),
      gagSpots: switch (tab) {
        HomeTab.shelf => const [HomeGags.shelfBird, HomeGags.shelfCat],
        HomeTab.missing => const [HomeGags.missingRim],
        HomeTab.overview => const [],
      },
      slivers: [
        // The "new scene is ready" note stands above the tabs, so it is
        // shown from inside the page ([BookTabs.insetOf]).
        const SliverToBoxAdapter(
          child: TreatMessageHost(child: SizedBox.shrink()),
        ),
        _floor(tab),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Back on another tab goes to the opening tab; back there leaves Home.
      canPop: _tab == _opening,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(_opening);
      },
      child: HomeTabs(
        select: _select,
        child: BookTurnSwitcher(
          index: _tab.index,
          count: HomeTab.values.length,
          builder: _page,
        ),
      ),
    );
  }
}

/// Lets a page inside Home switch the tab (the empty shelf's button).
class HomeTabs extends InheritedWidget {
  const HomeTabs({super.key, required this.select, required super.child});

  final ValueChanged<HomeTab> select;

  /// The tabs of the Home above [context], or null if there is none.
  static HomeTabs? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HomeTabs>();

  @override
  bool updateShouldNotify(HomeTabs old) => select != old.select;
}

/// The Overview's floor. Package D turns `OverviewBody` into slivers; until
/// then its own scroll view fills the room under the crease, with the room
/// for the tabs and the front strip at its foot (what `HomeNavInset` was).
class _OverviewFloor extends StatelessWidget {
  const _OverviewFloor();

  @override
  Widget build(BuildContext context) => SliverFillRemaining(
    child: Builder(
      builder: (context) => HomeNavInset(
        bottom: math.max(
          BookTabs.insetOf(context),
          SceneFront.insetOf(context),
        ),
        child: const OverviewBody(),
      ),
    ),
  );
}
