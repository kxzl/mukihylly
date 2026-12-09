import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../motion/motion_pose.dart';
import '../motion/motion_pose_box.dart';
import 'die_cut.dart';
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

/// A piece whose outline its flat shadow follows (`PaperShadow.cut`). Kit
/// pieces that stand implement it; a [DieCut] does.
abstract interface class PaperSilhouette {
  /// The outline in a box of [size].
  Path silhouetteFor(Size size);
}

/// A timing that keeps a piece standing (a piece past the moving cap, or one
/// built after the plan).
class _Standing extends Curve {
  const _Standing();

  // Not `transformInternal`: `Curve.transform` maps 0 to 0 by itself.
  @override
  double transform(double t) => 1;
}

/// A fold-flat timing: the page's stand value runs from 1 down to 0, and the
/// piece folds within its part [begin] .. [end] of that run, easing in.
class FoldTiming extends Curve {
  const FoldTiming(this.begin, this.end);

  final double begin;
  final double end;

  @override
  double transformInternal(double t) {
    final p = 1 - t;
    final local = ((p - begin) / (end - begin)).clamp(0.0, 1.0);
    return 1 - BookMotion.foldCurve.transform(local);
  }
}

/// Plans the stand-up of the [StandUp] pieces below it from the page's
/// stand value (0 flat, 1 standing). `BookPage` puts one around its
/// content; a piece outside any scope stands still.
///
/// Each time the stand value starts to run, the scope looks at the pieces
/// that are on screen right then (in its box), sorts them back to front (by
/// [BookDepth], then `order`, then build order) and gives each its slot in
/// `BookMotion.standInterval`. At most `BookTokens.maxMovingPieces` move;
/// the rest, and pieces built later (scrolled in), stand at once. While
/// [folding], the run goes from 1 down to 0 and the pieces fold flat front
/// first (`BookMotion.foldStagger`, `foldCurve`). Like `PopUpScope._plan`,
/// but replayable: a page that is shown again plans again.
class BookStandUpScope extends StatefulWidget {
  const BookStandUpScope({
    super.key,
    required this.stand,
    this.folding = false,
    required this.child,
  });

  /// 0 flat .. 1 standing, for every piece of the page.
  final Animation<double> stand;

  /// True while the page folds flat (the page being left).
  final bool folding;

  final Widget child;

  /// The stand value above [context], or null outside a book page.
  static Animation<double>? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_ScopeData>()?.scope.widget.stand;

  /// The fold or stand timing of piece [index] of [count]: back to front
  /// standing, front to back folding.
  static Curve timingFor(int index, int count, {required bool folding}) {
    if (!folding) return BookMotion.standInterval(index, count);
    // Front first: the last piece folds first.
    final k = count - 1 - index;
    const span = BookMotion.foldEnd - BookMotion.foldStart;
    final step = count <= 1
        ? 0.0
        : math.min(
            BookMotion.foldStagger.toDouble(),
            (span - BookMotion.foldPiece) / (count - 1),
          );
    final begin = step * k / span;
    return FoldTiming(
      begin,
      math.min(1.0, begin + BookMotion.foldPiece / span),
    );
  }

  @override
  State<BookStandUpScope> createState() => _BookStandUpScopeState();
}

class _ScopeData extends InheritedWidget {
  const _ScopeData({required this.scope, required super.child});

  final _BookStandUpScopeState scope;

  @override
  bool updateShouldNotify(_ScopeData oldWidget) => false;
}

class _BookStandUpScopeState extends State<BookStandUpScope> {
  final List<_StandUpBoxState> _pieces = <_StandUpBoxState>[];
  int _serial = 0;
  bool _planPending = false;

  @override
  void initState() {
    super.initState();
    widget.stand.addStatusListener(_onStatus);
    if (widget.stand.isAnimating || widget.stand.isDismissed) _schedulePlan();
  }

