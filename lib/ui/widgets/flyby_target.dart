import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Marks a mug of the shelf as a place the bird may land: the bird that flies
/// over after five taps (`PetCritter.flyby`) picks one of the marked mugs that
/// is on screen. The widget only registers its place; it paints nothing.
class FlybyTarget extends StatefulWidget {
  const FlybyTarget({super.key, required this.child});

  final Widget child;

  /// The marked mugs that are built now.
  static final Set<BuildContext> _targets = {};

  /// The rectangle of one marked mug that lies fully in [screen] and not
  /// under [avoid], chosen by [random], or null for none. All three are in the
  /// coordinates of [within], so a zoomed interface ([UiScale]) counts right.
  static Rect? pick({
    required RenderObject within,
    required Rect screen,
    required math.Random random,
    Rect? avoid,
  }) {
    final seen = <Rect>[];
    for (final context in _targets) {
      if (!context.mounted) continue;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final rect = MatrixUtils.transformRect(
        box.getTransformTo(within),
        Offset.zero & box.size,
      );
      if (!screen.contains(rect.topLeft) ||
          !screen.contains(rect.bottomRight)) {
        continue;
      }
      if (avoid != null && rect.overlaps(avoid)) continue;
      seen.add(rect);
    }
    if (seen.isEmpty) return null;
    // A stable order, so the pick depends on the random number only.
    seen.sort((a, b) {
      final byTop = a.top.compareTo(b.top);
      return byTop != 0 ? byTop : a.left.compareTo(b.left);
    });
    return seen[random.nextInt(seen.length)];
  }

  @override
  State<FlybyTarget> createState() => _FlybyTargetState();
}

class _FlybyTargetState extends State<FlybyTarget> {
  @override
  void initState() {
    super.initState();
    FlybyTarget._targets.add(context);
  }

  @override
  void dispose() {
    FlybyTarget._targets.remove(context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
