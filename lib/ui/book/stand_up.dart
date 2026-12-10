import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../motion/motion_pose.dart';
import '../motion/motion_pose_box.dart';
import '../pencil/pencil_cache.dart';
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
/// the rest, and pieces built later (scrolled in), stand at once, unless
/// the run still holds the value it was planned at (a held phase of a page
/// change, or a frozen preview): they then take a slot too. While
/// [folding], the run goes from 1 down to 0 and the pieces fold flat front
/// first (`BookMotion.foldStagger`, `foldCurve`). Replayable: a page that
/// is shown again plans again.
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

  /// True once this run is planned: a piece built later stands at once.
  bool _planned = false;

  /// The stand value when the run was last planned. A piece built while the
  /// value still is this one has seen no frame of the run: a real run moves
  /// the value on every frame, so the value standing still means a run
  /// frozen at one frame (the web preview's `turn=&t=`).
  double? _plannedAt;

  /// True while a planned run is frozen at one frame: pieces built now (the
  /// scene arriving after the first frame) take their place in the plan
  /// like the others, and do not stand at once as a scrolled-in piece does.
  bool get _frozen =>
      _planned && widget.stand.isAnimating && widget.stand.value == _plannedAt;

  /// Scopes whose stand value runs now. When the last one lands, the
  /// image tier's rasters are let go: nothing moves until the next change.
  static int _running = 0;
  bool _counted = false;

  void _count(bool running) {
    if (running == _counted) return;
    _counted = running;
    _running += running ? 1 : -1;
    if (_running == 0) PencilImageCache.clear();
  }

  @override
  void initState() {
    super.initState();
    _PencilImageTrim.ensure();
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
    _count(false);
    super.dispose();
  }

  int _register(_StandUpBoxState piece) {
    _pieces.add(piece);
    return _serial++;
  }

  void _unregister(_StandUpBoxState piece) => _pieces.remove(piece);

  void _onStatus(AnimationStatus status) {
    _count(status.isAnimating);
    if (status.isCompleted || status.isDismissed) _planned = false;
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
    _planned = widget.stand.isAnimating;
    _plannedAt = widget.stand.value;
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
        piece._replanned();
      }
    }
    shown.sort((a, b) {
      final d = a._slot.compareTo(b._slot);
      return d != 0 ? d : a._serial.compareTo(b._serial);
    });
    final moving = math.min(shown.length, BookTokens.maxMovingPieces);
    for (var i = 0; i < shown.length; i++) {
      shown[i]
        .._timing = i < moving
            ? BookStandUpScope.timingFor(i, moving, folding: widget.folding)
            : const _Standing()
        .._replanned();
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
/// `BookTokens.shadowOffset` times the depth's steps; never blurred. The
/// shadow folds with the piece: it shrinks onto the hinge and its offset
/// goes to zero as the piece lies down, so a flat piece casts none. It is
/// recorded once and moved by a transform; nothing is drawn again per frame.
///
/// While the plan moves it, the kit widgets in it draw from the image tier
/// (`PencilImageTier`, `PencilImageCache`): one raster per look and size.
/// A piece past the cap is a plain child, on no tier, with no layer.
/// [snapshot]: draw the whole child from one picture while it moves (a
/// piece with text, such as the title sign; Impeller would otherwise draw
/// its glyphs again on every frame). Under reduced motion, or for
/// [BookDepth.front], the piece never moves; it still casts its shadow.
///
/// `PaperShadow.cut` follows the child's outline when the child is a
/// [PaperSilhouette] (a `DieCut`, a kit piece that implements it); any other
/// child casts no shadow unless it gets a `PaperShadow.path`. A
/// `PaperShadow.mask` draws a baked image (a scene strip).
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

  /// The outline [shadow] follows for [child] in a box of [size] on a page
  /// in [style], or null for no shadow.
  static Path? shadowShape(
    PaperShadow shadow,
    Widget child,
    Size size,
    PencilStyle style,
  ) => switch (shadow.kind) {
    PaperShadowKind.none || PaperShadowKind.mask => null,
    PaperShadowKind.path => shadow.path!(size),
    // A box-shaped shadow under a free-form piece reads as a grey card:
    // without an outline there is no shadow.
    PaperShadowKind.cut =>
      child is PaperSilhouette
          ? (child as PaperSilhouette).silhouetteFor(size, style)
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

  /// A piece deeper inside hands in its outline here (cut shadows only).
  late final PaperSilhouetteSlot _outline = PaperSilhouetteSlot()
    ..addListener(_onSlot);

  void _onSlot() {
    if (mounted) setState(() {});
  }

  late final _PlannedPose _pose = _PlannedPose(this);
  _BookStandUpScopeState? _scope;
  Animation<double>? _stand;
  int _serial = 0;
  bool _rest = true;

  /// This piece's part of the run; set by the scope's plan.
  Curve _timing = Curves.linear;

  /// True while the piece moves: the run goes on and the plan gave it a
  /// part of it. Only then is it its own layer and on the image tier.
  bool get _moves => !_rest && _timing is! _Standing;

  /// What the last build drew for [_moves].
  bool _builtMoves = false;

  /// The plan changed [_timing]: rebuild when that starts or stops the
  /// motion (a piece past the cap goes back to a plain child).
  void _replanned() {
    if (!mounted || _moves == _builtMoves) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && _moves != _builtMoves) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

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
      // Built while a planned run goes on (scrolled in): stands at once.
      // Else until the plan: a slot from the depth and order alone.
      final late = scope._planned && scope.widget.stand.isAnimating;
      _timing = late && !scope._frozen
          ? const _Standing()
          : BookMotion.standInterval(
              _slot.clamp(0, StandUp.slots - 1),
              StandUp.slots,
            );
      // A frozen run has no next frame to plan this piece in: ask for one.
      if (late && scope._frozen) scope._schedulePlan();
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

  @override
  void dispose() {
    _detach();
    _outline.dispose();
    _snapshot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilt when the scope's stand changes (the scope rebuilds its
    // subtree with the new animation).
    if (!identical(_scope?.widget.stand, _stand)) _syncStand();
    final stand = _stand;
    final moves = _builtMoves = _moves;
    final mode = moves ? MotionPoseMode.play : MotionPoseMode.rest;
    final shadow = widget.shadow;
    final steps = shadow.steps ?? widget.depth.shadowSteps;
    // A cut shadow needs an outline: a plain child casts none.
    final casts =
        steps > 0 &&
        switch (shadow.kind) {
          PaperShadowKind.none => false,
          PaperShadowKind.cut =>
            widget.child is PaperSilhouette || _outline.piece != null,
          PaperShadowKind.path || PaperShadowKind.mask => true,
        };
    final cut = shadow.kind == PaperShadowKind.cut;
    Widget piece = PaperShadowCast(
      casts: casts && cut,
      slot: cut && steps > 0 && widget.child is! PaperSilhouette
          ? _outline
          : null,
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
        mode: mode,
        hitAtRest: true,
        child: PencilImageTier(
          dpr: moves ? MediaQuery.maybeDevicePixelRatioOf(context) ?? 1 : null,
          child: piece,
        ),
      );
    }
    final pencil = context.pencil;
    // One tree shape whether it casts or not (a chip that gets chosen keeps
    // its state).
    final Widget shape = !casts
        ? const SizedBox.shrink()
        : shadow.kind == PaperShadowKind.mask
        ? Image(
            image: shadow.mask!,
            fit: BoxFit.fitWidth,
            alignment: Alignment.bottomCenter,
            // Paint alpha: no layer.
            opacity: AlwaysStoppedAnimation(
              BookTokens.shadowAlpha(dark: pencil.isDark),
            ),
            gaplessPlayback: true,
            excludeFromSemantics: true,
            errorBuilder: (context, error, stackTrace) =>
                const SizedBox.shrink(),
          )
        : CustomPaint(
            painter: _ShadowShapePainter(
              shadow: shadow,
              child: widget.child,
              slot: _outline,
              host: this,
              style: pencil,
              color: PaperShadow.colorOf(
                pencil.colors.inkFixed,
                dark: pencil.isDark,
              ),
            ),
          );
    final full = PaperShadow.offsetFor(steps, 1);
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: StandUpShadow(
              child: Transform.translate(
                offset: full,
                child: stand == null || !casts
                    ? shape
                    // Its own layer: the shadow is recorded once and only
                    // its transform changes while the piece moves.
                    : MotionPoseBox(
                        animation: stand,
                        pose: _ShadowPose(this, full),
                        mode: mode,
                        child: shape,
                      ),
              ),
            ),
          ),
        ),
        piece,
      ],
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