  @override
  void didUpdateWidget(BookStandUpScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.stand, widget.stand) ||
        oldWidget.folding != widget.folding) {
      oldWidget.stand.removeStatusListener(_onStatus);
      widget.stand.addStatusListener(_onStatus);
      // Pieces that do not rebuild (const) follow the new value too.
      for (final piece in _pieces) {
        piece._restand();
      }
      if (widget.stand.isAnimating) {
        _plan();
      }
      if (!widget.stand.isCompleted) _schedulePlan();
    }
  }

  @override
  void dispose() {
    widget.stand.removeStatusListener(_onStatus);
    super.dispose();
  }

  int _register(_StandUpBoxState piece) {
    _pieces.add(piece);
    return _serial++;
  }

  void _unregister(_StandUpBoxState piece) => _pieces.remove(piece);

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.forward ||
        status == AnimationStatus.reverse) {
      // Plan now with last frame's layout (pieces already on the page),
      // and once more after the next frame for pieces built by it.
      _plan();
      _schedulePlan();
    }
  }

  void _schedulePlan() {
    if (_planPending) return;
    _planPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _planPending = false;
      if (mounted) _plan();
    });
  }

  /// Gives each piece on screen its slot; the rest stand at once.
  void _plan() {
    final scope = context.findRenderObject();
    final view = scope is RenderBox && scope.hasSize
        ? Offset.zero & scope.size
        : null;
    final shown = <_StandUpBoxState>[];
    for (final piece in _pieces) {
      if (view != null && piece._isOnScreen(scope as RenderBox, view)) {
        shown.add(piece);
      } else {
        piece._timing = const _Standing();
      }
    }
    shown.sort((a, b) {
      final d = a._slot.compareTo(b._slot);
      return d != 0 ? d : a._serial.compareTo(b._serial);
    });
    final moving = math.min(shown.length, BookTokens.maxMovingPieces);
    for (var i = 0; i < shown.length; i++) {
      shown[i]._timing = i < moving
          ? BookStandUpScope.timingFor(i, moving, folding: widget.folding)
          : const _Standing();
    }
  }

  @override
  Widget build(BuildContext context) =>
      _ScopeData(scope: this, child: widget.child);
}

/// Any piece that stands up on a book page. Paints [child] through
/// `StandUpPose` (rotateX on the [hinge], perspective `BookTokens.perspective`)
/// as the page's stand value runs, and at rest as a plain child with no
/// layer. While it moves it still takes taps at its resting rect, so motion
/// never blocks input. Its flat [shadow] lies under it, offset by
/// `BookTokens.shadowOffset` times the depth's steps times how far the piece
/// stands; never blurred.
///
/// [snapshot]: draw the child from one picture while it moves (a piece
/// with text, such as the title sign; Impeller would otherwise draw its
/// glyphs again on every frame). Under reduced motion, or for
/// [BookDepth.front], the piece never moves; it still casts its shadow.
///
/// `PaperShadow.cut` follows the child's outline when the child is a
/// [PaperSilhouette] (a [DieCut], a kit piece that implements it); any other
/// child casts no shadow unless it gets a `PaperShadow.path`.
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

  /// The slots an unplanned piece's default timing assumes.
  static const int slots = 8;

  /// The outline [shadow] follows for [child] in a box of [size], or null
  /// for no shadow.
  static Path? shadowShape(PaperShadow shadow, Widget child, Size size) =>
      switch (shadow.kind) {
        PaperShadowKind.none || PaperShadowKind.mask => null,
        PaperShadowKind.path => shadow.path!(size),
        // A box-shaped shadow under a free-form piece reads as a grey card:
        // without an outline there is no shadow.
        PaperShadowKind.cut =>
          child is PaperSilhouette
              ? (child as PaperSilhouette).silhouetteFor(size)
              : null,
      };

  @override
  Widget build(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<_ScopeData>()?.scope;
    final still =
        scope == null ||
        depth == BookDepth.front ||
        AppMotion.of(context).reduced;
    return _StandUpBox(
      scope: still ? null : scope,
      depth: depth,
      order: order,
      shadow: shadow,
      snapshot: snapshot,
      hinge: hinge,
      child: child,
    );
  }
}

