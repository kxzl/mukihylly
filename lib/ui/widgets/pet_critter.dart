import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../logic/tap_streak.dart';
import '../../theme/app_theme.dart';
import '../book/book_page.dart';
import '../motion/flyby_plan.dart';
import '../motion/pet_moves.dart';
import '../pencil/pencil.dart';
import 'flyby_target.dart';

/// A critter that answers a tap (owner decision, 2026-12-21): the cat opens an
/// eye and flicks its tail and ear, the bird tilts its head, pecks and hops,
/// the dog twitches an ear and wags, the hedgehog curls into a ball, rolls a
/// little and sniffs, the fox smiles and ducks behind its edge for good (until
/// the page is shown again). One small move per tap (about 700 ms),
/// timed in key frames ([PetMove]), never a loop. It also plays the move once
/// when the page turn that popped it in has finished. Under reduced motion it
/// is drawn still on a page turn and dips in a 150 ms fade on a tap.
///
/// It is a button of at least 48 dp for a screen reader ([label]).
///
/// With [flyby] the bird has a secret: five taps in a row (each within 2 s of
/// the one before) and it flies over the page and lands on the handle of one
/// of the shelf's mugs ([FlybyTarget]), sits there a few seconds and hops
/// back. With no mug on screen it hops on the spot. Reduced motion: it fades
/// out, fades in on the handle and fades back ([FlybyPlan]).
class PetCritter extends StatefulWidget {
  const PetCritter(
    this.kind, {
    super.key,
    required this.label,
    this.size,
    this.flyby = false,
  });

  final PencilCritterKind kind;

  /// What a screen reader says, such as "Cat. Double tap to wake it."
  final String label;

  /// The size of the box, or null for the critter's own size.
  final Size? size;

  /// True for the bird that flies over after five taps.
  final bool flyby;

  /// Chooses the mug the bird lands on. A test may set it.
  static math.Random random = math.Random();

  /// The box of the critter [kind] when no size is given.
  Size get boxSize => size ?? PencilCritter.defaultSize(kind);

  @override
  State<PetCritter> createState() => _PetCritterState();
}

