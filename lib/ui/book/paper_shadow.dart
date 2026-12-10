import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';

/// A piece whose outline its flat shadow follows (`PaperShadow.cut`). The
/// kit pieces that stand implement it: a `DieCut`, a die-cut `PencilMug`, a
/// `PencilPlank` step, a chosen `PencilChip`, a primary pull-tab
/// `PencilButton`, a `PencilCritter`, a `PencilFrameTree`.
abstract interface class PaperSilhouette {
  /// The outline in a box of [size] on a page drawn in [style], or null when
  /// the piece casts no shadow (a printed chip).
  Path? silhouetteFor(Size size, PencilStyle style);
}

/// Where a [PaperShadow] gets its shape.
enum PaperShadowKind { cut, path, mask, none }

/// A flat cast shadow under a standing piece (owner decision D4): the piece's
/// silhouette, offset by `BookTokens.shadowOffset` times the depth gap times
/// the stand value, filled in ink at `BookTokens.shadowAlpha`. One flat
/// fill: never blurred, never a box shadow, no layer. The shadow collapses
/// with its piece: as the piece folds, the shape shrinks onto the hinge and
/// its offset goes to zero.
@immutable
class PaperShadow {
  /// The child's own silhouette: a kit piece that exposes its cut path
  /// (`PencilRecord.silhouette`, `DieCut.silhouette`).
  const PaperShadow.cut()
    : kind = PaperShadowKind.cut,
      path = null,
      mask = null,
      steps = null;

  /// A path made for the piece's size.
  const PaperShadow.path(Path Function(Size size) this.path)
    : kind = PaperShadowKind.path,
      mask = null,
      steps = null;

  /// A baked mask image (a scene strip's `shadow` in `scenes.json`), drawn
  /// with a paint alpha in the piece's box, width-fitted on its foot.
  /// [steps]: the depth steps the mask was composed for, when not the
  /// piece's own.
  const PaperShadow.mask(ImageProvider this.mask, {this.steps})
    : kind = PaperShadowKind.mask,
      path = null;

  /// No shadow.
  const PaperShadow.none()
    : kind = PaperShadowKind.none,
      path = null,
      mask = null,
      steps = null;

  final PaperShadowKind kind;

  /// The shape for [PaperShadowKind.path].
  final Path Function(Size size)? path;

  /// The image for [PaperShadowKind.mask].
  final ImageProvider? mask;

  /// Depth steps that override the piece's (a mask baked at one step).
  final double? steps;

  /// The shadow's offset for a piece [steps] depth steps in front of what it
  /// falls on, standing [stand] (0 flat: no shadow shows, 1 upright).
  static Offset offsetFor(double steps, double stand) =>
      BookTokens.shadowOffset * (steps * stand.clamp(0.0, 1.0));

  /// The flat ink of a shadow on a page in [dark]: the ink at the one fixed
  /// alpha, as a paint colour (no layer).
  static Color colorOf(Color ink, {required bool dark}) =>
      ink.withValues(alpha: BookTokens.shadowAlpha(dark: dark));

  /// Fills [shape] moved by [offset] in [color] on [canvas]: the whole
  /// shadow, one path fill with a hard edge.
  static void paintPath(Canvas canvas, Path shape, Offset offset, Color color) {
    if (offset == Offset.zero) return;
    canvas.drawPath(
      shape.shift(offset),
      Paint()
        ..color = color
        ..isAntiAlias = true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PaperShadow &&
      other.kind == kind &&
      other.path == path &&
      other.mask == mask &&
      other.steps == steps;

  @override
  int get hashCode => Object.hash(kind, path, mask, steps);
}

/// Put by a `StandUp` around its piece when it casts the piece's cut
/// shadow, so a kit piece that would draw its own small cast shadow (a
/// chosen chip, a primary pull-tab) leaves it to the `StandUp`: one shadow,
/// and one that folds with the piece.
class PaperShadowCast extends InheritedWidget {
  const PaperShadowCast({super.key, required this.casts, required super.child});

  /// True: the `StandUp` casts the piece's shadow.
  final bool casts;

  /// True when a `StandUp` above [context] casts its cut shadow.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PaperShadowCast>()?.casts ??
      false;

  @override
  bool updateShouldNotify(PaperShadowCast oldWidget) =>
      casts != oldWidget.casts;
}
