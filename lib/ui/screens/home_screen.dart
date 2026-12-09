// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../../models/app_settings.dart';
import '../collection_scope.dart';
import '../routes.dart';
import '../scene/scene_scroll_host.dart';
import '../widgets/treat_message.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../widgets/sticker_button.dart';
import 'missing/missing_body.dart';
import 'overview_screen.dart';
import 'shelf/shelf_view.dart';

/// The three pages of the home screen, in the order of the nav strip.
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

/// Home: the header (the app name on a paper sign, the Settings sticker), the
/// page of the chosen tab and the nav strip (Shelf, Not yet owned, Overview).
/// The scene of the session stands behind all of it, and its middle layers
/// slide a little as the list scrolls.
///
/// The tabs switch in place: a tab is built the first time it is shown and
/// then kept, so its scroll position, search and filters survive a switch.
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

  /// The tabs built so far: a tab nobody opened costs nothing.
  late final Set<HomeTab> _built = {widget.tab};

  /// The tab the "Opens with" setting names: back from any other tab goes
  /// here first, and back on it leaves Home. Read once, like [OpeningHome].
  late final HomeTab _opening = switch (CollectionScope.storeOf(context)
      .value
      .settings
      .homeView) {
    HomeView.shelf => HomeTab.shelf,
    HomeView.missing => HomeTab.missing,
  };

  /// The last vertical scroll offset of each tab's list.
  final Map<HomeTab, double> _offsets = {};

  /// A context under the scene host, to hand the scene an offset from.
  BuildContext? _underScene;

  /// The nav strip, measured after layout, so the lists can leave room for it.
  final GlobalKey _navKey = GlobalKey();

  /// The room the lists keep clear at the foot: the strip and the gap under
  /// it, plus [AppSpacing.s] above it. A first guess for the usual text size,
  /// corrected after the first frame (a big text size makes the strip taller).
  double _navInset = PencilTokens.navHeight + 2 * AppSpacing.s;

  /// Reads the height of the strip and, if it changed, rebuilds with it.
  void _measureNav() {
    if (!mounted) return;
    final height = _navKey.currentContext?.size?.height;
    if (height == null) return;
    final inset = height + AppSpacing.s;
    if ((inset - _navInset).abs() > 0.5) setState(() => _navInset = inset);
  }

  void _select(HomeTab next) {
    if (next == _tab) return;
    setState(() {
      _tab = next;
      _built.add(next);
    });
    // The scene slides with the list that is shown: tell it where the new
    // tab's list stands (a tab nobody scrolled stands at 0).
    final inside = _underScene;
    if (inside != null && inside.mounted) {
      ScrollEndNotification(
        metrics: FixedScrollMetrics(
          minScrollExtent: 0,
          maxScrollExtent: double.maxFinite,
          pixels: _offsets[next] ?? 0,
          viewportDimension: 0,
          axisDirection: AxisDirection.down,
          devicePixelRatio: 1,
        ),
        context: inside,
      ).dispatch(inside);
    }
  }

  /// Remembers the offset of the list of [tab] as it scrolls.
  bool _remember(HomeTab tab, ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
      _offsets[tab] = n.metrics.pixels;
    }
    return false;
  }

  Widget _page(HomeTab tab) => switch (tab) {
    HomeTab.shelf => ShelfView(series: widget.series),
    HomeTab.missing => MissingBody(wishlistOnly: widget.wishlistOnly),
    // TODO(design): OverviewBody does not read [HomeNavInset] yet (it is in
    // another package), so it is padded here and stops short of the strip.
    HomeTab.overview => Padding(
      padding: EdgeInsets.only(bottom: _navInset),
      child: const OverviewBody(),
    ),
  };

  @override
  Widget build(BuildContext context) {
    // The scene is the page: the page lets it show through. The header and
    // the strip are paper pieces, so no text stands straight on the scene.
    final palette = context.appColors;
    final seeThrough = palette.paper.withValues(alpha: 0);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureNav());
    return PopScope(
      // Back on another tab goes to the opening tab; back there leaves Home.
      canPop: _tab == _opening,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(_opening);
      },
      child: HomeTabs(
        select: _select,
        child: SceneScrollHost(
          child: Builder(
            builder: (context) {
              _underScene = context;
              return Scaffold(
                backgroundColor: seeThrough,
                body: TreatMessageHost(
                  child: SafeArea(
                    child: Column(
                      children: [
                        const _Header(),
                        Expanded(
                          // The strip lies over the pages: a list slides
                          // under it (its bottom padding is [HomeNavInset]),
                          // so no row is cut off in mid-air above the strip.
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              for (final tab in HomeTab.values)
                                if (_built.contains(tab))
                                  // A hidden tab keeps its state but does
                                  // not paint, take taps, speak or run
                                  // animations.
                                  Offstage(
                                    offstage: tab != _tab,
                                    child: TickerMode(
                                      enabled: tab == _tab,
                                      child:
                                          NotificationListener<
                                            ScrollNotification
                                          >(
                                            onNotification: (n) =>
                                                _remember(tab, n),
                                            child: HomeNavInset(
                                              bottom: _navInset,
                                              child: _page(tab),
                                            ),
                                          ),
                                    ),
                                  ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: Align(
                                  heightFactor: 1,
                                  child: KeyedSubtree(
                                    key: _navKey,
                                    child: _NavBar(
                                      tab: _tab,
                                      onSelected: _select,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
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

/// The room at the foot of a Home page that the nav strip covers. A list
/// gives itself this much bottom padding, so its last row can scroll clear of
/// the strip. Zero outside Home.
class HomeNavInset extends InheritedWidget {
  const HomeNavInset({super.key, required this.bottom, required super.child});

  final double bottom;

  /// The inset of the Home above [context], or 0 if there is none.
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeNavInset>()?.bottom ?? 0;

  @override
  bool updateShouldNotify(HomeNavInset old) => bottom != old.bottom;
}

/// The top of Home: the app name on a hanging paper sign, centred on the
/// page, and the Settings sticker at the right edge.
class _Header extends StatelessWidget {
  const _Header();

  /// The strings of the sign stay short: they only need to reach the top.
  static const double _string = 6;

  /// The room the sticker takes on the right, and the same on the left so the
  /// sign stays centred (as on every other screen).
  static const double _side = AppSizes.tap + AppSpacing.m;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(width: _side),
        // Big text shrinks the sign to the room between the sides: a title
        // never breaks inside a word.
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: PencilSignTitle(
                Strings.appName,
                stringLength: _string,
                size: AppTextSizes.headline,
              ),
            ),
          ),
        ),
        SizedBox(
          width: _side,
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: StickerButton(
                pencil: PencilGlyph.settings,
                label: Strings.navSettings,
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.settings),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The nav strip at the foot of Home.
class _NavBar extends StatelessWidget {
  const _NavBar({required this.tab, required this.onSelected});

  final HomeTab tab;
  final ValueChanged<HomeTab> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s),
      child: PencilNavStrip(
        selected: tab.index,
        onSelected: (i) => onSelected(HomeTab.values[i]),
        items: [
          PencilNavItem(PencilGlyph.mug, Strings.tabShelf),
          PencilNavItem(PencilGlyph.wishlistOutline, Strings.tabMissing),
          PencilNavItem(PencilGlyph.overview, Strings.navOverview),
        ],
      ),
    );
  }
}
