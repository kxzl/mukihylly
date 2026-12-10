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

  /// The outline of a box of [size]: for a rectangular piece (a plate, a
  /// frame), `const PaperShadow.path(PaperShadow.boxOf)`. A tear-off, so
  /// the shadow is equal from build to build and is not painted again.
  static Path boxOf(Size size) => Path()..addRect(Offset.zero & size);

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
  const PaperShadowCast({
    super.key,
    required this.casts,
    this.slot,
    required super.child,
  });

  /// True: the `StandUp` casts the piece's shadow.
  final bool casts;

  /// Where a piece deeper down hands in its outline (a `StandUp` with a cut
  /// shadow whose child is not a [PaperSilhouette] itself), or null.
  final PaperSilhouetteSlot? slot;

  /// True when a `StandUp` above [context] casts its cut shadow.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PaperShadowCast>()?.casts ??
      false;

  /// A kit piece calls this from its build: when it sits deeper inside a
  /// `StandUp` with a cut shadow (behind a `MugPicture`, a `ShelfMug`, a
  /// `PencilPressable`), its outline becomes the shadow.
  static void claim(BuildContext context, PaperSilhouette piece) => context
      .getInheritedWidgetOfExactType<PaperShadowCast>()
      ?.slot
      ?.claim(piece, context);

  @override
  bool updateShouldNotify(PaperShadowCast oldWidget) =>
      casts != oldWidget.casts || slot != oldWidget.slot;
}

/// The piece whose outline a `StandUp`'s cut shadow follows when the
/// `StandUp`'s own child is not a [PaperSilhouette]: the last piece that
/// claimed it, at its place in the `StandUp`'s box.
class PaperSilhouetteSlot extends ChangeNotifier {
  PaperSilhouette? _piece;
  BuildContext? _context;

  /// The claimed piece, or null when there is none (or it has gone).
  PaperSilhouette? get piece => _context?.mounted ?? false ? _piece : null;

  /// Where [piece] is built.
  BuildContext? get context => _context?.mounted ?? false ? _context : null;

  void claim(PaperSilhouette piece, BuildContext context) {
    if (identical(piece, _piece) && identical(context, _context)) return;
    _piece = piece;
    _context = context;
    // Built in this frame: the shadow follows it after the frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) notifyListeners();
    });
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
