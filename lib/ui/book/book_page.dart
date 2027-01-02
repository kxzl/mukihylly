import 'dart:math' as math;

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../scene/scene_backdrop.dart';
import '../scene/scene_diorama.dart';
import '../scene/scene_front.dart';
import '../scene_scope.dart';
import '../ui_scale.dart';
import 'book_chrome.dart';
import 'book_gag.dart';
import 'bookplate.dart';
import 'book_preview.dart';
import 'book_print.dart';
import 'book_tabs.dart';
import 'lamp_pool.dart';
import 'paper_lift.dart';
import 'sky_sparkle.dart';
import 'paper_shadow.dart';
import 'stand_up.dart';

/// Where the back wall's hinge (the crease) sits at rest, as a share of the
/// page height (`BookTokens.crease*`). At text scale
/// `BookTokens.largeTextScale` and up every crease is the header band only.
enum BookCrease {
  /// Home Shelf.
  tall(BookTokens.creaseTall),

  /// Not yet owned and Overview.
  short(BookTokens.creaseShort),

  /// The Mug detail spread.
  spread(BookTokens.creaseSpread),

  /// Settings and its sub-pages.
  low(BookTokens.creaseLow);

  const BookCrease(this.fraction);

  final double fraction;
}

/// What a piece on a book page can read from its page ([BookPage.of]).
abstract class BookPageState {
  /// How far the stage has scrolled: the page's list offset, from 0 up to
  /// where the floor sheet reaches the header band (and at most
  /// `SceneDiorama.maxScroll`).
  ValueListenable<double> get scroll;

  /// 0 flat .. 1 standing: drives every [StandUp] of the page.
  Animation<double> get stand;

  /// The crease's y after the scroll, in page coordinates: where the floor
  /// sheet's top edge is now (for wall props).
  double get floorTop;

  /// The gag phase of the page's showing, 0 to 1 (`BookMotion.gagStart` to
  /// `gagEnd`): a [BookGag] pops in on it.
  Animation<double> get gagAnimation;

  /// The bottom of the header band in page coordinates: the floor sheet
  /// never goes above it.
  double get bandBottom;

  /// The page's stable id ([BookPage.pageKey]).
  String get pageKey;

  /// The gag spot picked for this showing of the page, or null for none.
  BookGagSpot? get gag;
}

/// A route whose page is live while it moves in (the paper slide): its
/// `BookPage` stands up during the move instead of after it.
abstract interface class StandsUpWhileMoving {}

/// One page of the book (owner decision D1): back to front, the page sheet
/// (paper with its [print]), the back wall with the session's scene, the
/// [wallProps] on the stage, the floor sheet with [slivers], the scene's
/// front strip, the gutter and page stack, the [header] and the [tabs].
///
/// It owns the scroll (one `CustomScrollView` of [slivers]; lists inside use
/// `SliverList.builder`), the stand-up of its pieces and the front strip's
/// extent. It pads the end of the floor itself, by the larger of the
/// tabs' room ([BookTabs.insetOf]) and the front strip's room
/// (`SceneFront.insetOf`): slivers add no bottom padding of their own. The
/// list itself ends above the keyboard.
///
/// Depth at rest: the crease is a valley fold (flat shadow bands on the floor
/// under it), two paper supports hold the wall up at its sides, and the
/// strips' shadows are strong enough to read.
///
/// End of the scroll: no stretch or glow ([PaperLiftScrollBehavior]); the
/// floor sheet lifts its free edge a few dp instead ([PaperLift]), with a flat
/// shadow under it, and settles in `AppMotion.liftSettle`. Reduced motion: a
/// hard stop.
///
/// Scroll: the floor sheet moves with the list and slides up over the stage
/// until it reaches the header band, its edge casting a flat shadow up; the wall moves at
/// `BookTokens.parallaxWall`, the wall props at `parallaxMid`. The stage stops
/// when the floor stops: a piece that went on alone would lift off the floor
/// and out of the picture's frame. Reduced motion: no parallax and no
/// stand-up.
///
/// Without a scene session above it (a widget test, the gallery) the wall is
/// a flat panel of the scene fallback colour.
class BookPage extends StatefulWidget {
  const BookPage({
    super.key,
    required this.pageKey,
    required this.crease,
    required this.slivers,
    this.header,
    this.wallProps = const [],
    this.print = BookPrint.floor,
    this.front = true,
    this.tabs,
    this.gagSpots = const [],
    this.bookplate,
    this.sky = false,
    this.compact = false,
    this.wideFloor = false,
  });