class _PetCritterState extends State<PetCritter> with TickerProviderStateMixin {
  late final PetMove _move = PetMove.of(widget.kind);
  late final AnimationController _moveTime = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _move.length),
  )..addStatusListener(_onMoveStatus);
  // The dip is the reduced motion fade: it keeps its 150 ms when the system
  // asks for less motion (a controller would otherwise run it 20 times fast).
  late final AnimationController _dip = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
  );
  late final AnimationController _flight = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _landedHome();
    });
  final TapStreak _streak = TapStreak();
  Animation<double>? _gag;
  OverlayEntry? _overlay;
  FlybyPlan? _plan;

  /// True once a critter that ducks has gone: nothing is drawn or tapped.
  bool _away = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final gag = BookPage.maybeOf(context)?.gagAnimation;
    if (!identical(gag, _gag)) {
      _gag?.removeStatusListener(_onGag);
      _gag = gag;
      // A critter built while the page turn still runs plays its move when
      // the pop is done; one built later stays still.
      if (gag != null && !gag.isCompleted) gag.addStatusListener(_onGag);
    }
  }

  void _onMoveStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _move.ducks && mounted) {
      setState(() => _away = true);
    }
  }

  void _onGag(AnimationStatus status) {
    if (status != AnimationStatus.completed || _move.ducks) return;
    _gag?.removeStatusListener(_onGag);
    if (mounted && !AppMotion.of(context).reduced) _playMove();
  }

  @override
  void dispose() {
    _gag?.removeStatusListener(_onGag);
    _overlay?.remove();
    _overlay?.dispose();
    _moveTime.dispose();
    _dip.dispose();
    _flight.dispose();
    super.dispose();
  }

  bool get _flying => _plan != null;

  void _playMove() {
    if (_flying) return;
    _moveTime.forward(from: 0);
  }

  void _onTap() {
    if (_flying) return;
    if (_move.ducks && (_moveTime.isAnimating || _dip.isAnimating)) return;
    if (widget.flyby && _streak.tap(DateTime.now())) {
      _startFlyby();
      return;
    }
    final motion = AppMotion.of(context);
    if (motion.reduced) {
      _dip.duration = motion.fade;
      final dip = _dip.forward(from: 0);
      if (_move.ducks) {
        dip.whenComplete(() {
          if (mounted) setState(() => _away = true);
        });
      }
    } else {
      _playMove();
    }
  }

  void _startFlyby() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached) return;
    final from = box.localToGlobal(Offset.zero);
    final size = widget.boxSize;
    final view = MediaQuery.sizeOf(context);
    final mug = FlybyTarget.pick(
      screen: Offset.zero & view,
      random: PetCritter.random,
      avoid: from & size,
    );
    // The feet land on the handle, at the right of the mug's square.
    final to = mug == null
        ? from
        : Offset(
            mug.right - mug.width * 0.17 - size.width / 2,
            mug.top + mug.height * 0.34 - size.height * 0.8,
          );
    final reduced = AppMotion.of(context).reduced;
    final plan = FlybyPlan(
      from: from,
      to: to,
      reduced: reduced,
      onSpot: mug == null,
    );
    _moveTime.value = 0;
    _streak.reset();
    _flight.duration = Duration(milliseconds: plan.total);
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    setState(() => _plan = plan);
    _overlay = OverlayEntry(
      builder: (context) => _FlyingBird(
        animation: _flight,
        plan: plan,
        size: size,
        base: widget.kind,
      ),
    );
    overlay.insert(_overlay!);
    _flight.forward(from: 0);
  }

  void _landedHome() {
    _overlay?.remove();
    _overlay?.dispose();
    _overlay = null;
    if (mounted) setState(() => _plan = null);
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.boxSize;
    if (_away) return SizedBox.fromSize(size: size);
    final Widget picture = _flying
        ? SizedBox.fromSize(size: size)
        : AnimatedBuilder(
            animation: Listenable.merge([_moveTime, _dip]),
            builder: (context, _) {
              final ms = (_moveTime.value * _move.length).round();
              final playing = _moveTime.isAnimating;
              final frame = playing ? _move.frameAt(ms) : null;
              final critter = PencilCritter(
                frame?.kind ?? widget.kind,
                size: size,
                pose: frame?.pose ?? 0,
              );
              // A critter that ducks fades out for good; the others dip.
              final dip = _move.ducks
                  ? 1 - _dip.value
                  : 1 - 0.45 * math.sin(math.pi * _dip.value);
              return Transform.translate(
                offset: Offset(
                  playing ? _move.rollAt(ms) : 0.0,
                  playing
                      ? _move.downAt(ms) * size.height - _move.riseAt(ms)
                      : 0.0,
                ),
                child: _dip.isAnimating || (_move.ducks && _dip.value > 0)
                    ? FadeTransition(
                        opacity: AlwaysStoppedAnimation(dip),
                        child: critter,
                      )
                    : critter,
              );
            },
          );
    return Semantics(
      container: true,
      button: true,
      label: widget.label,
      onTap: _onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: AppSizes.tap,
            minHeight: AppSizes.tap,
          ),
          child: picture,
        ),
      ),
    );
  }
}

/// The bird in the page's overlay while it flies, with its own flat shadow.
/// It takes no tap.
class _FlyingBird extends StatelessWidget {
  const _FlyingBird({
    required this.animation,
    required this.plan,
    required this.size,
    required this.base,
  });

  final Animation<double> animation;
  final FlybyPlan plan;
  final Size size;
  final PencilCritterKind base;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final overlay = context.findAncestorRenderObjectOfType<RenderBox>();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final pose = plan.at((animation.value * plan.total).round());
          final local = overlay == null || !overlay.attached
              ? pose.topLeft
              : overlay.globalToLocal(pose.topLeft);
          final bird = PencilCritter(pose.kind, size: size, pose: pose.pose);
          final shadow = CustomPaint(
            size: size,
            painter: _ShadowPainter(
              CritterPainter(
                style,
                kind: pose.kind,
                pose: pose.pose,
              ).silhouetteAt(size),
              style.colors.ink.withValues(
                alpha: BookTokens.shadowAlpha(dark: style.isDark),
              ),
            ),
          );
          return Stack(
            children: [
              Positioned(
                left: local.dx,
                top: local.dy,
                child: _Faded(
                  opacity: pose.opacity,
                  child: Transform.rotate(
                    angle: pose.angle,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [shadow, bird],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ShadowPainter extends CustomPainter {
  const _ShadowPainter(this.path, this.color);

  final Path? path;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = path;
    if (p == null) return;
    canvas.drawPath(p.shift(const Offset(3, 4)), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ShadowPainter old) =>
      old.path != path || old.color != color;
}

/// [child] at [opacity]; at 1 it is the child alone (no layer).
class _Faded extends StatelessWidget {
  const _Faded({required this.opacity, required this.child});

  final double opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      opacity >= 1 ? child : Opacity(opacity: opacity, child: child);
}
