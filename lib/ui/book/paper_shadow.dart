import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../theme/app_theme.dart';

/// Where a [PaperShadow] gets its shape.
enum PaperShadowKind { cut, path, mask, none }

/// A flat cast shadow under a standing piece (owner decision D4): the piece's
/// silhouette, offset by `BookTokens.shadowOffset` times the depth gap times
/// the stand value, filled in ink at `BookTokens.shadowAlpha`. One flat
/// fill: never blurred, never a box shadow, no layer.
@immutable
class PaperShadow {
  /// The child's own silhouette: a kit piece that exposes its cut path
  /// (`PencilRecord.silhouette`, `DieCut.silhouette`).
  const PaperShadow.cut()
    : kind = PaperShadowKind.cut,
      path = null,
      mask = null;

  /// A path made for the piece's size.
  const PaperShadow.path(Path Function(Size size) this.path)
    : kind = PaperShadowKind.path,
      mask = null;

  /// A baked mask image (a scene strip's `shadow` in `scenes.json`), drawn
  /// with a paint alpha at the strip's anchor and box.
  const PaperShadow.mask(ImageProvider this.mask)
    : kind = PaperShadowKind.mask,
      path = null;

  /// No shadow.
  const PaperShadow.none()
    : kind = PaperShadowKind.none,
      path = null,
      mask = null;

  final PaperShadowKind kind;

  /// The shape for [PaperShadowKind.path].
  final Path Function(Size size)? path;

  /// The image for [PaperShadowKind.mask].
  final ImageProvider? mask;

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
      other.mask == mask;

  @override
  int get hashCode => Object.hash(kind, path, mask);
}
