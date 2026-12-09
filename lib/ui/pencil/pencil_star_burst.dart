import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import 'pencil_widgets.dart';

/// Three lamp stars that pop round a heart once, when it fills from a tap
/// (style guide section 8; owner decision N). Wrap the heart button in it
/// and pass whether the heart is filled:
///
/// `PencilStarBurst(filled: wished, child: heartSticker)`
///
/// The stars play when [filled] turns true within
/// [PencilTokens.starBurstTapWindow] of a tap inside [child]: never on the
/// first build, never when the heart fills from elsewhere (a menu, an undo,
/// a sync), never when it empties, and never under reduced motion. They
/// grow, rise and fade in [PencilTokens.starBurst] (under 300 ms), on
/// transform and opacity only, take no taps and say nothing to a screen
/// reader. At rest nothing is drawn but [child].
class PencilStarBurst extends StatefulWidget {
  const PencilStarBurst({super.key, required this.filled, required this.child});

  /// True while the heart is filled.
  final bool filled;

  /// The heart button.
  final Widget child;

  @override
  State<PencilStarBurst> createState() => _PencilStarBurstState();
}

class _PencilStarBurstState extends State<PencilStarBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: PencilTokens.starBurst,
  )..addStatusListener(_onStatus);
  late final Animation<double> _scale = Tween(
    begin: PencilTokens.starBurstFrom,
    end: PencilTokens.starBurstTo,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));
  late final Animation<double> _fade = ReverseAnimation(
    CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.45, 1, curve: Curves.easeIn),
    ),
  );
  late final Animation<Offset> _rise = Tween(
    begin: Offset.zero,
    end: const Offset(0, -0.45),
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

  final Stopwatch _sinceTap = Stopwatch();
  bool _playing = false;

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(() => _playing = false);
    }
  }

  @override
  void didUpdateWidget(PencilStarBurst old) {
    super.didUpdateWidget(old);
    final fromTap =
        _sinceTap.isRunning &&
        _sinceTap.elapsed <= PencilTokens.starBurstTapWindow;
    if (widget.filled && !old.filled && fromTap) {
      _sinceTap.stop();
      if (!context.appMotion.reduced) {
        _playing = true;
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Listener(
          onPointerUp: (_) => _sinceTap
            ..reset()
            ..start(),
          child: widget.child,
        ),
        if (_playing)
          Positioned.fill(
            child: IgnorePointer(
              child: OverflowBox(
                minWidth: 0,
                minHeight: 0,
                maxWidth: PencilTokens.starsSize.width,
                maxHeight: PencilTokens.starsSize.height,
                child: SlideTransition(
                  position: _rise,
                  child: ScaleTransition(
                    scale: _scale,
                    child: FadeTransition(
                      opacity: _fade,
                      child: const PencilDoodle.stars(
                        key: ValueKey('pencil-star-burst'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
