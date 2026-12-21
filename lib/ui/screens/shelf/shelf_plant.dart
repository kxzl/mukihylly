// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../logic/shelf_whimsy.dart';
import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import '../../pencil/pencil.dart';
import 'shelf_dress.dart';
import 'shelf_view.dart';

/// The end of the shelf: the short step of the critters' spots at the left
/// and, always, the pot plant on a short step of its own at the right.
class ShelfEnd extends StatelessWidget {
  const ShelfEnd({
    super.key,
    required this.leaves,
    required this.shown,
    required this.onShown,
    this.season,
  });

  /// The leaves the plant has now (0 to 10), see [plantLeavesFor].
  final int leaves;

  /// The leaves it showed the last time, remembered in the settings.
  final int shown;

  /// Called with the leaves when the plant has taken its look, so it is
  /// remembered.
  final ValueChanged<int> onShown;

  /// The dressing of the season on the plant's step, or null.
  final ShelfSeason? season;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      const Expanded(child: ShelfPerch()),
      Padding(
        padding: const EdgeInsets.only(right: AppSpacing.m),
        child: ShelfPlant(
          leaves: leaves,
          shown: shown,
          onShown: onShown,
          season: season,
        ),
      ),
    ],
  );
}

/// The shelf's pot plant on its short step: a sprout with the first mug, one
/// more leaf for every ten owned mugs, a flower at a hundred. When the count
/// passes a ten the new leaf unfolds once (the plant swells from its stem in
/// 250 ms, after the page turn is done); under reduced motion it is just
/// there. Scenery: no tap, and a screen reader skips it.
class ShelfPlant extends StatefulWidget {
  const ShelfPlant({
    super.key,
    required this.leaves,
    required this.shown,
    required this.onShown,
    this.season,
  });

  final int leaves;
  final int shown;
  final ValueChanged<int> onShown;
  final ShelfSeason? season;

  /// The width of the step.
  static const double stepWidth = 84;

  /// The plant's box.
  static const Size size = Size(45, 72);

  /// The unfolding, in milliseconds.
  static const int growMs = 250;

  @override
  State<ShelfPlant> createState() => _ShelfPlantState();
}

class _ShelfPlantState extends State<ShelfPlant>
    with SingleTickerProviderStateMixin {
  late final AnimationController _grow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: ShelfPlant.growMs),
  );
  late int _pose = widget.shown < widget.leaves ? widget.shown : widget.leaves;
  Animation<double>? _gag;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didUpdateWidget(ShelfPlant oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.leaves != widget.leaves) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
    }
  }

  /// Takes the look of [ShelfPlant.leaves]: unfolds when it is one more
  /// ten, else just changes, and has the look remembered.
  void _sync() {
    if (!mounted) return;
    final target = widget.leaves;
    final growing = target > _pose && !AppMotion.of(context).reduced;
    if (!growing) {
      if (_pose != target) setState(() => _pose = target);
      if (widget.shown != target) widget.onShown(target);
      return;
    }
    if (widget.shown != target) widget.onShown(target);
    final gag = BookPage.maybeOf(context)?.gagAnimation;
    if (gag == null || gag.isCompleted) {
      _unfold(target);
    } else {
      _gag?.removeStatusListener(_onGag);
      _gag = gag..addStatusListener(_onGag);
    }
  }

  void _onGag(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _gag?.removeStatusListener(_onGag);
    _gag = null;
    if (mounted) _unfold(widget.leaves);
  }

  void _unfold(int target) {
    setState(() => _pose = target);
    _grow.forward(from: 0);
  }

  @override
  void dispose() {
    _gag?.removeStatusListener(_onGag);
    _grow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const shadow = StepContactShadow.height;
    const bottom = shadow + HomeBookTokens.stepFoot + 4;
    const height = bottom + 72 + AppSpacing.s;
    final season = widget.season;
    Widget plant = PencilWhimsy(
      WhimsyKind.plant,
      size: ShelfPlant.size,
      pose: _pose,
    );
    plant = AnimatedBuilder(
      animation: _grow,
      builder: (context, child) => _grow.isAnimating
          ? Transform.scale(
              scale: 0.82 + 0.18 * Curves.easeOutBack.transform(_grow.value),
              alignment: Alignment.bottomCenter,
              child: child,
            )
          : child!,
      child: plant,
    );
    return ExcludeSemantics(
      child: SizedBox(
        width: ShelfPlant.stepWidth,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: PencilPopUp.stepHeight + shadow,
              child: StandUp(
                depth: BookDepth.floor,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Column(
                      children: [
                        Expanded(child: _PlantStep()),
                        SizedBox(
                          height: StepContactShadow.height,
                          child: _PlantStepShadow(),
                        ),
                      ],
                    ),
                    if (season != null)
                      ShelfDress.onStep(
                        season: season,
                        left: 0,
                        right: 0,
                        stepBottom: shadow,
                        seed: 61,
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              bottom: bottom,
              left: 0,
              right: 0,
              child: Center(
                child: StandUp(depth: BookDepth.floor, child: plant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The plant's step: a [PencilPlank] step of its own kind, so a test of the
/// mugs' steps and the critters' perch does not count it.
class _PlantStep extends PencilPlank {
  const _PlantStep() : super(step: true, seed: 6);
}

/// The floor shadow under the plant's step, a [StepContactShadow] of its own
/// kind for the same reason.
class _PlantStepShadow extends StepContactShadow {
  const _PlantStepShadow();
}