  /// True for a page of shelves: the slivers get the whole width of a wide
  /// page. Else they stand in a column of `BookTokens.floorColumn` at most.
  final bool wideFloor;

  /// For large text: the scene is the header band only, and the list ends
  /// above the tabs, so they never lie over a mug name.
  final bool compact;

  /// Stable id of the page: seeds its gags and its print.
  final String pageKey;

  final BookCrease crease;

  /// The floor content, printed flat. Lists use `SliverList.builder`.
  final List<Widget> slivers;

  /// Pinned on the wall: usually a [BookHeader] (sign, ribbon, dog-ear).
  final Widget? header;

  /// Extra stand-ups on the stage (frame trees, the big mug), laid out in a
  /// `Stack` the size of the page from its top to the crease: place them
  /// with `Positioned` or `Align`, standing on its bottom edge.
  final List<Widget> wallProps;

  final BookPrint print;

  /// Draw the scene's front strip in front of the floor. With [tabs] it is
  /// the whole front; on a page without tabs it is a low lip
  /// (`BookTokens.frontLip`) that no prop taller than it stands on.
  final bool front;

  /// The index tabs on Home, null elsewhere.
  final BookTabs? tabs;

  /// Where a critter may land on this page ([BookGag]).
  final List<BookGagSpot> gagSpots;

  /// A card that slides down from under the title sign when the page is
  /// pulled down at its top ([TopPull]), or null for none. It takes no touch.
  /// A page too short to scroll cannot be pulled, so it never shows there.
  final Widget? bookplate;

  /// True for a page whose sky answers a tap with a star ([SkySparkle]): the
  /// stretch of the page between the header and the crease. Five taps within
  /// 6 s send a shooting star across.
  final bool sky;

  /// The page around [context]. Needs a [BookPage] above it.
  static BookPageState of(BuildContext context) {
    final state = maybeOf(context);
    assert(state != null, 'No BookPage above this context');
    return state!;
  }

  /// The page around [context], or null.
  static BookPageState? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_BookPageScope>()?.state;

  /// The page around [context], and [context] builds again when the header
  /// turns out to have another height: for a piece that must fit under it.
  static BookPageState watchHeader(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_BookPageScope>()!.state;

  @override
  State<BookPage> createState() => _BookPageState();
}

class _BookPageScope extends InheritedWidget {
  const _BookPageScope({
    required this.state,
    required this.headerHeight,
    required super.child,
  });

  final _BookPageState state;

  final double headerHeight;