/// The shadow of a piece that moves: at the piece's progress `p` it is
/// squashed to `p` of its height onto the hinge, and its offset ([full] at
/// rest) shrinks to `p` of it. Flat (`p` 0): nothing is drawn.
class _ShadowPose extends MotionPose {
  _ShadowPose(this.piece, this.full);

  final _StandUpBoxState piece;
  final Offset full;

  double _progress(double t) =>
      piece._timing.transform(t.clamp(0.0, 1.0)).clamp(0.0, 1.0);

  @override
  double opacityAt(double t) => _progress(t) <= 0 ? 0 : 1;

  @override
  bool writeTransform(Matrix4 out, double t, Size size) {
    final p = _progress(t);
    if (p >= 1) return false;
    final hingeY = piece.widget.hinge.alongSize(size).dy;
    out
      ..translateByDouble(full.dx * (p - 1), full.dy * (p - 1) + hingeY, 0, 1)
      ..scaleByDouble(1, p, 1, 1)
      ..translateByDouble(0, -hingeY, 0, 1);
    return true;
  }
}

/// The flat shadow shape of a [StandUp] at rest: its outline, one fill at
/// the shadow ink, unshifted (the [StandUp] moves it).
class _ShadowShapePainter extends CustomPainter {
  _ShadowShapePainter({
    required this.shadow,
    required this.child,
    required this.slot,
    required this.host,
    required this.style,
    required this.color,
  }) : super(repaint: slot);

