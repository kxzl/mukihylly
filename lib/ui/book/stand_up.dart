import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../motion/motion_pose.dart';
import '../motion/motion_pose_box.dart';
import 'paper_shadow.dart';

/// Depth of a standing piece, back to front: picks its stagger band, its
/// shadow offset and its scroll parallax.
enum BookDepth {
  /// The back wall and what hangs on it (sky, clouds, sign).
  wall,

  /// The far scene strip, just in front of the wall.
  far,

  /// The middle scene strips.
  mid,

  /// Pieces on the floor sheet: steps, mugs, hearts, chosen chips, doodles,
  /// critters. They scroll with the list.
  floor,

  /// The scene's front strip: fixed, never moves, never takes taps.
  front;

  /// Depth steps between this piece and what its shadow falls on.
  double get shadowSteps => switch (this) {
    BookDepth.wall => 0,
    BookDepth.far => 1,
    BookDepth.mid => 1.5,
    BookDepth.floor => 1,
    BookDepth.front => 0,
  };

  /// How far it moves per scrolled dp.
  double get parallax => switch (this) {
    BookDepth.wall => BookTokens.parallaxWall,
    BookDepth.far => BookTokens.parallaxFar,
    BookDepth.mid => BookTokens.parallaxMid,
    BookDepth.floor => BookTokens.parallaxFloor,
    BookDepth.front => 0,
  };
}

/// Gives the [StandUp] pieces below it the page's stand value (0 flat, 1
/// standing). `BookPage` puts one around its content; a piece outside any
/// scope stands still.
///
/// A1 plans the stagger by depth band then `order` only; A2 plans it from
/// the pieces on screen at first show (as `PopUpScope._plan`), with at most
/// `BookTokens.maxMovingPieces` moving.
class BookStandUpScope extends InheritedWidget {
  const BookStandUpScope({
    super.key,
    required this.stand,
    required super.child,
  });

  /// 0 flat .. 1 standing, for every piece of the page.
  final Animation<double> stand;

  /// The stand value above [context], or null outside a book page.
  static Animation<double>? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<BookStandUpScope>()?.stand;

  @override
  bool updateShouldNotify(BookStandUpScope oldWidget) =>
      !identical(stand, oldWidget.stand);
}

/// Any piece that stands up on a book page. Paints [child] through
/// `StandUpPose` (rotateX on the [hinge], perspective `BookTokens.perspective`)
/// as the page's stand value runs, and at rest as a plain child with no
/// layer. While it moves it still takes taps at its resting rect, so motion
/// never blocks input.
///
/// [snapshot]: draw the child from one picture while it moves (text pieces
/// such as the title sign; Impeller would otherwise draw its glyphs again on
/// every frame). Under reduced motion, or for [BookDepth.front], the piece
/// never moves.
///
/// [shadow] is the flat cast shadow (A2 paints it; A1 keeps the field).
class StandUp extends StatelessWidget {
  const StandUp({
    super.key,
    required this.depth,
    this.order = 0,
    this.shadow = const PaperShadow.cut(),
    this.snapshot = false,
    this.hinge = Alignment.bottomCenter,
    required this.child,
  });

  final BookDepth depth;

  /// Order inside the depth band, back to front (a shelf row's index).
  final int order;

  final PaperShadow shadow;
  final bool snapshot;
  final Alignment hinge;
  final Widget child;

  /// The stagger slot of a piece: the bands first (wall, far, mid), then the
  /// floor rows by [order].
  static int slotOf(BookDepth depth, int order) => switch (depth) {
    BookDepth.wall => 0,
    BookDepth.far => 1,
    BookDepth.mid => 2,
    BookDepth.floor || BookDepth.front => 3 + (order < 0 ? 0 : order),
  };

  /// The number of slots the A1 stagger plans for.
  static const int slots = 8;

  @override
  Widget build(BuildContext context) {
    final stand = BookStandUpScope.maybeOf(context);
    if (stand == null ||
        depth == BookDepth.front ||
        AppMotion.of(context).reduced) {
      return child;
    }
    final slot = slotOf(depth, order).clamp(0, slots - 1);
    return _StandUpBox(
      stand: stand,
      pose: StandUpPose(
        timing: BookMotion.standInterval(slot, slots),
        hinge: hinge,
      ),
      snapshot: snapshot,
      child: child,
    );
  }
}

/// Plays [pose] while [stand] runs and goes back to a plain child (no
/// layer, no snapshot) when it is done.
class _StandUpBox extends StatefulWidget {
  const _StandUpBox({
    required this.stand,
    required this.pose,
    required this.snapshot,
    required this.child,
  });

  final Animation<double> stand;
  final StandUpPose pose;
  final bool snapshot;
  final Widget child;

  @override
  State<_StandUpBox> createState() => _StandUpBoxState();
}

class _StandUpBoxState extends State<_StandUpBox> {
  final SnapshotController _snapshot = SnapshotController();
  late bool _rest;

  @override
  void initState() {
    super.initState();
    widget.stand.addStatusListener(_onStatus);
    _rest = widget.stand.isCompleted;
    _snapshot.allowSnapshotting = widget.snapshot && !_rest;
  }

  @override
  void didUpdateWidget(_StandUpBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.stand, widget.stand)) {
      oldWidget.stand.removeStatusListener(_onStatus);
      widget.stand.addStatusListener(_onStatus);
    }
    _rest = widget.stand.isCompleted;
    _snapshot.allowSnapshotting = widget.snapshot && !_rest;
  }

  void _onStatus(AnimationStatus status) {
    final rest = status == AnimationStatus.completed;
    _snapshot.allowSnapshotting = widget.snapshot && !rest;
    if (rest != _rest && mounted) setState(() => _rest = rest);
  }

  @override
  void dispose() {
    widget.stand.removeStatusListener(_onStatus);
    _snapshot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MotionPoseBox(
      animation: widget.stand,
      pose: widget.pose,
      mode: _rest ? MotionPoseMode.rest : MotionPoseMode.play,
      hitAtRest: true,
      child: widget.snapshot
          ? SnapshotWidget(
              controller: _snapshot,
              mode: SnapshotMode.permissive,
              child: widget.child,
            )
          : widget.child,
    );
  }
}

/// A page change that drives the stand-up of the page under it: the
/// `BookTurnSwitcher` gives the incoming page its stand phase, so the page
/// does not run its own. `BookPage` reads it.
class BookStandDriver extends InheritedWidget {
  const BookStandDriver({super.key, required this.stand, required super.child});

  final Animation<double> stand;

  /// The driver above [context], or null.
  static Animation<double>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BookStandDriver>()?.stand;

  @override
  bool updateShouldNotify(BookStandDriver oldWidget) =>
      !identical(stand, oldWidget.stand);
}