  @override
  bool updateShouldNotify(_BookPageScope oldWidget) =>
      headerHeight != oldWidget.headerHeight;
}

class _BookPageState extends State<BookPage>
    with TickerProviderStateMixin
    implements BookPageState {
  late final ScrollController _controller = ScrollController(
    initialScrollOffset: BookPreview.scroll,
  )..addListener(_onScroll);
  late final ValueNotifier<double> _scroll = ValueNotifier(
    SceneDiorama.clampScroll(BookPreview.scroll),
  );

  /// [_scroll] as the stage sees it: it stops where the floor sheet does.
  late final ValueNotifier<double> _stage = ValueNotifier(_scroll.value);

  /// The paper lift at the end of the scroll: it only repaints the floor
  /// sheet and moves the list's transform.
  late final PaperLift _lift = PaperLift(this);

  /// The pull past the top, for the bookplate.
  late final TopPull _pull = TopPull();

  /// The taps on the sky, for [BookPage.sky].
  late final SkyTaps _sky = SkyTaps();

  /// The page's own run, from its stand-up to the end of its gag, when no
  /// page change drives it (a pushed page, after its turn).
  late final AnimationController _own = AnimationController(
    vsync: this,
    duration: const Duration(
      milliseconds: BookMotion.gagEnd - BookMotion.standStart,
    ),
  );
  late final Animation<double> _ownStand = CurvedAnimation(
    parent: _own,
    curve: const Interval(
      0,
      (BookMotion.standEnd - BookMotion.standStart) /
          (BookMotion.gagEnd - BookMotion.standStart),
    ),
  );
  late final Animation<double> _ownGag = CurvedAnimation(
    parent: _own,
    curve: const Interval(
      (BookMotion.gagStart - BookMotion.standStart) /
          (BookMotion.gagEnd - BookMotion.standStart),
      1,
    ),
  );
  final SceneFrontExtent _extent = SceneFrontExtent();
  final ValueNotifier<double> _tabsInset = ValueNotifier(0);
  final GlobalKey _headerKey = GlobalKey();
  final GlobalKey _tabsKey = GlobalKey();

  /// Keeps the list (its place, a filter, a field being typed in) when
  /// folding the phone turns [BookPage.compact] on or off.
  final GlobalKey _listKey = GlobalKey();

  /// The page width of the last layout, 0 before the first.
  double _width = 0;

  BookStandDriver? _driver;
  Animation<double>? _waiting;

  /// True when the page's route is a [StandsUpWhileMoving] one.
  bool _standsWhileMoving = false;
  Animation<double>? _covered;

  /// The page folds flat under a page pushed over it (the route's
  /// secondary animation), and stands up again when that page is popped.
  Animation<double>? _fold;

  /// The curve under [_fold]: it listens to the route, so it is disposed
  /// when the fold ends.
  CurvedAnimation? _foldCurve;
  bool _started = false;

  /// Whether this page is the one shown (its tickers on), as of the last
  /// dependency change.
  bool _shown = true;
  double _headerHeight = BookTokens.headerGuess;
  double _crease = 0;
  double _band = 0;
  BookGagSpot? _gag;
  int _seenTurn = -1;

  @override
  ValueListenable<double> get scroll => _stage;

  @override
  Animation<double> get stand => _fold ?? _driver?.stand ?? _ownStand;

  /// True while [stand] runs from 1 to 0. On the way back from a push the
  /// page stands up as on a page change (`standInterval`), not as its fold
  /// played backwards.
  bool get _folding => _fold != null && _coverFolds;

  /// False once the page pushed over this one goes back (a pop).
  bool _coverFolds = true;

  @override
  Animation<double> get gagAnimation => _driver?.gag ?? _ownGag;

  @override
  double get floorTop => _crease - _stage.value;

  @override
  double get bandBottom => _band;

  @override
  String get pageKey => widget.pageKey;

  @override
  BookGagSpot? get gag => _gag;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final driver = BookStandDriver.maybeOf(context);
    if (driver != null && !identical(driver.stand, _driver?.stand)) {
      // Shown again by a page change: maybe a critter this time.
      _pickGag();
    }
    _driver = driver;
    // Only the shown page sets the scene's scroll (a warm build of a hidden
    // page must not move it); a page shown again by a change sets it anew.
    final shown = TickerMode.valuesOf(context).enabled;
    if (shown && (!_shown || !_started)) {
      context.getInheritedWidgetOfExactType<SceneScope>()?.session.scroll =
          _stage.value;
    }
    _shown = shown;
    final route = ModalRoute.of(context);
    final covered = route?.secondaryAnimation;
    if (!identical(covered, _covered)) {
      _covered?.removeStatusListener(_onCovered);
      _covered = covered?..addStatusListener(_onCovered);
    }
    if (_started) return;
    _started = true;
    _pickGag();
    final animation = route?.animation;
    // A route pushed with a Hero (the mug flight) builds its first frame
    // offstage, and its animation then reads completed: wait for the real
    // one (the proxy reports it) instead of standing at once.
    if (AppMotion.of(context).reduced ||
        animation == null ||
        (animation.status == AnimationStatus.completed && !route!.offstage)) {
      _own.value = 1;
    } else if ((_standsWhileMoving = route is StandsUpWhileMoving) &&
        animation.status == AnimationStatus.forward) {
      // A live page sliding in stands up as it comes: the whole push stays
      // within its slide.
      _own.forward();
    } else {
      // Pieces lie flat while the page moves in, then stand up.
      _waiting = animation..addStatusListener(_onRoute);
    }
  }