  final PaperShadow shadow;
  final Widget child;

  /// A piece deeper inside that handed in its outline.
  final PaperSilhouetteSlot slot;

  /// The `StandUp` (its box is this painter's box).
  final State host;
  final PencilStyle style;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final shape =
        StandUp.shadowShape(shadow, child, size, style) ?? _claimed(style);
    if (shape == null) return;
    canvas.drawPath(
      shape,
      Paint()
        ..color = color
        ..isAntiAlias = true,
    );
  }

  /// The outline of the piece that claimed [slot], where it sits in the
  /// `StandUp` at rest.
  Path? _claimed(PencilStyle style) {
    if (shadow.kind != PaperShadowKind.cut) return null;
    final piece = slot.piece;
    // `renderObject`, not `findRenderObject`: the piece may be on its way
    // out of the tree while this paints (no assert, just no shadow).
    final box = (slot.context as Element?)?.renderObject;
    final root = (host.context as Element).renderObject;
    if (piece == null ||
        box is! RenderBox ||
        root is! RenderBox ||
        !box.hasSize ||
        !box.attached) {
      return null;
    }
    final at = box.localToGlobal(Offset.zero, ancestor: root);
    return piece.silhouetteFor(box.size, style)?.shift(at);
  }

  @override
  bool shouldRepaint(_ShadowShapePainter old) =>
      old.color != color ||
      old.style != style ||
      old.shadow != shadow ||
      !identical(old.child, child);
}

/// The flat cast shadow under a [StandUp] (a marker for tests and tools).
class StandUpShadow extends StatelessWidget {
  const StandUpShadow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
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

/// Lets the image tier go when the system is short of memory or the
/// platform brightness changes (the old theme's rasters are of no use).
class _PencilImageTrim with WidgetsBindingObserver {
  static _PencilImageTrim? _instance;

  static void ensure() {
    if (_instance != null) return;
    WidgetsBinding.instance.addObserver(_instance = _PencilImageTrim());
  }

  @override
  void didHaveMemoryPressure() => PencilImageCache.clear();

  @override
  void didChangePlatformBrightness() => PencilImageCache.clear();
}
