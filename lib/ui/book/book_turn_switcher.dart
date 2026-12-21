import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../motion/motion_pose.dart';
import '../motion/motion_pose_box.dart';
import '../motion/page_curl.dart';
import '../motion/page_drag.dart';
import 'book_gag.dart';
import 'book_preview.dart';
import 'stand_up.dart';

/// Home's in-place page change between [count] pages (owner decision D3).
/// Every page is kept once built (`Offstage` and `TickerMode`), so its
/// scroll, search and filters survive a change. The pages not shown yet are
/// built offstage one at a time while the app is idle (when a
/// `BookMotion.warmIdle` timer fires with no frame scheduled and nothing
/// ticking), so a first visit turns like any other. Only the shown page flies
/// heroes and takes keyboard focus.
///
/// **One turn, two drivers.** The spine is on the left. Of the two pages of a
/// change, the lower one is the leaf that turns (`PageCurl`): going forward it
/// turns away over the higher one, going back it returns from the left and
/// lies down on it. `_fold` says how far: 0 flat, 1 turned away.
///
/// - By a new [index] (a tab, Back): a timed turn of `BookMotion.curlEnd`. Its
///   clock starts on the frame after the one that lays out the new page, so a
///   slow first build delays the turn and does not eat into it. Going forward,
///   the new page stands up under the leaf in `BookMotion.standStart` ..
///   `standEnd` ([BookStandDriver]); going back it comes in standing.
/// - By a finger ([onTurned] set, see [PageDrag] for when): the leaf follows
///   it, and falls to one side on a spring when it lets go. [onTurned] is
///   called right then, not when the page lands, so the tabs show the new page
///   at once.
///
/// A touch on a running turn stops the page under the finger. Lifted again
/// without a drag it was a tap: it does its work on the shown page and the
/// turn runs on. The shown page takes taps at any time, at its resting place;
/// the other page takes none.
///
/// **What is painted.** Nothing is built or laid out while the page moves. The
/// page below is live. The leaf is one picture of the screen, taken once; but
/// while a finger holds it and something still moves (a pressed mug springs
/// back, a pet stretches) it is drawn live, so nothing freezes half way.
///
/// Reduced motion: the new page fades in over `BookMotion.reducedFade`. A
/// swipe changes the page when the finger lifts; nothing follows the finger.
class BookTurnSwitcher extends StatefulWidget {
  const BookTurnSwitcher({
    super.key,
    required this.index,
    required this.count,
    required this.builder,
    this.onTurned,
  });

  /// The page shown.
  final int index;

  /// The number of pages.
  final int count;

  /// Builds page `i`, usually a `BookPage`.
  final IndexedWidgetBuilder builder;

  /// A finger turned to page `i`: give it back as [index]. Null: no page
  /// follows a finger.
  final ValueChanged<int>? onTurned;

  @override
  State<BookTurnSwitcher> createState() => _BookTurnSwitcherState();
}

