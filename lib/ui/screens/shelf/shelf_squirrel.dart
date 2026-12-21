// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../book/book_page.dart';
import '../../motion/squirrel_plan.dart';
import '../../pencil/pencil.dart';

/// The squirrel that welcomes a newly marked mug (owner decision,
/// 2026-12-21): once, it slides up beside the mug, nibbles its nut and slips
/// away ([SquirrelPlan]). It waits for the page turn that brought the shelf
/// in to finish, and, like any ticker, for the shelf to be on screen. It is
/// a decoration: it takes no tap and a screen reader never sees it. Under
/// reduced motion it stands still for two seconds and fades out.
///
/// [onStart] is called once, when it is built, so the visit can be written
/// down; [onDone] once when the visit is over.
class ShelfSquirrel extends StatefulWidget {
  const ShelfSquirrel({super.key, required this.onStart, required this.onDone});

  final VoidCallback onStart;
  final VoidCallback onDone;

  /// The size of its box.
  static const Size size = Size(46, 52);

  @override
  State<ShelfSquirrel> createState() => _ShelfSquirrelState();
}

class _ShelfSquirrelState extends State<ShelfSquirrel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onDone();
    });
  Animation<double>? _gag;
  SquirrelPlan? _plan;
  bool _told = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_plan != null) return;
    final plan = SquirrelPlan(reduced: AppMotion.of(context).reduced);
    _plan = plan;
    _time.duration = Duration(milliseconds: plan.total);
    if (!_told) {
      _told = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onStart();
      });
    }
    // The visit starts when the page turn that brought the shelf in is done.
    final gag = BookPage.maybeOf(context)?.gagAnimation;
    if (gag == null || gag.isCompleted) {
      _time.forward(from: 0);
    } else {
      _gag = gag..addStatusListener(_onGag);
    }
  }

  void _onGag(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _gag?.removeStatusListener(_onGag);
    _gag = null;
    if (mounted) _time.forward(from: 0);
  }

  @override
  void dispose() {
    _gag?.removeStatusListener(_onGag);
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan!;
    return ExcludeSemantics(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _time,
          builder: (context, _) {
            if (!_time.isAnimating) return const SizedBox.shrink();
            final frame = plan.at((_time.value * plan.total).round());
            return Transform.translate(
              offset: Offset(0, frame.drop),
              child: frame.opacity >= 1
                  ? _squirrel(frame.pose)
                  : Opacity(
                      opacity: frame.opacity,
                      child: _squirrel(frame.pose),
                    ),
            );
          },
        ),
      ),
    );
  }

  Widget _squirrel(int pose) => PencilWhimsy(
    WhimsyKind.squirrel,
    size: ShelfSquirrel.size,
    pose: pose,
    shadow: false,
  );
}
