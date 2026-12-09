import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import 'pencil_widgets.dart';

/// Three lamp stars that pop round a heart once, when it fills from a tap
/// (style guide section 8; owner decision N). Wrap the heart button in it
/// and pass whether the heart is filled:
///
/// `PencilStarBurst(filled: wished, child: heartSticker)`
///
/// A tap inside [child] while the heart is empty arms the burst for
/// [PencilTokens.starBurstTapWindow]; the stars play when [filled] then
/// turns true. Any change of [filled] disarms it. So never on the first
/// build, never when the heart fills from elsewhere (a menu, an undo right
/// after a tap that emptied it, a sync), never when it empties, and never
/// under reduced motion. They grow, rise and fade in
/// [PencilTokens.starBurst] (under 300 ms), on transform and opacity only,
/// take no taps and say nothing to a screen reader.
///
/// The stars are drawn in the nearest [Overlay], pinned to the heart, so a
/// card or list row that clips its content does not cut them. At rest
/// nothing is drawn but [child].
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

  /// Runs from a tap on the empty heart until [filled] changes.
  final Stopwatch _armed = Stopwatch();
  final OverlayPortalController _portal = OverlayPortalController();
  final LayerLink _link = LayerLink();

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted && _portal.isShowing) {
      _portal.hide();
    }
  }

  void _onPointerUp(PointerUpEvent _) {
    if (widget.filled) return;
    _armed
      ..reset()
      ..start();
  }

  @override
  void didUpdateWidget(PencilStarBurst old) {
    super.didUpdateWidget(old);
    if (widget.filled == old.filled) return;
    final fromTap =
        _armed.isRunning && _armed.elapsed <= PencilTokens.starBurstTapWindow;
    _armed
      ..stop()
      ..reset();
    if (widget.filled && fromTap && !context.appMotion.reduced) {
      // The overlay may not change during a build: start with the next
      // frame, about 16 ms after the tap's rebuild.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.filled) return;
        _portal.show();
        _controller.forward(from: 0);
      });
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: _stars,
        child: Listener(onPointerUp: _onPointerUp, child: widget.child),
      ),
    );
  }

  /// The stars, in the overlay, centred on the heart.
  Widget _stars(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: Alignment.center,
      followerAnchor: Alignment.center,
      child: IgnorePointer(
        child: SizedBox.fromSize(
          size: PencilTokens.starsSize,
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
  );
}
