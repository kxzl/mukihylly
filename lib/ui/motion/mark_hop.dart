import 'package:flutter/widgets.dart';

import '../../theme/app_motion.dart';
import 'motion_pose.dart';
import 'motion_pose_box.dart';

/// The mark hop: the child sticker hops (scale 1 to 1.12 to 1, standing on its
/// bottom edge) in `AppMotion.hop` when [active] turns from false to true,
/// for example when a mug is marked owned. It does not play on the first
/// build, and not when [active] turns false.
///
/// The optional [tag] (the filled heart, an "owned" tag) is drawn over the
/// child while [active] is true, and hops with it.
///
/// With reduced motion the sticker never moves and never fades: it stays
/// visible, so a new mark does not blink. Only the [tag] fades in, over
/// `AppMotion.fade`.
class MarkHop extends StatefulWidget {
  const MarkHop({
    super.key,
    required this.active,
    required this.child,
    this.tag,
  });

  /// True while the mug is marked. The hop plays when this becomes true.
  final bool active;

  /// The sticker. It is always painted, fully opaque.
  final Widget child;

  /// Drawn over [child] while [active] is true, and the same size or smaller.
  final Widget? tag;

  @override
  State<MarkHop> createState() => _MarkHopState();
}

class _MarkHopState extends State<MarkHop> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this)
    ..addStatusListener(_onStatus);
  bool _playing = false;
  MotionPose _pose = const HopPose();
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppMotion motion = AppMotion.of(context);
    _reduced = motion.reduced;
    _pose = HopPose(curve: motion.hopCurve);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _playing && mounted) {
      setState(() => _playing = false);
    }
  }

  @override
  void didUpdateWidget(MarkHop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _controller.duration = AppMotion.of(context).hop;
      _playing = true;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget? tag = widget.active ? widget.tag : null;
    if (_reduced) {
      // The sticker stays as it is. Only the tag fades in.
      if (tag == null) return widget.child;
      return Stack(
        alignment: Alignment.center,
        children: <Widget>[
          widget.child,
          MotionPoseBox(
            animation: _controller,
            pose: const FadePose(),
            mode: _playing ? MotionPoseMode.play : MotionPoseMode.rest,
            child: tag,
          ),
        ],
      );
    }
    return MotionPoseBox(
      animation: _controller,
      pose: _pose,
      mode: _playing ? MotionPoseMode.play : MotionPoseMode.rest,
      child: tag == null
          ? widget.child
          : Stack(
              alignment: Alignment.center,
              children: <Widget>[widget.child, tag],
            ),
    );
  }
}