  void _pickGag() {
    final turn = BookGag.turns;
    if (turn == _seenTurn) return;
    _seenTurn = turn;
    _gag = BookGag.pick(widget.pageKey, turn, widget.gagSpots);
  }

  void _onRoute(AnimationStatus status) {
    final starts =
        status == AnimationStatus.completed ||
        (status == AnimationStatus.forward && _standsWhileMoving);
    if (!starts) return;
    _waiting?.removeStatusListener(_onRoute);
    _waiting = null;
    if (mounted) _own.forward();
  }

  /// A page is pushed over this one (forward) or popped off it (reverse,
  /// then dismissed): fold flat in the first half of its turn, stand up
  /// again in the last half of the way back.
  void _onCovered(AnimationStatus status) {
    if (!mounted || AppMotion.of(context).reduced) return;
    final covered = _covered;
    if (covered == null) return;
    // A kept page that is not shown (its tickers off) does not fold.
    if (_fold == null && !_shown) return;
    if (status == AnimationStatus.dismissed) {
      if (_fold != null) setState(_dropFold);
    } else if (_fold != null) {
      final folds = status != AnimationStatus.reverse;
      if (folds != _coverFolds) setState(() => _coverFolds = folds);
    } else {
      setState(() {
        final curve = _foldCurve = CurvedAnimation(
          parent: covered,
          curve: const Interval(0, BookMotion.coverFold),
        );
        _fold = ReverseAnimation(curve);
      });
    }
  }

  void _dropFold() {
    _foldCurve?.dispose();
    _foldCurve = null;
    _fold = null;
    _coverFolds = true;
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final at = SceneDiorama.clampScroll(_controller.position.pixels);
    _scroll.value = at;
    _moveStage();
    // A kept page behind the shown one does not move the scene.
    if (!_shown) return;
    context.getInheritedWidgetOfExactType<SceneScope>()?.session.scroll =
        _stage.value;
  }

  /// The floor has `_crease - _band` to rise before it stops at the band.
  void _moveStage() =>
      _stage.value = math.min(_scroll.value, math.max(0.0, _crease - _band));

  /// Reads the header and the tabs after layout; a header of another height
  /// rebuilds the page once. A box that is marked for layout again by now
  /// (a language change in the same frame) is read on the next frame
  /// instead: its size is stale, and reading it asserts.
  void _measure(Duration _) {
    if (!mounted) return;
    final tabs = _heightOf(_tabsKey);
    final header = _heightOf(_headerKey);
    if (tabs == _stale || header == _stale) {
      WidgetsBinding.instance
        ..addPostFrameCallback(_measure)
        ..ensureVisualUpdate();
      return;
    }
    final t = tabs ?? 0;
    if ((t - _tabsInset.value).abs() > 0.5) _tabsInset.value = t;
    if (header != null && (header - _headerHeight).abs() > 0.5) {
      setState(() => _headerHeight = header);
    }
  }