/// Plays the piece's pose while the scope's stand value runs and goes back
/// to a plain child (no layer, no snapshot) when it is done.
class _StandUpBox extends StatefulWidget {
  const _StandUpBox({
    required this.scope,
    required this.depth,
    required this.order,
    required this.shadow,
    required this.snapshot,
    required this.hinge,
    required this.child,
  });

  /// Null: the piece stands still.
  final _BookStandUpScopeState? scope;
  final BookDepth depth;
  final int order;
  final PaperShadow shadow;
  final bool snapshot;
  final Alignment hinge;
  final Widget child;

  @override
  State<_StandUpBox> createState() => _StandUpBoxState();
}

class _StandUpBoxState extends State<_StandUpBox> {
  final SnapshotController _snapshot = SnapshotController();
  late final _PlannedPose _pose = _PlannedPose(this);
  _BookStandUpScopeState? _scope;
  Animation<double>? _stand;
  int _serial = 0;
  bool _rest = true;

  /// This piece's part of the run; set by the scope's plan.
  Curve _timing = Curves.linear;

  int get _slot => StandUp.slotOf(widget.depth, widget.order);

  @override
  void initState() {
    super.initState();
    _attach();
  }

  @override
  void didUpdateWidget(_StandUpBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.scope, widget.scope)) {
      _detach();
      _attach();
    } else {
      _syncStand();
    }
  }

  void _attach() {
    final scope = _scope = widget.scope;
    if (scope != null) {
      _serial = scope._register(this);
      // Until the plan: a slot from the depth and order alone.
      _timing = BookMotion.standInterval(
        _slot.clamp(0, StandUp.slots - 1),
        StandUp.slots,
      );
    }
    _syncStand();
  }

  void _detach() {
    _scope?._unregister(this);
    _scope = null;
    _stand?.removeStatusListener(_onStatus);
    _stand = null;
  }

  /// Follows the scope's current stand value (it changes when a page
  /// change hands the page another one).
  void _syncStand() {
    final stand = _scope?.widget.stand;
    if (!identical(stand, _stand)) {
      _stand?.removeStatusListener(_onStatus);
      _stand = stand?..addStatusListener(_onStatus);
    }
    _rest = stand == null || stand.isCompleted;
    _snapshot.allowSnapshotting = widget.snapshot && !_rest;
  }

  /// The scope has a new stand value: follow it from the next build.
  void _restand() {
    if (!mounted) return;
    _syncStand();
    setState(() {});
  }

  void _onStatus(AnimationStatus status) {
    final rest = status == AnimationStatus.completed;
    _snapshot.allowSnapshotting = widget.snapshot && !rest;
    if (rest != _rest && mounted) setState(() => _rest = rest);
  }

  bool _isOnScreen(RenderBox scope, Rect view) {
    final object = context.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize) {
      return false;
    }
    final box = MatrixUtils.transformRect(
      object.getTransformTo(scope),
      Offset.zero & object.size,
    );
    return box.overlaps(view);
  }

  /// How far the piece stands now, 0 to 1 (1 at rest).
  double get progress {
    final stand = _stand;
    if (stand == null || _rest) return 1;
    return _timing.transform(stand.value.clamp(0.0, 1.0));
  }

  @override
  void dispose() {
    _detach();
    _snapshot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilt when the scope's stand changes (the scope rebuilds its
    // subtree with the new animation).
    if (!identical(_scope?.widget.stand, _stand)) _syncStand();
    final stand = _stand;
    Widget piece = StandUpMoving(
      moving: !_rest,
      child: widget.snapshot
          ? SnapshotWidget(
              controller: _snapshot,
              mode: SnapshotMode.permissive,
              child: widget.child,
            )
          : widget.child,
    );
    if (stand != null) {
      piece = MotionPoseBox(
        animation: stand,
        pose: _pose,
        mode: _rest ? MotionPoseMode.rest : MotionPoseMode.play,
        hitAtRest: true,
        child: piece,
      );
    }
    final steps = widget.depth.shadowSteps;
    if (steps <= 0 ||
        widget.shadow.kind == PaperShadowKind.none ||
        widget.shadow.kind == PaperShadowKind.mask) {
      return piece;
    }
    final pencil = context.pencil;
    return CustomPaint(
      painter: _ShadowPainter(
        piece: this,
        repaint: _rest ? null : stand,
        steps: steps,
        color: PaperShadow.colorOf(pencil.colors.inkFixed, dark: pencil.isDark),
      ),
      child: piece,
    );
  }
}

