import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import 'paper_shadow.dart';

/// A kit piece cut out of paper: a white margin of [margin] dp around
/// [silhouette], with a pencil line on the margin's outer edge, then [child]
/// on top (style guide, "Hybrid kit": die-cut pieces). Two flat strokes and a
/// fill under the child: no layer, no blur.
///
/// [silhouette] is the piece's outline in its own box (the same path its
/// `PaperShadow.cut` follows). The margin grows outward, past the box: leave
/// [margin] of room around a die-cut piece.
class DieCut extends StatelessWidget implements PaperSilhouette {
  const DieCut({
    super.key,
    required this.silhouette,
    this.margin = BookTokens.dieCutMargin,
    required this.child,
  });

  /// The piece's outline for a box of the given size.
  final Path Function(Size size) silhouette;

  /// Width of the paper margin, in dp.
  final double margin;

  final Widget child;

  /// The silhouette: its flat shadow follows the cut, margin included only
  /// as far as the outline goes.
  @override
  Path silhouetteFor(Size size, PencilStyle style) => silhouette(size);

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    return CustomPaint(
      painter: DieCutPainter(
        silhouette: silhouette,
        margin: margin,
        paper: style.colors.card,
        line: style.colors.pencil,
      ),
      child: child,
    );
  }
}

/// Paints the margin of a [DieCut]: the outline stroked twice, the line
/// colour a little wider than the paper, so a thin pencil line shows at the
/// outer edge.
class DieCutPainter extends CustomPainter {
  DieCutPainter({
    required this.silhouette,
    required this.margin,
    required this.paper,
    required this.line,
  });

  final Path Function(Size size) silhouette;
  final double margin;
  final Color paper;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || margin <= 0) return;
    final path = silhouette(size);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = (margin + PencilTokens.lineWidth) * 2
      ..color = line;
    canvas.drawPath(path, stroke);
    canvas.drawPath(
      path,
      stroke
        ..strokeWidth = margin * 2
        ..color = paper,
    );
    canvas.drawPath(path, Paint()..color = paper);
  }

  @override
  bool shouldRepaint(DieCutPainter old) =>
      old.silhouette != silhouette ||
      old.margin != margin ||
      old.paper != paper ||
      old.line != line;
}
