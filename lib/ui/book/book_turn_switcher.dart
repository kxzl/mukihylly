import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../motion/motion_pose.dart';
import '../motion/motion_pose_box.dart';
import '../motion/page_curl.dart';
import 'book_gag.dart';
import 'book_preview.dart';
import 'stand_up.dart';

/// Home's in-place page change between [count] pages (owner decision D3).
/// Every page is kept once built (`Offstage` and `TickerMode`, as Home does
/// today), so its scroll, search and filters survive a change. The pages not
/// shown yet are built offstage one at a time while the app is idle (when a
/// `BookMotion.warmIdle` timer fires with no frame scheduled and nothing
/// ticking), so a first visit turns like any other: the build does not stall
/// the tap. Each warm build is still one long frame; a scroll or tap that
/// starts during it waits for it, once per page. Only the shown page flies
/// heroes and takes keyboard focus.
///
/// The clock of a change starts on the frame after the one that lays out the
/// new page, never at the tap: a frame that stalls on a page built for the
/// first time then delays the whole change instead of eating into it, and
/// the new page still turns in and stands up. The change shows t=0 for two
/// frames: the one that lays out the page, and the first tick.
///
/// The old page (one snapshot) curls away from its bottom right corner over
/// the new one (`PageCurl`), in `BookMotion.curlStart` .. `curlEnd`; on a
/// change to a lower [index] it curls away from its bottom left corner
/// instead, so the motion reads back towards the earlier tab. The old page
/// does not fold flat first: it leaves whole. The new page stands up under
/// the curl in `BookMotion.standStart` .. `standEnd` (it reads the stand
/// value through [BookStandDriver]). The new page takes taps from 0 ms; the
/// curling old page takes none. A tap anywhere during a change (and a
/// change during a change) jumps the running one to its end first. Reduced
/// motion: the new page fades in over `BookMotion.reducedFade`, nothing
/// else.
class BookTurnSwitcher extends StatefulWidget {
  const BookTurnSwitcher({
    super.key,
    required this.index,
    required this.count,
    required this.builder,
  });

  /// The page shown.
  final int index;

  /// The number of pages.
  final int count;

  /// Builds page `i`, usually a `BookPage`.
  final IndexedWidgetBuilder builder;

  @override
  State<BookTurnSwitcher> createState() => _BookTurnSwitcherState();
}

