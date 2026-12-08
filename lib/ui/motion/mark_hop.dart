import 'package:flutter/widgets.dart';

import '../../theme/app_motion.dart';
import 'motion_pose.dart';
import 'motion_pose_box.dart';

/// The mark hop: the child sticker hops (scale 1 to 1.12 to 1, standing on its
/// bottom edge) in `AppMotion.hop` when [active] turns from false to true,
/// for example when a mug is marked owned. It does not play on the first
/// build, and not when [active] turns false.
///
/// With reduced motion the child fades in over `AppMotion.fade`
/// instead.
// TODO(design): In reduced motion the prototype fades the sticker in from
// transparent, so it blinks. Is a blink the wanted signal for a mark, or
// should the sticker stay and only the tag fade?
class MarkHop extends StatefulWidget {
  const MarkHop({super.key, required this.active, required this.child});

  /// True while the mug is marked. The hop plays when this becomes true.
  final bool active;

  final Widget child;

  @override
  State<MarkHop> createState() => _MarkHopState();
}

class _MarkHopState extends State<MarkHop> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this)
    ..addStatusListener(_onStatus);
  bool _playing = false;
  MotionPose _pose = const HopPose();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppMotion motion = AppMotion.of(context);
    _pose = motion.reduced ? const FadePose() : HopPose(curve: motion.hopCurve);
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
    return MotionPoseBox(
      animation: _controller,
      pose: _pose,
      mode: _playing ? MotionPoseMode.play : MotionPoseMode.rest,
      child: widget.child,
    );
  }
}
