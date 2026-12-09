import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../theme/app_motion.dart';
import 'motion_pose.dart';
import 'motion_pose_box.dart';

/// Pops the [PopUp] items below it in, one after the other.
///
/// Put one scope around the content of a page (for a list, around the
/// `ListView`). After the first frame the scope looks at which [PopUp] items
/// exist and are on screen right then, in build order. Those pop up with a
/// stagger. Items that are built later (scrolling, data arriving after the
/// first frame) never animate, and neither do items that were built outside
/// the scope's box (the list's cache extent). Give the scope a new key to play
/// it again.
///
/// The pop-up waits for the page turn: it starts when the route animation of
/// the enclosing `ModalRoute` completes (or at once, with no route). The
/// stagger step shrinks when many items are on screen, so the last one is done
/// within `AppMotion.popSettle` after that. See `AppMotion.popUpDelay`.
///
/// With `MediaQuery.disableAnimationsOf` true, all items fade in together over
/// `AppMotion.fade`, at once.
class PopUpScope extends StatefulWidget {
  const PopUpScope({super.key, this.waitFor, required this.child});

  /// The animation to wait for before the first item starts. Defaults to the
  /// animation of the enclosing `ModalRoute`, if any.
  final Animation<double>? waitFor;

  final Widget child;

  @override
  State<PopUpScope> createState() => _PopUpScopeState();
}

class _PopUpScopeState extends State<PopUpScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this)
    ..addStatusListener(_onRunStatus);
  final List<_PopUpState> _items = <_PopUpState>[];
  final List<_PopUpState> _playing = <_PopUpState>[];
  bool _planned = false;
  Animation<double>? _waiting;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPostFrameCallback(_plan);
  }

  @override
  void dispose() {
    _waiting?.removeStatusListener(_onWaitStatus);
    _controller.dispose();
    super.dispose();
  }

  /// A new item asks for a place. Returns false once the plan is made.
  bool _register(_PopUpState item) {
    if (_planned) return false;
    _items.add(item);
    return true;
  }

  void _unregister(_PopUpState item) {
    _items.remove(item);
    _playing.remove(item);
  }

  /// When the run is over every item is at rest: they go back to plain
  /// children, so nothing keeps a layer for the rest of the page's life.
  void _onRunStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    for (final _PopUpState item in _playing) {
      item._finish();
    }
    _playing.clear();
  }

  /// Runs once, after the first frame: choose the items on screen and start.
  void _plan(Duration _) {
    if (!mounted) return;
    _planned = true;
    final AppMotion motion = AppMotion.of(context);
    final RenderObject? scopeObject = context.findRenderObject();
    final Rect view = scopeObject is RenderBox && scopeObject.hasSize
        ? Offset.zero & scopeObject.size
        : Rect.zero;

    final List<_PopUpState> shown = <_PopUpState>[];
    for (final _PopUpState item in _items) {
      if (item.mounted && _isOnScreen(item, scopeObject, view)) {
        shown.add(item);
      } else {
        item._skip();
      }
    }
    _items.clear();

    final int count = shown.length;
    if (count == 0) return;
    _playing.addAll(shown);
    final int totalUs = motion.popUpTotal(count).inMicroseconds;
    final int oneUs = motion.popUp.inMicroseconds;
    _controller.duration = Duration(microseconds: totalUs);
    for (int i = 0; i < count; i++) {
      final int delayUs = motion.popUpDelay(i, count).inMicroseconds;
      shown[i]._start(
        Interval(
          delayUs / totalUs,
          math.min(1.0, (delayUs + oneUs) / totalUs),
          curve: motion.popCurve,
        ),
        motion.reduced,
      );
    }

    // Reduced motion: no turn to wait for, the items fade in at once.
    final Animation<double>? wait = motion.reduced
        ? null
        : widget.waitFor ?? ModalRoute.of(context)?.animation;
    if (wait == null || wait.status == AnimationStatus.completed) {
      _controller.forward();
    } else {
      _waiting = wait..addStatusListener(_onWaitStatus);
    }
  }

  void _onWaitStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _waiting?.removeStatusListener(_onWaitStatus);
    _waiting = null;
    _controller.forward();
  }

  static bool _isOnScreen(_PopUpState item, RenderObject? scope, Rect view) {
    final RenderObject? object = item.context.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize) {
      return false;
    }
    if (scope is! RenderBox) return true;
    final Rect box =
        object.localToGlobal(Offset.zero, ancestor: scope) & object.size;
    return box.overlaps(view);
  }

  @override
  Widget build(BuildContext context) {
    return _PopUpScopeData(scope: this, child: widget.child);
  }
}

class _PopUpScopeData extends InheritedWidget {
  const _PopUpScopeData({required this.scope, required super.child});

  final _PopUpScopeState scope;

  @override
  bool updateShouldNotify(_PopUpScopeData oldWidget) => false;
}

/// One item that pops up inside a [PopUpScope]. Wrap a card, a row or a
/// button. Without a scope, or built after the scope has planned, it is just
/// the child.
class PopUp extends StatefulWidget {
  const PopUp({super.key, required this.child});

  final Widget child;

  @override
  State<PopUp> createState() => _PopUpState();
}

class _PopUpState extends State<PopUp> {
  _PopUpScopeState? _scope;
  MotionPoseMode _mode = MotionPoseMode.rest;
  MotionPose _pose = const FadePose();
  Animation<double>? _animation;

  /// While the item plays, its pixels are drawn from one picture taken when it
  /// first shows, so each frame moves a texture and never draws its text and
  /// paths again at the new scale (see [build]).
  final SnapshotController _snapshot = SnapshotController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_scope != null) return;
    final _PopUpScopeData? data = context
        .getInheritedWidgetOfExactType<_PopUpScopeData>();
    final _PopUpScopeState? scope = data?.scope;
    if (scope != null && scope._register(this)) {
      _scope = scope;
      _animation = scope._controller;
      _mode = MotionPoseMode.hidden;
    }
  }

  @override
  void dispose() {
    _scope?._unregister(this);
    _snapshot.dispose();
    super.dispose();
  }

  void _skip() => _rest();

  void _finish() => _rest();

  void _rest() {
    if (_mode == MotionPoseMode.rest) return;
    _snapshot.allowSnapshotting = false;
    setState(() => _mode = MotionPoseMode.rest);
  }

  void _start(Curve timing, bool reduced) {
    _snapshot.allowSnapshotting = true;
    setState(() {
      _pose = reduced ? const FadePose() : PopUpPose(timing);
      _mode = MotionPoseMode.play;
    });
  }

  @override
  Widget build(BuildContext context) {
    final Animation<double>? animation = _animation;
    if (animation == null) return widget.child;
    // Impeller keeps no raster cache: a row that scales or turns in
    // perspective would draw all its glyphs again at a new size on every frame,
    // and fade through its own offscreen layer. The snapshot is taken once, on
    // the first frame the row is visible, and only while it plays.
    return MotionPoseBox(
      animation: animation,
      pose: _pose,
      mode: _mode,
      child: SnapshotWidget(
        controller: _snapshot,
        mode: SnapshotMode.permissive,
        child: widget.child,
      ),
    );
  }
}