class _BookTurnSwitcherState extends State<BookTurnSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _change = AnimationController(
    vsync: this,
    duration: BookMotion.duration,
  )..addStatusListener(_onChange);
  late final Set<int> _built = {widget.index};
  final SnapshotController _snapshot = SnapshotController();

  /// The controller of every page that is not turning: never snapshots.
  final SnapshotController _still = SnapshotController();

  /// The page being left, while a change runs.
  int? _from;

  /// Counts changes, so a start waiting for its first frame knows when a
  /// newer change took its place.
  int _changes = 0;

  /// True from a change's first frame until its clock starts.
  bool _waiting = false;

  /// Waits for the app to be idle before the next page is built offstage.
  Timer? _warm;

  late final Animation<double> _curl = CurvedAnimation(
    parent: _change,
    curve: BookMotion.phase(
      BookMotion.curlStart,
      BookMotion.curlEnd,
      curve: BookMotion.curlCurve,
    ),
  );
  late final Animation<double> _stand = CurvedAnimation(
    parent: _change,
    curve: BookMotion.phase(BookMotion.standStart, BookMotion.standEnd),
  );
  late final Animation<double> _gag = CurvedAnimation(
    parent: _change,
    curve: BookMotion.phase(BookMotion.gagStart, BookMotion.gagEnd),
  );

  /// True while the running change is the reduced-motion fade.
  bool _reduced = false;

  /// Reduced motion: the whole (shortened) change is the fade.
  Animation<double> get _fade => _change;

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
      _from = from;
      _built.add(from);
      _change.value = BookPreview.turnT.clamp(0.0, 1.0);
    }
    _change.addListener(_syncSnapshot);
    _syncSnapshot();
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
          _change.isAnimating ||
          _waiting) {
        _warmLater();
        return;
      }
      setState(() => _built.add(next));
      scheduler.addPostFrameCallback((_) => _warmLater());
    });
  }

  /// The curling old page is drawn from one picture while the change runs:
  /// nothing on it moves (its tickers are off), and the picture is one
  /// texture under the clip. The fade of reduced motion needs none.
  void _syncSnapshot() {
    final allow = _from != null && !_reduced && _change.value < 1;
    if (allow != _snapshot.allowSnapshotting) {
      _snapshot.allowSnapshotting = allow;
    }
  }

  /// A tap during a change jumps it to its end: the new page is already
  /// there, the curl must not hang over the finger.
  void _onPointerDown(PointerDownEvent event) {
    if (_change.isAnimating || _waiting) _change.value = 1;
  }

  @override
  void didUpdateWidget(BookTurnSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) _start(oldWidget.index);
  }

  void _start(int from) {
    // A change during a change (running, or waiting for its first frame):
    // the running one lands first.
    if (_change.isAnimating || _waiting) _change.value = 1;
    BookGag.turns++;
    // Reduced motion: the change is the fade alone, so the page being left
    // goes offstage when it ends.
    _reduced = AppMotion.of(context).reduced;
    _change.duration = _reduced
        ? const Duration(milliseconds: BookMotion.reducedFade)
        : BookMotion.duration;
    _from = from;
    _built.add(widget.index);
    // This frame shows the change at 0: the old page on top, the new one
    // flat. The clock starts after the frame is laid out, so the time this
    // frame takes (a page built for the first time) is not part of the
    // change. A ticker started inside a frame counts from that frame's
    // start; one started after it counts from the next frame.
    _change.value = 0;
    _waiting = true;
    final change = ++_changes;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || change != _changes || !_waiting) return;
      _waiting = false;
      _change.forward(from: 0);
    });
  }

  void _onChange(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _waiting = false;
    _syncSnapshot();
    if (mounted && _from != null) setState(() => _from = null);
  }

  @override
  void dispose() {
    _warm?.cancel();
    _change.removeListener(_syncSnapshot);
    _change.dispose();
    _snapshot.dispose();
    _still.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.of(context).reduced;
    final from = _from;
    final index = widget.index;
    final backward = from != null && index < from;
    final colors = PaperInk.of(context);
    // Every page keeps one shape of tree whether it turns or not, so a
    // change never rebuilds a page's state: only the modes switch.
    Widget page(int i) {
      final shown = i == index;
      // Reduced motion: the new page fades in on top. Else the old page
      // curls away on top.
      final fading = reduced && from != null && shown;
      final curling = !reduced && from != null && i == from;
      return Offstage(
        key: ValueKey<int>(i),
        offstage: !(shown || i == from),
        // Only the shown page flies heroes and takes keyboard focus: a
        // kept page is still in the tree, and a mug flight would otherwise
        // land on a hidden page.
        child: HeroMode(
          enabled: shown,
          child: ExcludeFocus(
            excluding: !shown,
            // The page being left never takes a tap, and screen readers
            // skip it.
            child: ExcludeSemantics(
              excluding: i == from,
              child: IgnorePointer(
                ignoring: i == from,
                child: MotionPoseBox(
                  animation: _fade,
                  pose: const FadePose(),
                  mode: fading ? MotionPoseMode.play : MotionPoseMode.rest,
                  hitAtRest: true,
                  child: PageCurl(
                    animation: _curl,
                    colors: colors,
                    active: curling,
                    mirrored: backward,
                    child: SnapshotWidget(
                      controller: curling ? _snapshot : _still,
                      mode: SnapshotMode.permissive,
                      child: TickerMode(
                        enabled: shown,
                        child: BookStandDriver(
                          stand: reduced || !shown || from == null
                              ? kAlwaysCompleteAnimation
                              : _stand,
                          gag: shown && from != null && !reduced ? _gag : null,
                          child: Builder(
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
        ),
      );
    }

    // Paint order: the kept pages, then the two of the change, the one
    // that moves on top.
    final order = <int>[
      for (final i in _built.toList()..sort())
        if (i != index && i != from) i,
      if (from != null) ...[
        if (reduced) ...[from, index] else ...[index, from],
      ] else
        index,
    ];
    return Listener(
      onPointerDown: _onPointerDown,
      child: Stack(
        fit: StackFit.expand,
        children: [for (final i in order) page(i)],
      ),
    );
  }
}