class _BookTurnSwitcherState extends State<BookTurnSwitcher>
    with TickerProviderStateMixin {
  /// The time since a timed change began: the stand-up, the gag and the
  /// reduced-motion fade.
  late final AnimationController _clock =
      AnimationController(vsync: this, duration: BookMotion.duration, value: 1)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _landIfDone();
        });

  /// How far the leaf is turned: 0 flat, 1 away.
  late final AnimationController _fold = AnimationController(vsync: this);
  final ValueNotifier<CurlGrip> _grip = ValueNotifier(const CurlGrip());

  final SnapshotController _picture = SnapshotController();

  /// The controller of every page that is not the leaf: never a picture.
  final SnapshotController _still = SnapshotController();

  late final Animation<double> _stand = CurvedAnimation(
    parent: _clock,
    curve: BookMotion.phase(BookMotion.standStart, BookMotion.standEnd),
  );
  late final Animation<double> _gag = CurvedAnimation(
    parent: _clock,
    curve: BookMotion.phase(BookMotion.gagStart, BookMotion.gagEnd),
  );

  /// Standing all along, but not the value of a page at rest, so a page that
  /// comes in on it knows it is shown anew (it may pick a critter).
  final Animation<double> _standing = ProxyAnimation(kAlwaysCompleteAnimation);

  late final Set<int> _built = {widget.index};

  /// The pages as last built by the parent. A turn switches their modes only:
  /// with the same widget no page builds again.
  final Map<int, Widget> _pages = {};

  /// The page shown. It is ahead of `widget.index` only until the parent has
  /// answered [BookTurnSwitcher.onTurned].
  late int _index = widget.index;

  /// The page that turns, while a change runs, and the one below it (null
  /// when the book ends there).
  int? _leaf;
  int? _under;

  /// The page that was not shown when the change began.
  int? _incoming;

  /// The page shown when a finger began the change, null for a timed one.
  int? _swipedFrom;

  /// True while the running change is the reduced-motion fade.
  bool _reduced = false;

  /// True from a timed change's first frame until its clock starts.
  bool _waiting = false;

  /// Counts the runs of the leaf, so a run that was taken over does not land.
  int _run = 0;

  // The finger.
  Offset _down = Offset.zero;
  double _dragFrom = 0;
  int _way = 0;
  bool _dragging = false;

  /// Where a finger stopped the running leaf, null when none holds it.
  double? _held;

  /// Waits for the app to be idle before the next page is built offstage.
  Timer? _warm;

  @override
  void initState() {
    super.initState();
    final from = BookPreview.turnFrom;
    if (from != null &&
        from != widget.index &&
        from >= 0 &&
        from < widget.count) {
      // The preview freezes one frame of a change into this page.
      BookPreview.turnFrom = null;
      final t = BookPreview.turnT.clamp(0.0, 1.0);
      if (t < 1) {
        _begin(from, _index);
        _clock.value = t;
        final e = BookMotion.curlCurve.transform(t);
        _fold.value = _index > from ? e : 1 - e;
        _picture.allowSnapshotting = true;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _warmLater());
  }

  /// The first page not built yet, or null when all are.
  int? get _cold {
    for (var i = 0; i < widget.count; i++) {
      if (!_built.contains(i)) return i;
    }
    return null;
  }

  /// Builds the next cold page once the app has been idle for
  /// `BookMotion.warmIdle`: no frame pending, nothing animating, no change
  /// running. One page per idle slot, so no single frame builds them all.
  void _warmLater() {
    _warm?.cancel();
    if (!mounted || _cold == null) return;
    _warm = Timer(const Duration(milliseconds: BookMotion.warmIdle), () {
      if (!mounted) return;
      final scheduler = SchedulerBinding.instance;
      final next = _cold;
      if (next == null) return;
      if (scheduler.hasScheduledFrame ||
          scheduler.transientCallbackCount > 0 ||
          _leaf != null) {
        _warmLater();
        return;
      }
      setState(() => _built.add(next));
      scheduler.addPostFrameCallback((_) => _warmLater());
    });
  }

  @override
  void didUpdateWidget(BookTurnSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    _pages.clear();
    if (widget.index != _index) _turnTo(widget.index);
  }

  /// Sets up a change between the shown page [from] and [to].
  void _begin(int from, int to) {
    BookGag.turns++;
    _built.add(to);
    _incoming = to;
    _leaf = math.min(from, to);
    _under = math.max(from, to);
    _fold.value = from == _leaf ? 0 : 1;
    _grip.value = const CurlGrip();
  }

  /// The timed change to page [to]. The caller builds after it.
  void _turnTo(int to) {
    // It takes the page from a finger that has it.
    _dragging = false;
    _held = null;
    if (!_reduced && !_waiting && (to == _leaf || to == _under)) {
      // Back to the other page of the running change: from where it is.
      _index = to;
      _swipedFrom = null;
      _runTimed();
      return;
    }
    if (_leaf != null) _reset();
    final from = _index;
    _index = to;
    _begin(from, to);
    _reduced = AppMotion.of(context).reduced;
    _clock.duration = _reduced
        ? const Duration(milliseconds: BookMotion.reducedFade)
        : BookMotion.duration;
    // This frame shows the change at 0. The clock starts after the frame is
    // laid out, so the time this frame takes (a page built for the first
    // time) is not part of the change.
    _clock.value = 0;
    _picture.allowSnapshotting = !_reduced;
    _waiting = true;
    final run = ++_run;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || run != _run || !_waiting) return;
      _waiting = false;
      _clock.forward(from: 0);
      if (!_reduced) _runTimed();
    });
  }

  double get _target => _index == _leaf ? 0 : 1;

  void _runTimed() {
    final left = (_target - _fold.value).abs();
    _land(
      _fold.animateTo(
        _target,
        duration: Duration(milliseconds: (BookMotion.curlEnd * left).round()),
        curve: BookMotion.curlCurve,
      ),
    );
  }

  /// Lets the leaf fall to its side, from [speed] (turns per second).
  void _fall(double speed) {
    _land(
      _fold.animateWith(
        SpringSimulation(
          PageDrag.spring,
          _fold.value,
          _target,
          speed,
          tolerance: const Tolerance(distance: 0.002, velocity: 0.02),
        ),
      ),
    );
  }

  void _land(TickerFuture run) {
    final mine = ++_run;
    run.then((_) {
      if (mounted && mine == _run) _landIfDone();
    });
  }

  /// Ends the change once the leaf lies and the new page stands.
  void _landIfDone() {
    if (_leaf == null || _dragging || _held != null || _waiting) return;
    if (_fold.isAnimating || (_clock.isAnimating && _index == _incoming)) {
      return;
    }
    if (_swipedFrom != null && _swipedFrom != _index) {
      unawaited(HapticFeedback.selectionClick());
    }
    setState(_reset);
  }

  void _reset() {
    _run++;
    _leaf = _under = _incoming = _swipedFrom = null;
    _waiting = false;
    _picture.allowSnapshotting = false;
    _fold.stop();
    _clock.value = 1;
  }

  // ---- the finger ----

  /// Not in the strips at the sides that belong to the system's Back gesture.
  bool _canStart(Offset at) {
    final edges = MediaQuery.systemGestureInsetsOf(context);
    return at.dx >= edges.left && at.dx <= context.size!.width - edges.right;
  }

  void _onDown(DragDownDetails details) {
    _down = details.localPosition;
    // Nothing to hold at the end of the book: that corner just drops.
    if (_under == null || _reduced || _waiting || !_fold.isAnimating) return;
    _run++;
    _fold.stop();
    _held = _fold.value;
  }

  /// It was a tap, a scroll or a long press: the turn runs on.
  void _onCancel() {
    if (_held == null) return;
    _held = null;
    // The shown page must answer the finger: no picture of it.
    if (_leaf == _index) _picture.allowSnapshotting = false;
    _fall(0);
  }

  void _onStart(DragStartDetails details) {
    _dragFrom = details.localPosition.dx;
    _way = _dragFrom < _down.dx ? 1 : -1;
    if (_held != null) {
      _swipedFrom ??= _index;
      _dragging = true;
      return;
    }
    if (_leaf != null) {
      if (_under != null) return;
      _reset();
    }
    _dragging = true;
    _reduced = AppMotion.of(context).reduced;
    if (_reduced) return;
    _swipedFrom = _index;
    final to = _index + _way;
    if (to >= 0 && to < widget.count) {
      setState(() => _begin(_index, to));
    } else {
      // The book ends here: the corner gives a little.
      setState(() {
        _leaf = _index;
        _fold.value = 0;
      });
    }
  }

  void _onUpdate(DragUpdateDetails details) {
    if (!_dragging || _reduced) return;
    final size = context.size!;
    final at = details.localPosition;
    final gone = at.dx - _dragFrom;
    final held = _held;
    if (held != null) {
      _fold.value = (held - gone / size.width).clamp(0.0, 1.0);
      return;
    }
    // The travel in the direction of the turn; never past the start.
    final along = math.max(0.0, -gone * _way);
    final top = _down.dy < size.height * PageDrag.topShare;
    if (_under == null) {
      final give = _way > 0 ? PageDrag.giveAfter : PageDrag.giveBefore;
      _grip.value = CurlGrip(lift: PageDrag.giveLift, top: top);
      _fold.value = give * (1 - math.exp(-2 * along / size.width));
    } else if (_way > 0) {
      // The corner comes to the finger, then stays under it.
      final near = math.min(1.0, along / PageDrag.reach);
      final corner = size.width + (at.dx - size.width) * near;
      final t = ((size.width - corner) / (2 * size.width)).clamp(
        0.0,
        PageDrag.most,
      );
      final lift =
          (top ? at.dy : size.height - at.dy).clamp(20.0, CurlTokens.maxLift) *
          near;
      // The arch passes through the finger.
      _grip.value = CurlGrip(
        lift: math.min(900, lift / math.max(0.05, math.sin(math.pi * t))),
        top: top,
      );
      _fold.value = t;
    } else {
      // The page comes back from the left, its fold as far as the finger went.
      _grip.value = CurlGrip(
        lift: (top ? at.dy : size.height - at.dy).clamp(40.0, 150.0),
        top: top,
      );
      _fold.value = 1 - math.min(PageDrag.most, along / size.width);
    }
    // One picture is enough once nothing on the page moves any more.
    if (SchedulerBinding.instance.transientCallbackCount == 0) {
      _picture.allowSnapshotting = true;
    }
  }

  void _onEnd(DragEndDetails details, {required bool cancelled}) {
    if (!_dragging) return;
    _dragging = false;
    final width = context.size!.width;
    final right = details.primaryVelocity ?? 0;
    final held = _held;
    _held = null;
    final turns =
        !cancelled &&
        PageDrag.turns(
          travelled: (_down.dx - details.localPosition.dx) * _way,
          speed: -right * _way,
          width: width,
        );
    if (_reduced) {
      final to = _index + _way;
      if (!turns || to < 0 || to >= widget.count) return;
      setState(() => _turnTo(to));
      _swipedFrom = to - _way;
      widget.onTurned?.call(to);
      return;
    }
    final int to;
    if (_under == null) {
      to = _index;
    } else if (held == null) {
      to = turns ? _incoming! : _index;
    } else if (cancelled) {
      to = _index;
    } else {
      // Caught on its way: a swipe sends it to that side, less lets it fall
      // to the nearer one.
      final away = turns ? _way > 0 : _fold.value > 0.5;
      to = away ? _under! : _leaf!;
    }
    _picture.allowSnapshotting = true;
    if (to != _index) {
      setState(() => _index = to);
      widget.onTurned?.call(to);
    }
    // As the page followed the finger: a corner held by it goes twice the
    // page's width for one turn, a fold once.
    _fall(-right / (held == null && _way > 0 ? 2 * width : width));
  }

  @override
  void dispose() {
    _warm?.cancel();
    _clock.dispose();
    _fold.dispose();
    _grip.dispose();
    _picture.dispose();
    _still.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final index = _index, leaf = _leaf, under = _under;
    final fading = _reduced && leaf != null;
    final colors = PaperInk.of(context);
    // Every page keeps one shape of tree whether it turns or not, so a
    // change never rebuilds a page's state: only the modes switch.
    Widget page(int i) {
      final shown = i == index;
      final turning = !fading && i == leaf;
      final arrives = i == _incoming && !fading;
      final timed = arrives && !_clock.isCompleted && i == under;
      return Offstage(
        key: ValueKey<int>(i),
        offstage: !(shown || i == leaf || i == under),
        // Only the shown page flies heroes and takes keyboard focus: a
        // kept page is still in the tree, and a mug flight would otherwise
        // land on a hidden page.
        child: HeroMode(
          enabled: shown,
          child: ExcludeFocus(
            excluding: !shown,
            // The other page of a change never takes a tap, and screen
            // readers skip it.
            child: ExcludeSemantics(
              excluding: !shown,
              child: IgnorePointer(
                ignoring: !shown,
                child: MotionPoseBox(
                  animation: _clock,
                  pose: const FadePose(),
                  mode: fading && shown
                      ? MotionPoseMode.play
                      : MotionPoseMode.rest,
                  hitAtRest: true,
                  child: PageCurl(
                    turn: _fold,
                    grip: _grip,
                    picture: turning ? _picture : _still,
                    colors: colors,
                    active: turning,
                    last: under == null,
                    child: TickerMode(
                      enabled: shown,
                      child: BookStandDriver(
                        stand: timed
                            ? _stand
                            : arrives
                            ? _standing
                            : kAlwaysCompleteAnimation,
                        gag: timed ? _gag : null,
                        child: _pages[i] ??= Builder(
                          builder: (context) => widget.builder(context, i),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Paint order: the kept pages, then the two of the change, the one
    // that moves on top.
    final top = fading ? index : leaf ?? index;
    final below = top == leaf ? under : leaf;
    final order = <int>[
      for (final i in _built.toList()..sort())
        if (i != top && i != below) i,
      ?below,
      top,
    ];
    final pages = Stack(
      fit: StackFit.expand,
      children: [for (final i in order) page(i)],
    );
    return RawGestureDetector(
      // No actions for a screen reader: the tabs are its way.
      excludeFromSemantics: true,
      gestures: {
        if (widget.onTurned != null)
          PageDragRecognizer:
              GestureRecognizerFactoryWithHandlers<PageDragRecognizer>(
                () => PageDragRecognizer(debugOwner: this),
                (drag) => drag
                  ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
                  ..canStart = _canStart
                  ..holding = (() => _held != null)
                  ..onDown = _onDown
                  ..onCancel = _onCancel
                  ..onStart = _onStart
                  ..onUpdate = _onUpdate
                  ..onEnd = (details) =>
                      _onEnd(details, cancelled: drag.cancelled),
              ),
      },
      child: pages,
    );
  }
}
