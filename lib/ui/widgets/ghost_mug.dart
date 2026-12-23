// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../pencil/pencil_geometry.dart' show contourPolygons;
import '../pencil/pencil_painters.dart' show paintDashes;
import 'mug_outline.dart';

/// The ghost mug: a faint dotted pencil outline of a mug with a plus on it,
/// the last spot of the shelf. It reads as "room for one more mug"; a tap
/// opens the choice of the camera or the list ([showAddMugChoice]).
///
/// It fills the cell of a shelf mug ([size] high, as wide as the parent
/// gives), so the whole cell takes the tap, and stands on the same foot line.
/// A screen reader says [Strings.addLabel]; the outline and the plus are
/// decoration.
class GhostMug extends StatelessWidget {
  const GhostMug({super.key, required this.size, required this.onTap});

  /// The height of the cell: the shelf's mug size.
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PencilPressable(
    onTap: onTap,
    semanticLabel: Strings.addLabel,
    builder: (context, press, lift, focused) => Container(
      height: size,
      padding: const EdgeInsets.only(bottom: PencilPopUp.mugSlotRoom),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: PencilLiftChild(
          press: press,
          lift: lift,
          child: ExcludeSemantics(child: GhostMugDrawing(size: size)),
        ),
      ),
    ),
  );
}

/// The drawing of the ghost mug alone: the dotted outline and the plus, in a
/// box [size] wide (the mug fills [HomeBookTokens.ghostScale] of it).
class GhostMugDrawing extends StatelessWidget {
  const GhostMugDrawing({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final mug = size * HomeBookTokens.ghostScale;
    final height = mug * MugOutline.aspect;
    return RepaintBoundary(
      child: SizedBox(
        width: mug,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: GhostMugPainter(
                  color: c.ink,
                  strong: context.pencil.clear.on,
                ),
              ),
            ),
            // The plus sits in the middle of the body, not of the handle.
            Positioned(
              left: mug * 0.38 - mug * 0.15,
              top: height * 0.5 - mug * 0.15,
              child: const PencilIcon(PencilGlyph.plus),
            ),
          ],
        ),
      ),
    );
  }
}

/// Paints the mug of [MugOutlinePainter] as a dashed pencil line: the body
/// and the handle, each a closed ring, in [color] at the ghost alpha.
class GhostMugPainter extends CustomPainter {
  const GhostMugPainter({required this.color, this.strong = false});

  final bool strong;

  final Color color;

  /// The handle as one closed ring (the outline painter draws it as two
  /// open curves, which would leave the ends of a dashed line loose).
  static Path handleRing(Size size) {
    final w = size.width;
    final h = size.height;
    final x = w * 0.74;
    final reach = w * 0.98;
    return Path()
      ..moveTo(x, h * 0.2)
      ..cubicTo(reach, h * 0.14, reach, h * 0.72, x - w * 0.02, h * 0.7)
      ..lineTo(x - w * 0.015, h * 0.59)
      ..cubicTo(w * 0.9, h * 0.6, w * 0.9, h * 0.28, x - w * 0.005, h * 0.31)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    var seed = 11;
    for (final path in [MugOutlinePainter.body(size), handleRing(size)]) {
      for (final ring in contourPolygons(path, step: 1.2)) {
        paintDashes(
          canvas,
          ring,
          color,
          alpha: strong ? 1 : HomeBookTokens.ghostAlpha,
          width: strong ? 2.6 : 1.7,
          seed: seed++,
        );
      }
    }
  }

  @override
  bool shouldRepaint(GhostMugPainter old) =>
      old.color != color || old.strong != strong;
}

/// The word under the ghost mug, where a mug's name stands: the same text
/// size, lighter. A tap does what the ghost does. Hidden from screen readers,
/// which have the ghost's own label.
class GhostName extends StatelessWidget {
  const GhostName({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Text(
          Strings.addLabel,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: pencilLabelStyle(
            context,
            AppTextSizes.bodySmall,
            context.pencil.colors.ink.withValues(
              alpha: context.pencil.clear.on
                  ? 1
                  : HomeBookTokens.ghostAlpha + 0.3,
            ),
          ),
        ),
      ),
    ),
  );
}
