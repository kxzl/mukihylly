// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../../models/app_settings.dart';
import '../book/book.dart';
import '../collection_scope.dart';
import '../icons/pencil_icons.dart';
import '../capture_scope.dart';
import '../recognition_scope.dart';
import '../routes.dart';
import '../ui_scale.dart';
import '../widgets/anniversary_host.dart';
import '../widgets/backup_reminder.dart';
import '../widgets/late_night_host.dart';
import '../widgets/treat_message.dart';
import '../widgets/unread_card.dart';
import 'missing/missing_body.dart';
import 'overview_screen.dart';
import 'shelf/home_gags.dart';
import 'shelf/shelf_view.dart';

/// True when this phone can scan: it has the camera services and a matcher
/// (a recognition model). Without either, the camera choice first opens the
/// page that says what it needs.
bool canScan(BuildContext context) =>
    CaptureScope.of(context) != null &&
    RecognitionScope.maybeOf(context) != null;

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
/// A [BookTurnSwitcher] changes the page in place: every page is kept once
/// built, so its scroll position, search and filters survive a change. A tap
/// during a change is never blocked. A finger can turn the page too; that is
/// an extra, and the tabs do all of it. The tabs show the new page as soon as
/// the finger lets go.
///
/// The index tabs are built once, over the switcher: they belong to the page
/// stack under every page, so they stay put while a leaf turns, and only the
/// tapped tab springs. Each page keeps a room of the same height at its foot
/// ([BookPage.tabs]), so its list and its toasts still clear the tabs.
// TODO(design): search over the list (not built yet).
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.tab,
    this.series,
    this.wishlistOnly = false,
    this.missingSeries,
  });

  /// The tab shown first.
  final HomeTab tab;

  /// The Shelf starts filtered to this series (from an Overview series bar).
  final String? series;

  /// Not yet owned starts with the Wishlist chip on (from the Overview tile).
  final bool wishlistOnly;

  /// Not yet owned starts filtered to this series (from an Overview series
  /// with no mug owned).
  final String? missingSeries;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late HomeTab _tab = widget.tab;

  /// The filters the Shelf and Not yet owned start with; a shortcut sets them.
  late String? _series = widget.series;
  late bool _wishlist = widget.wishlistOnly;
  late String? _missingSeries = widget.missingSeries;

  /// Counts the shortcuts that filtered a page: the page is then built anew,
  /// filtered and from its top.
  int _shelfShortcuts = 0;
  int _missingShortcuts = 0;

  /// The tab a shortcut was taken from: Back returns to it.
  HomeTab? _back;

  final GlobalKey _tabsKey = GlobalKey();

  /// The room the note hosts' slips keep clear of the tabs.
  final ValueNotifier<double> _noteRoom = ValueNotifier(0);

  @override
  void dispose() {
    _noteRoom.dispose();
    super.dispose();
  }

  /// The height of the tabs as laid out, null before the first layout.
  double? _tabsHeight;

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
    setState(() {
      _back = null;
      _tab = next;
    });
  }

  /// Back: after a shortcut to where it was taken, without the filter it set.
  /// Else to the opening tab.
  void _goBack() {
    final from = _back == null ? null : _tab;
    _select(_back ?? _opening);
    if (from == null) return;
    setState(() {
      if (from == HomeTab.shelf) _series = null;
      if (from == HomeTab.missing) {
        _wishlist = false;
        _missingSeries = null;
      }
    });
  }

  void _shortcut(HomeTab next, {String? series, bool wishlist = false}) {
    // A second finger's tap comes after the first one already switched.
    if (next == _tab) return;
    setState(() {
      _back = _tab;
      if (next == HomeTab.shelf && series != null) {
        _series = series;
        _shelfShortcuts++;
      }
      // Not yet owned takes what this shortcut asks for; "Missing" after a
      // series shows every series again.
      if (next == HomeTab.missing &&
          (wishlist || series != null || _missingSeries != null)) {
        _wishlist = wishlist;
        _missingSeries = series;
        _missingShortcuts++;
      }
      _tab = next;
    });
  }

  /// Reads the height of the tabs after layout. A new height (a first
  /// layout that differs from the guess, a new text scale) gives the pages
  /// a new room once.
  void _measureTabs(Duration _) {
    if (!mounted) return;
    final box = _tabsKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    var stale = false;
    assert(() {
      stale = box.debugNeedsLayout;
      return true;
    }());
    if (stale) {
      // Laid out again in this frame: read it on the next one.
      WidgetsBinding.instance
        ..addPostFrameCallback(_measureTabs)
        ..ensureVisualUpdate();
      return;
    }
    final height = box.size.height;
    if ((height - _roomHeight(context)).abs() > 0.5) {
      setState(() => _tabsHeight = height);
    }
  }

  /// The room each page keeps for the tabs: their laid-out height, or before
  /// that the height of a tab with a one-line label.
  double _roomHeight(BuildContext context) =>
      _tabsHeight ?? BookTabs.restHeight + MediaQuery.paddingOf(context).bottom;

  BookTabs _tabs() => BookTabs(
    selected: _tab.index,
    onSelected: (i) => _select(HomeTab.values[i]),
    items: [
      BookTabItem(PencilGlyph.mug, Strings.tabShelf, PencilTint.lamp),
      BookTabItem(PencilGlyph.missing, Strings.tabMissing, PencilTint.heart),
      BookTabItem(PencilGlyph.overview, Strings.navOverview, PencilTint.spruce),
    ],
  );

  /// One page of the book. The header and the tabs' room are the same on
  /// all three; the Overview builds its own [BookPage] around them.
  Widget _page(BuildContext context, int index) {
    final tab = HomeTab.values[index];
    final header = _PageHeader(tab);
    final tabs = _TabsRoom(height: _roomHeight(context));
    final compact = UiScale.isRoomy(context);
    return switch (tab) {
      HomeTab.overview => OverviewBody(header: header, tabs: tabs),
      HomeTab.shelf => BookPage(
        key: ValueKey('shelf-$_shelfShortcuts'),
        pageKey: tab.name,
        crease: BookCrease.tall,
        compact: compact,
        header: header,
        tabs: tabs,
        gagSpots: const [
          HomeGags.shelfBird,
          HomeGags.shelfCat,
          HomeGags.shelfDog,
        ],
        bookplate: const ShelfBookplate(),
        sky: true,
        slivers: [
          const SliverToBoxAdapter(child: UnreadCard()),
          ShelfView(series: _series),
        ],
      ),
      HomeTab.missing => BookPage(
        key: ValueKey('missing-$_missingShortcuts'),
        pageKey: tab.name,
        crease: BookCrease.low,
        compact: compact,
        header: header,
        tabs: tabs,
        gagSpots: const [HomeGags.missingHeart],
        slivers: [MissingBody(wishlistOnly: _wishlist, series: _missingSeries)],
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    // A new text scale lays the tabs out again: measure them after it.
    MediaQuery.textScalerOf(context);
    WidgetsBinding.instance.addPostFrameCallback(_measureTabs);
    _noteRoom.value = _roomHeight(context);
    return PopScope(
      // Back after a shortcut returns to where it was taken. Else back on
      // another tab goes to the opening tab, and back there leaves Home.
      canPop: _back == null && _tab == _opening,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: HomeTabs(
        select: _select,
        shortcut: _shortcut,
        child: Stack(
          fit: StackFit.expand,
          children: [
            BookTurnSwitcher(
              index: _tab.index,
              count: HomeTab.values.length,
              onTurned: (i) => _select(HomeTab.values[i]),
              builder: _page,
            ),
            // Where `BookPage` puts its tabs: between the gutter and the page
            // stack, at the foot.
            Positioned(
              left: BookGutter.width,
              right: BookTokens.stackEdge,
              bottom: 0,
              child: KeyedSubtree(key: _tabsKey, child: _tabs()),
            ),
            // The notes of Home, one set over all pages, so each comes once.
            // In the order they may come: a failed save at once, then a new
            // scene, "On this day", the late night slip, and last the backup
            // note, which waits for the others to leave. The inset makes
            // their slips stand above the tabs.
            BookTabsInset(
              inset: _noteRoom,
              child: const BackupReminderHost(
                child: TreatMessageHost(
                  child: AnniversaryHost(
                    child: LateNightHost(child: SizedBox.shrink()),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The sign of one page says where you are. The shelf says how many mugs
/// stand on it; an empty shelf keeps the app's name.
class _PageHeader extends StatelessWidget {
  const _PageHeader(this.tab);

  final HomeTab tab;

  @override
  Widget build(BuildContext context) {
    final owned = tab == HomeTab.shelf
        ? CollectionScope.of(context).ownedCount
        : 0;
    return BookHeader(
      title: switch (tab) {
        HomeTab.shelf => owned == 0 ? Strings.appName : Strings.tabShelf,
        HomeTab.missing => Strings.tabMissing,
        HomeTab.overview => Strings.navOverview,
      },
      subtitle: owned == 0 ? null : Strings.mugCount(owned),
      signSize: AppTextSizes.headline,
      // The strings of the sign stay short: they only need to reach the top.
      stringLength: 6,
      ribbon: RibbonBookmark(
        label: Strings.navSettings,
        onPressed: () => Navigator.of(context).pushNamed(AppRoutes.settings),
      ),
    );
  }
}

void _noTab(int _) {}

/// The room a page keeps at its foot for Home's tabs, which are drawn once
/// over all pages. A [BookTabs] by type, so `BookPage` lays it out where its
/// tabs go, measures it for [BookTabs.insetOf] and draws the page stack's
/// bottom edge under it; it draws nothing and takes no tap.
class _TabsRoom extends BookTabs {
  const _TabsRoom({required this.height})
    : super(selected: 0, onSelected: _noTab, items: const []);

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(height: height);
}

/// Lets a page inside Home switch the tab (the empty shelf's button).
class HomeTabs extends InheritedWidget {
  const HomeTabs({
    super.key,
    required this.select,
    required this.shortcut,
    required super.child,
  });

  final ValueChanged<HomeTab> select;

  /// Switches like [select], maybe filtered to a series or the wishlist, and
  /// lets Back return to the tab it was called from.
  final void Function(HomeTab tab, {String? series, bool wishlist}) shortcut;

  /// The tabs of the Home above [context], or null if there is none.
  static HomeTabs? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HomeTabs>();

  @override
  bool updateShouldNotify(HomeTabs old) => select != old.select;
}