  /// A phone folded or unfolded, or a tablet turned: other rows, so the same
  /// offset is another mug. Goes to the same share of the new list.
  void _keepPlace(double width) {
    final from = _width;
    _width = width;
    if (from == 0 || from == width || !_controller.hasClients) return;
    final at = _controller.position;
    if (!at.hasContentDimensions || at.maxScrollExtent <= 0) return;
    if (at.pixels <= 0) return;
    final share = at.pixels / at.maxScrollExtent;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      final now = _controller.position;
      now.jumpTo((share * now.maxScrollExtent).clamp(0, now.maxScrollExtent));
    });
  }

  /// Marks a box whose size cannot be read yet.
  static const double _stale = -1;

  /// The laid-out height of the box under [key], null when there is none,
  /// or [_stale] when it waits for layout.
  static double? _heightOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    var needsLayout = false;
    assert(() {
      needsLayout = box.debugNeedsLayout;
      return true;
    }());
    return needsLayout ? _stale : box.size.height;
  }

  @override
  void dispose() {
    _waiting?.removeStatusListener(_onRoute);
    _covered?.removeStatusListener(_onCovered);
    _dropFold();
    _controller.dispose();
    _scroll.dispose();
    _stage.dispose();
    _own.dispose();
    _lift.dispose();
    _pull.dispose();
    _sky.dispose();
    _extent.dispose();
    _tabsInset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback(_measure);
    final colors = context.appColors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final padding = MediaQuery.paddingOf(context);
    final large = UiScale.textFactorOf(context) >= BookTokens.largeTextScale;
    final reduced = AppMotion.of(context).reduced;
    final scene = SceneBackdrop.canShow(context);
    final clear = context.pencil.clear;
    final front = widget.front && scene;
    // No print behind the words in the clear look.
    final print = clear ? BookPrint.plain : widget.print;
    final gutter = BookGutter.width;
    // The tabs are a short strip that floats above the system bar: the list
    // ends just above the strip's drawn lower edge, so no mug or name shows
    // under it.
    final under = widget.tabs == null || widget.compact
        ? 0.0
        : padding.bottom + BookTokens.stripFloat + BookTokens.stripEdge;
    // It also ends at the keyboard: a field is brought into view only if the
    // list's own foot is above the keys.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final scroll = reduced ? null : _stage;
    final body = LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _keepPlace(size.width);
        final wide = size.width >= BookTokens.wideFrom;
        // A phone on its side with the keyboard up: the sign and Back leave,
        // so the field being typed in has the room. They are back with the
        // keyboard gone.
        final low =
            keyboard > 0 &&
            size.width > size.height &&
            size.height - keyboard < BookTokens.lowWindow;
        final band = low
            ? padding.top
            : padding.top + _headerHeight + BookTokens.headerBandGap;
        // The crease stays where it was with the header there, so the print
        // under it does not move on the screen.
        final rest = padding.top + _headerHeight + BookTokens.headerBandGap;
        // A phone on its side has no height for the picture over the tabs. A
        // page without them (a mug) keeps its stage.
        final short = widget.tabs != null && BookTokens.isLow(size);
        final crease = large || short || widget.compact
            ? rest
            : math.max(rest, widget.crease.fraction * size.height);
        _crease = crease;
        _band = band;
        // The floor's room may have changed under a scrolled page (the header
        // measured, the phone turned). Not during the build.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _moveStage();
        });
        // The wall panel inside the stage box (the page from its top to the
        // crease). The wall, the strips and the front all lay out at the full
        // page width and only clip to the panel: that is the width
        // `ScenePrecache.warmStart` decodes at, so a cold start draws them in
        // its first frame. Never size a scene layer to the panel.
        final wall = Rect.fromLTRB(
          gutter + BookTokens.wallInset,
          padding.top + BookTokens.wallTop,
          size.width - BookTokens.stackEdge - BookTokens.wallInset,
          crease,
        );
        final list = KeyedSubtree(
          key: _listKey,
          child: _list(
            context,
            crease - band,
            math.max(keyboard, under),
            math.max(0, (size.width - BookTokens.floorColumn) / 2),
          ),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            // 1. The page sheet.
            CustomPaint(painter: BookPrintPainter(print, dark: dark)),
            // 2. The back wall: the sky, clipped to the panel.
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: crease,
              child: _Parallax(
                scroll: scroll,
                factor: BookTokens.parallaxWall,
                child: StandUp(
                  depth: BookDepth.wall,
                  shadow: const PaperShadow.none(),
                  child: _Wall(panel: wall, scene: scene),
                ),
              ),
            ),
            // 3. The scene strips stand in front of it, bases on the crease
            //    (each one a StandUp with its own parallax and shadow).
            if (scene)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: crease,
                child: SceneBackdrop(
                  layers: front || wide
                      ? SceneLayers.strips
                      : SceneLayers.allStrips,
                  wholeIfTall: !wide,
                  scroll: scroll,
                ),
              ),
            // Wall props on the stage.
            if (widget.wallProps.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: crease,
                child: _Parallax(
                  scroll: scroll,
                  factor: BookTokens.parallaxMid,
                  child: Stack(
                    fit: StackFit.expand,
                    children: widget.wallProps,
                  ),
                ),
              ),
            // The stars of a tap on the sky.
            if (widget.sky)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: crease,
                child: SkySparkle(taps: _sky),
              ),
            // 4. The floor sheet and 5. the slivers printed and standing on it.
            //    The sheet starts `sheetEdgeShadow` above the band: its edge
            //    casts a flat shadow up onto the stage when it is scrolled.
            Positioned(
              left: 0,
              right: 0,
              top: band - BookTokens.sheetEdgeShadow,
              bottom: 0,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: FloorSheetPainter(
                    scroll: _scroll,
                    gap: crease - band,
                    lead: BookTokens.sheetEdgeShadow,
                    paper: colors.paper,
                    line: colors.pencil,
                    shadow: dark
                        ? BookTokens.creaseBandNight
                        : PaperShadow.colorOf(colors.inkFixed, dark: false),
                    lift: _lift,
                    print: BookPrintPainter(print, dark: dark),
                    pool: dark && !clear,
                    above: band - BookTokens.sheetEdgeShadow,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: band,
              bottom: 0,
              child: ValueListenableBuilder<double>(
                valueListenable: _tabsInset,
                builder: (context, tabs, child) => Padding(
                  padding: EdgeInsets.only(
                    bottom: math.max(keyboard, widget.compact ? tabs : under),
                  ),
                  child: child,
                ),
                child: PaperLiftSkew(
                  lift: _lift,
                  width: size.width,
                  child: front && !widget.compact
                      ? SceneFrontInset(extent: _extent, child: list)
                      : list,
                ),
              ),
            ),
            // 6. The front strip: fixed, no taps.
            if (front)
              Positioned.fill(
                child: SceneFront(
                  extent: _extent,
                  // Index tabs hide the foot of the page on Home; a page
                  // without them gets a low lip that never covers print.
                  lip: widget.tabs == null ? BookTokens.frontLip : null,
                ),
              ),
            // Paper behind the status bar: scenery that moves up when the
            // page is scrolled stops here, so the icons stay readable.
            if (padding.top > 0)
              Positioned(
                key: const ValueKey('status-bar-paper'),
                left: 0,
                right: 0,
                top: 0,
                height: padding.top,
                child: IgnorePointer(
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minHeight: size.height,
                      maxHeight: size.height,
                      // The print is only its marks: the paper goes under.
                      child: ColoredBox(
                        color: colors.paper,
                        child: CustomPaint(
                          size: size,
                          painter: BookPrintPainter(widget.print, dark: dark),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            // 7. Book chrome.
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: gutter,
              child: const BookGutter(),
            ),
            PageStackEdge(bottom: widget.tabs != null),
            // The bookplate slides out from under the header, above the wall
            // and the floor, and never over the header's own buttons.
            if (widget.bookplate != null)
              Positioned(
                left: gutter,
                right: BookTokens.stackEdge,
                top: padding.top + _headerHeight,
                child: PullReveal(pull: _pull, child: widget.bookplate!),
              ),
            // The header starts at the page's edge, over the gutter: the Back
            // corner is the corner of the screen ([BookHeader]).
            if (widget.header != null)
              Positioned(
                left: 0,
                right: BookTokens.stackEdge,
                top: padding.top,
                child: Offstage(
                  offstage: low,
                  child: KeyedSubtree(key: _headerKey, child: widget.header!),
                ),
              ),
            if (widget.tabs != null)
              Positioned(
                left: gutter,
                right: BookTokens.stackEdge,
                bottom: 0,
                child: KeyedSubtree(key: _tabsKey, child: widget.tabs!),
              ),
          ],
        );
      },
    );
    return _BookPageScope(
      state: this,
      headerHeight: _headerHeight,
      child: BookStandUpScope(
        stand: stand,
        folding: _folding,
        child: BookTabsInset(
          inset: _tabsInset,
          child: BookGagScope(
            gag: _gag,
            child: Scaffold(
              resizeToAvoidBottomInset: false,
              backgroundColor: colors.paper,
              body: body,
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context, double gap, double under, double side) {
    final motion = AppMotion.of(context);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (widget.bookplate != null) _pull.handle(n);
        return _lift.handle(n, motion);
      },
      // A list that gets shorter than the scroll moves back without telling
      // the controller's listeners.
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) {
          if (n.depth == 0) _onScroll();
          return false;
        },
        child: CustomScrollView(
          controller: _controller,
          // Also set here, not only on the app: the page is safe under any
          // host `MaterialApp` (tests, the gallery). It replaces an ambient
          // `ScrollConfiguration` for this list.
          scrollBehavior: const PaperLiftScrollBehavior(),
          slivers: [
            SliverToBoxAdapter(
              // The sky: a tap here (nothing else is under it) lights a star.
              child: widget.sky
                  ? GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      onTapUp: (d) => _sky.tap(d.globalPosition),
                      child: SizedBox(height: gap),
                    )
                  : SizedBox(height: gap),
            ),
            // Never a choice by width: a fold would rebuild the list anew.
            if (widget.wideFloor)
              ...widget.slivers
            else
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: side),
                sliver: SliverMainAxisGroup(slivers: widget.slivers),
              ),
            SliverToBoxAdapter(
              child: Builder(
                builder: (context) => SizedBox(
                  // A compact list already ends above the tabs.
                  height:
                      (widget.compact
                          ? 0
                          : math.max(
                              0,
                              math.max(
                                    BookTabs.insetOf(context),
                                    SceneFront.insetOf(context),
                                  ) -
                                  under,
                            )) +
                      AppSpacing.l,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Moves [child] up by [factor] of the clamped [scroll]. Only the transform
/// changes on a scroll; [child] is not rebuilt.
class _Parallax extends StatelessWidget {
  const _Parallax({
    required this.scroll,
    required this.factor,
    required this.child,
  });

  final ValueListenable<double>? scroll;
  final double factor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = scroll;
    if (s == null) return child;
    return ValueListenableBuilder<double>(
      valueListenable: s,
      child: child,
      builder: (context, offset, child) => Transform.translate(
        offset: Offset(0, -SceneDiorama.clampScroll(offset) * factor),
        child: child,
      ),
    );
  }
}

/// The back wall: the session's sky clipped hard-edged to [panel] (a
/// rect in the stage box), with a pencil outline over the cut. Without a
/// scene it is a flat panel of the scene fallback colour.
class _Wall extends StatelessWidget {
  const _Wall({required this.panel, required this.scene});

  final Rect panel;
  final bool scene;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return RepaintBoundary(
      child: CustomPaint(
        foregroundPainter: _WallEdgePainter(colors.pencil, panel),
        child: ClipRect(
          clipper: _PanelClip(panel),
          child: scene
              ? const SceneBackdrop(layers: SceneLayers.wall)
              : ColoredBox(color: colors.sceneFallback),
        ),
      ),
    );
  }
}

class _PanelClip extends CustomClipper<Rect> {
  const _PanelClip(this.panel);

  final Rect panel;

  @override
  Rect getClip(Size size) => panel;

  @override
  bool shouldReclip(_PanelClip oldClipper) => oldClipper.panel != panel;
}

class _WallEdgePainter extends CustomPainter {
  _WallEdgePainter(this.line, this.panel);

  final Color line;
  final Rect panel;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      panel,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = PencilTokens.frameLineWidth
        ..color = line,
    );
  }

  @override
  bool shouldRepaint(_WallEdgePainter old) =>
      old.line != line || old.panel != panel;
}

/// The floor sheet: calm paper from the crease down, with a pencil line on
/// the crease. Its top is [gap] below the header band at rest and comes up
/// with the [scroll], stopping at the band. Repaints on a scroll, never
/// rebuilds.
///
/// At rest the crease is a valley fold: two flat shadow bands under the
/// line (`BookTokens.creaseBand`, then a stepped half-alpha band). As the
/// floor slides up over the stage (the first `BookTokens.sheetEdgeRamp` dp
/// of scroll) the bands fade and the line thickens to a sheet edge that
/// casts a flat shadow up onto the stage (`BookTokens.sheetEdgeShadow`).
/// All flat rects at the [shadow] colour: no blur, no layer.
///
/// The painter's box starts [lead] above the sheet's resting top limit (the
/// header band), the room for that edge shadow.
class FloorSheetPainter extends CustomPainter {
  FloorSheetPainter({
    required this.scroll,
    required this.gap,
    required this.paper,
    required this.line,
    required this.shadow,
    this.lead = 0,
    this.print,
    this.lift,
    this.pool = false,
    this.above = 0,
  }) : super(repaint: lift == null ? scroll : Listenable.merge([scroll, lift]));

  /// The paper lift at the end of the scroll ([PaperLift]): the whole sheet
  /// is skewed about its left edge, so its free edge rises or sinks by up to
  /// `BookTokens.liftRise` dp, and the flat shadow under that edge grows by
  /// up to `BookTokens.liftShadow` dp. Null for none.
  final ValueListenable<double>? lift;

  /// The evening's lamp pool on the sheet. It stays where it is on the page
  /// while the sheet scrolls over it.
  final bool pool;

  /// The page above this painter's box, to place the [pool] on the page.
  final double above;

  /// The print on the floor paper, drawn in the floor's rect.
  final CustomPainter? print;

  final ValueListenable<double> scroll;
  final double gap;
  final Color paper;
  final Color line;

  /// The flat shadow ink, already at the page's shadow alpha.
  final Color shadow;

  /// The room above the sheet's highest top, for its edge shadow.
  final double lead;

  /// How far the crease has turned into a sheet edge, 0 to 1.
  static double edgeAt(double scroll) =>
      (scroll / BookTokens.sheetEdgeRamp).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final top = lead + math.max(0.0, gap - scroll.value);
    final edge = edgeAt(scroll.value);
    final lifted = lift?.value ?? 0;
    if (lifted != 0) {
      canvas.save();
      canvas.transform(PaperLift.skewOf(lifted, size.width).storage);
    }
    final sheet = Rect.fromLTRB(0, top, size.width, size.height);
    canvas.drawRect(sheet, Paint()..color = paper);
    if (pool) {
      canvas.save();
      canvas.clipRect(sheet, doAntiAlias: false);
      canvas.translate(0, -above);
      paintLampPool(canvas, Size(size.width, size.height + above));
      canvas.restore();
    }
    final p = print;
    if (p != null) {
      canvas.save();
      canvas.clipRect(sheet, doAntiAlias: false);
      canvas.translate(0, top);
      p.paint(canvas, Size(size.width, size.height - top));
      canvas.restore();
    }
    if (shadow.a > 0) {
      final valley = 1 - edge;
      if (valley > 0) {
        canvas.drawRect(
          Rect.fromLTWH(0, top, size.width, BookTokens.creaseBand),
          Paint()..color = _scaled(valley),
        );
        canvas.drawRect(
          Rect.fromLTWH(
            0,
            top + BookTokens.creaseBand,
            size.width,
            BookTokens.creaseBandStep,
          ),
          Paint()..color = _scaled(valley * BookTokens.creaseBandStepAlpha),
        );
      }
      // The lifted edge casts a flat shadow: above the sheet's top edge
      // when the page was pulled at the top, under its foot at the bottom.
      final raise = lifted.abs() * BookTokens.liftShadow;
      if (edge > 0 || lifted > 0) {
        final reach = BookTokens.sheetEdgeShadow + (lifted > 0 ? raise : 0);
        canvas.drawRect(
          Rect.fromLTRB(0, top - reach, size.width, top),
          Paint()..color = _scaled(lifted > 0 ? math.max(edge, lifted) : edge),
        );
      }
      if (lifted < 0) {
        canvas.drawRect(
          Rect.fromLTWH(0, size.height, size.width, raise),
          Paint()..color = _scaled(1),
        );
      }
    }
    canvas.drawLine(
      Offset(0, top),
      Offset(size.width, top),
      Paint()
        ..strokeWidth =
            PencilTokens.lineWidth +
            (BookTokens.sheetEdgeLine - PencilTokens.lineWidth) * edge
        ..color = line,
    );
    if (lifted != 0) canvas.restore();
  }

  Color _scaled(double share) => shadow.withValues(alpha: shadow.a * share);

  @override
  bool shouldRepaint(FloorSheetPainter old) =>
      old.scroll != scroll ||
      old.gap != gap ||
      old.paper != paper ||
      old.line != line ||
      old.shadow != shadow ||
      old.lead != lead ||
      old.lift != lift ||
      old.pool != pool ||
      old.above != above;
}