/// The piece's pose with the timing its scope planned, read at paint time,
/// so a new plan needs no rebuild.
class _PlannedPose extends MotionPose {
  _PlannedPose(this.piece);

  final _StandUpBoxState piece;

  @override
  double opacityAt(double t) => 1;

  @override
  bool writeTransform(Matrix4 out, double t, Size size) => StandUpPose.write(
    out,
    piece._timing.transform(t.clamp(0.0, 1.0)),
    size,
    piece.widget.hinge,
  );
}

/// The flat shadow of a [StandUp]: its outline, offset by how far it
/// stands, one fill at the shadow ink. Painted under the piece, outside its
/// transform: a shadow lies on the page.
class _ShadowPainter extends CustomPainter {
  _ShadowPainter({
    required this.piece,
    required super.repaint,
    required this.steps,
    required this.color,
  });

  final _StandUpBoxState piece;
  final double steps;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final offset = PaperShadow.offsetFor(steps, piece.progress);
    if (offset == Offset.zero) return;
    final shape = StandUp.shadowShape(
      piece.widget.shadow,
      piece.widget.child,
      size,
    );
    if (shape == null) return;
    PaperShadow.paintPath(canvas, shape, offset, color);
  }

  @override
  bool shouldRepaint(_ShadowPainter old) =>
      old.steps != steps || old.color != color || !identical(old.piece, piece);
}

/// Tells the kit pieces inside a [StandUp] whether it moves right now, so
/// a pencil piece can draw from the image tier
/// (`PencilPainter.paintImage`) while it moves and from its picture at rest.
class StandUpMoving extends InheritedWidget {
  const StandUpMoving({super.key, required this.moving, required super.child});

  final bool moving;

  /// True while the [StandUp] around [context] moves. Depends on it: the
  /// piece rebuilds when the motion starts and ends, not per frame.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StandUpMoving>()?.moving ??
      false;

  @override
  bool updateShouldNotify(StandUpMoving oldWidget) =>
      moving != oldWidget.moving;
}

/// A page change that drives the stand-up of the page under it: the
/// `BookTurnSwitcher` gives the incoming page its stand phase and the page
/// being left its fold, so the page does not run its own. `BookPage` reads
/// it.
class BookStandDriver extends InheritedWidget {
  const BookStandDriver({
    super.key,
    required this.stand,
    this.folding = false,
    this.gag,
    required super.child,
  });

  final Animation<double> stand;

  /// True: [stand] runs from 1 to 0 and the pieces fold flat.
  final bool folding;

  /// The gag phase of the change (0 to 1), or null for none.
  final Animation<double>? gag;

  /// The driver above [context], or null.
  static BookStandDriver? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BookStandDriver>();

  @override
  bool updateShouldNotify(BookStandDriver oldWidget) =>
      !identical(stand, oldWidget.stand) ||
      folding != oldWidget.folding ||
      !identical(gag, oldWidget.gag);
}
