import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';

/// Counts the taps on the sky of a page and tells [SkySparkle] where to put a
/// star: a small burst at each tap, and a cut-paper shooting star on the
/// [tapsForShootingStar]th tap within [window] of the first.
class SkyTaps extends ChangeNotifier {
  /// Taps within [window] that send a shooting star across.
  static const int tapsForShootingStar = 5;
  static const Duration window = Duration(seconds: 6);

  /// Where the last tap was, in global coordinates.
  Offset? at;

  /// True when the last tap was the one that sends the shooting star.
  bool shooting = false;

  /// Counts the taps, so a listener sees each one.
  int serial = 0;

  int _taps = 0;
  Timer? _timer;

  /// A tap on the sky at [global].
  void tap(Offset global) {
    if (_taps == 0) {
      _timer = Timer(window, () => _taps = 0);
    }
    _taps++;
    shooting = _taps >= tapsForShootingStar;
    if (shooting) {
      _taps = 0;
      _timer?.cancel();
    }
    at = global;
    serial++;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Draws the stars [taps] asks for, over the sky it fills: a burst of three
/// lamp stars that grows, rises and fades ([PencilTokens.starBurst]), or the
/// shooting star that glides across in [glide]. One star at a time: a new tap
/// takes over. It takes no touches and says nothing to a screen reader.
/// Transform and opacity only. Reduced motion: the star appears where the
/// finger was and fades in 150 ms, with no glide.
class SkySparkle extends StatefulWidget {
  const SkySparkle({super.key, required this.taps});

  final SkyTaps taps;

  /// The shooting star's run across the sky.
  static const Duration glide = Duration(milliseconds: 290);

  @override
  State<SkySparkle> createState() => _SkySparkleState();
}

class _SkySparkleState extends State<SkySparkle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  Offset _at = Offset.zero;
  bool _shooting = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    widget.taps.addListener(_onTap);
  }

  @override
  void didUpdateWidget(SkySparkle old) {
    super.didUpdateWidget(old);
    if (old.taps != widget.taps) {
      old.taps.removeListener(_onTap);
      widget.taps.addListener(_onTap);
    }
  }

  @override
  void dispose() {
    widget.taps.removeListener(_onTap);
    _c.dispose();
    super.dispose();
  }

  void _onTap() {
    final box = context.findRenderObject();
    final global = widget.taps.at;
    if (box is! RenderBox || !box.attached || global == null) return;
    final motion = AppMotion.of(context);
    _reduced = motion.reduced;
    _at = box.globalToLocal(global);
    _shooting = widget.taps.shooting && !_reduced;
    _c.duration = _reduced
        ? motion.fade
        : _shooting
        ? SkySparkle.glide
        : PencilTokens.starBurst;
    _c.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, constraints) => AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              if (!_c.isAnimating) return const SizedBox.expand();
              return Stack(
                clipBehavior: Clip.hardEdge,
                children: [_star(constraints.biggest)],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _star(Size sky) {
    const size = PencilTokens.starsSize;
    final t = _c.value;
    if (_reduced) {
      return Positioned(
        left: _at.dx - size.width / 2,
        top: _at.dy - size.height / 2,
        child: FadeTransition(
          opacity: AlwaysStoppedAnimation(1 - t),
          child: SizedBox.fromSize(
            size: size,
            child: const PencilDoodle.stars(),
          ),
        ),
      );
    }
    if (_shooting) {
      // From off the left edge to off the right, sinking a little, fading
      // over the last fifth.
      final eased = Curves.easeInOut.transform(t);
      final x = -size.width + (sky.width + size.width) * eased;
      final y = sky.height * 0.12 + sky.height * 0.1 * eased;
      return Positioned(
        left: x,
        top: y,
        child: FadeTransition(
          opacity: AlwaysStoppedAnimation(t < 0.8 ? 1.0 : (1 - t) / 0.2),
          child: Transform.rotate(
            angle: 0.35,
            child: Transform.scale(
              scale: 1.3,
              child: SizedBox.fromSize(
                size: size,
                child: const PencilDoodle.stars(),
              ),
            ),
          ),
        ),
      );
    }
    final grow =
        PencilTokens.starBurstFrom +
        (PencilTokens.starBurstTo - PencilTokens.starBurstFrom) *
            Curves.easeOutBack.transform(t);
    final fade = t < 0.45
        ? 1.0
        : 1 - Curves.easeIn.transform((t - 0.45) / 0.55);
    return Positioned(
      left: _at.dx - size.width / 2,
      top:
          _at.dy -
          size.height / 2 -
          0.45 * size.height * Curves.easeOut.transform(t),
      child: FadeTransition(
        opacity: AlwaysStoppedAnimation(fade),
        child: Transform.scale(
          scale: grow * 1.6,
          child: SizedBox.fromSize(
            size: size,
            child: const PencilDoodle.stars(),
          ),
        ),
      ),
    );
  }
}
