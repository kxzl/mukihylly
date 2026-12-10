import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../motion/motion_pose.dart';
import '../motion/motion_pose_box.dart';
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
/// On a change to a higher [index] the old page (one snapshot) turns away on
/// the spine over the new one; to a lower index the new page turns in from
/// the left over the old one. The new page stands up in
/// `BookMotion.standStart` .. `standEnd` (it reads the stand value through
/// [BookStandDriver]). The new page takes taps from 0 ms; the turning old
/// page takes none. A change during a change jumps the running one to its
/// end first. Reduced motion: the new page fades in over
/// `BookMotion.reducedFade`, nothing else.
///
/// A1: the leaf turn and the stand-up; A2 adds the fold flat of the old page,
/// the shade under the leaf, the edge line, the tab spring and the gag.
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

  late final Animation<double> _leaf = CurvedAnimation(
    parent: _change,
    curve: BookMotion.phase(BookMotion.leafStart, BookMotion.leafEnd),
  );
  late final Animation<double> _stand = CurvedAnimation(
    parent: _change,
    curve: BookMotion.phase(BookMotion.standStart, BookMotion.standEnd),
  );

  /// The page being left folds flat: its stand value from 1 to 0.
  late final Animation<double> _fold = ReverseAnimation(
    CurvedAnimation(
      parent: _change,
      curve: BookMotion.phase(BookMotion.foldStart, BookMotion.foldEnd),
    ),
  );
  late final Animation<double> _gag = CurvedAnimation(
    parent: _change,
    curve: BookMotion.phase(BookMotion.gagStart, BookMotion.gagEnd),
  );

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

  /// The turning page is drawn from one picture only while nothing on it
  /// moves: forward, once the old page has folded flat; backward, until the
  /// new page starts to stand up. A picture taken earlier would freeze the
  /// pieces mid-motion.
  void _syncSnapshot() {
    final from = _from;
    final ms = _change.value * BookMotion.total;
    final allow =
        from != null &&
        _change.value < 1 &&
        (widget.index < from
            ? ms < BookMotion.standStart
            : ms >= BookMotion.foldEnd);
    if (allow != _snapshot.allowSnapshotting) {
      _snapshot.allowSnapshotting = allow;
    }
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
    _change.duration = AppMotion.of(context).reduced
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
    final pose = reduced
        ? const FadePose()
        : LeafPose(
            curve: AppMotion.of(context).pageTurnCurve,
            reverse: backward,
          );
    // Every page keeps one shape of tree whether it turns or not, so a
    // change never rebuilds a page's state: only the modes switch.
    Widget page(int i) {
      final shown = i == index;
      final turning = from != null && (reduced || backward ? shown : i == from);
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
                  animation: reduced ? _fade : _leaf,
                  pose: pose,
                  mode: turning ? MotionPoseMode.play : MotionPoseMode.rest,
                  // A page turning in (backward) takes taps on its resting rect
                  // from 0 ms, tabs included.
                  hitAtRest: true,
                  child: Stack(
                    fit: StackFit.passthrough,
                    children: [
                      SnapshotWidget(
                        controller: turning && !reduced ? _snapshot : _still,
                        mode: SnapshotMode.permissive,
                        child: TickerMode(
                          enabled: shown,
                          child: BookStandDriver(
                            stand: reduced || from == null
                                ? kAlwaysCompleteAnimation
                                : shown
                                ? _stand
                                : i == from
                                ? _fold
                                : kAlwaysCompleteAnimation,
                            folding: !reduced && i == from,
                            gag: shown && from != null && !reduced
                                ? _gag
                                : null,
                            child: Builder(
                              builder: (context) => widget.builder(context, i),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: _LeafOverlay(
                            leaf: turning && !reduced ? _leaf : null,
                            reverse: backward,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Paint order: the kept pages, then the two of the change, the one
    // that turns on top.
    final order = <int>[
      for (final i in _built.toList()..sort())
        if (i != index && i != from) i,
      if (from != null) ...[
        if (reduced || backward) ...[from, index] else ...[index, from],
      ] else
        index,
    ];
    return Stack(
      fit: StackFit.expand,
      children: [for (final i in order) page(i)],
    );
  }
}

/// Over the turning leaf: a flat ink rect whose paint alpha follows the
/// turn (0 to `BookMotion.leafShade`), and a pencil line on its free (right)
/// edge. Nothing when [leaf] is null. Only this rebuilds per frame; the
/// leaf's picture is not drawn again.
class _LeafOverlay extends StatelessWidget {
  const _LeafOverlay({required this.leaf, required this.reverse});

  final Animation<double>? leaf;
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    final leaf = this.leaf;
    if (leaf == null) return const SizedBox.shrink();
    final ink = context.pencil.colors.inkFixed;
    final line = context.pencil.colors.pencil;
    return AnimatedBuilder(
      animation: leaf,
      builder: (context, _) {
        final t = reverse ? 1 - leaf.value : leaf.value;
        if (t <= 0 || t >= 1) return const SizedBox.shrink();
        return CustomPaint(
          painter: _LeafShadePainter(
            shade: ink.withValues(alpha: BookMotion.leafShade * t),
            line: line,
          ),
        );
      },
    );
  }
}

class _LeafShadePainter extends CustomPainter {
  _LeafShadePainter({required this.shade, required this.line});

  final Color shade;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = shade);
    canvas.drawRect(
      Rect.fromLTWH(
        size.width - AppSizes.pageEdgeLine,
        0,
        AppSizes.pageEdgeLine,
        size.height,
      ),
      Paint()..color = line,
    );
  }

  @override
  bool shouldRepaint(_LeafShadePainter old) =>
      old.shade != shade || old.line != line;
}
