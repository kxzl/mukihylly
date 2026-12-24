// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/mug.dart';
import '../../theme/app_theme.dart';
import '../catalog_images_scope.dart';
import '../catalog_scope.dart';
import '../pencil/pencil.dart';
import '../pencil/pencil_geometry.dart' show contourPolygons;
import '../pencil/pencil_painters.dart' show MugPainter, paintDashes;
import 'mug_picture.dart';
import 'picture_rings.dart';

/// A mug the user does not have, in its own place on the page of its series:
/// the catalog picture, pale, with a dashed line round it (owner decision
/// 2026-12-22). The line follows the mug; round a plain photo it follows the
/// print card. A mug with no picture is only the dashed line of its pencil mug.
///
/// It takes the room of a [MugPicture] of the same [size], so nothing moves
/// when the mug is marked. Decoration: the caller says the name.
class MissingMug extends StatelessWidget {
  const MissingMug({
    super.key,
    required this.mug,
    required this.size,
    this.slotRoom = PencilPopUp.mugSlotRoom,
    this.empty = false,
  });

  final Mug mug;

  /// Width and height of the frame.
  final double size;

  /// Room under a cut-out for its slot line. 0 on a plank whose mugs stand
  /// in no slot (Overview), so the missing ones stand like the others.
  final double slotRoom;

  /// True for the dashed line alone, where the mug is too small for a word
  /// (the Overview steps in the Clear look): an empty place.
  final bool empty;

  @override
  Widget build(BuildContext context) {
    final source = mugSourceOf(context, mug);
    return PictureRingsBuilder(
      // A plain photo is opaque to its edges: nothing to look for.
      image: source.cutout ? source.image : null,
      // An empty place still has to look like a mug.
      holes: context.pencil.clear,
      builder: (context, rings, {required failed}) =>
          _build(context, source, rings, failed: failed),
    );
  }

  Widget _build(
    BuildContext context,
    MugSource source,
    PictureRings? rings, {
    required bool failed,
  }) {
    final image = failed ? null : source.image;
    if (image == null) {
      final catalog = CatalogScope.of(context).catalog;
      return _dashed(
        context,
        contourPolygons(
          MugPainter.edgeOf(
            MugPicture.shapeOf(mug, catalog),
            Size.square(size),
          ),
          step: 1.2,
        ),
      );
    }
    // Where the same picture is on a mug the user has (`MugImage`).
    final Rect box;
    final List<List<Offset>> lines;
    if (source.cutout) {
      final side = size - slotRoom;
      box = Rect.fromLTWH((size - side) / 2, 0, side, side);
      lines = [
        for (final ring in rings ?? const <List<Offset>>[])
          [for (final p in ring) box.topLeft + p * side],
      ];
    } else {
      box = PencilMugPrint.photoRect(size);
      lines = [];
    }
    final pixels = (box.longestSide * MediaQuery.devicePixelRatioOf(context))
        .ceil();
    return _dashed(
      context,
      // A picture with no edge of its own gets the dashed line of a card.
      lines.isEmpty && rings != null
          ? contourPolygons(
              Path()..addRRect(
                RRect.fromRectAndRadius(
                  box.inflate(2),
                  const Radius.circular(4),
                ),
              ),
              step: 1.2,
            )
          : lines,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          box.left,
          box.top,
          size - box.right,
          size - box.bottom,
        ),
        child: Image(
          image: ResizeImage(
            image,
            width: pixels,
            height: pixels,
            policy: ResizeImagePolicy.fit,
          ),
          // On the image paint itself: no layer.
          opacity: AlwaysStoppedAnimation(
            context.pencil.clear ? .5 : HomeBookTokens.missingPale,
          ),
          fit: BoxFit.contain,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    );
  }

  Widget _dashed(BuildContext context, PictureRings lines, {Widget? child}) =>
      RepaintBoundary(
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
            foregroundPainter: DashedRingsPainter(
              lines,
              context.pencil.colors.ink,
              strong: context.pencil.clear,
            ),
            child: empty ? null : child,
          ),
        ),
      );
}

/// Dashed pencil lines along the closed [rings].
class DashedRingsPainter extends CustomPainter {
  const DashedRingsPainter(this.rings, this.color, {this.strong = false});

  /// A thick black line in place of the pencil dashes.
  final bool strong;

  final PictureRings rings;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, ring) in rings.indexed) {
      paintDashes(
        canvas,
        ring,
        color,
        alpha: strong ? 1 : HomeBookTokens.missingLine,
        width: strong ? 3 : 1.7,
        seed: 11 + i,
      );
    }
  }

  @override
  bool shouldRepaint(DashedRingsPainter old) =>
      old.color != color ||
      old.strong != strong ||
      !sameRings(old.rings, rings);
}
