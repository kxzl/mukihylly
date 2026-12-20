// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import 'swing_sign.dart';

/// The top of a book page, pinned on the back wall: the title on its paper
/// sign in the middle, the [DogEarBack] on the left when [back] is true, and
/// [ribbon] (a [RibbonBookmark]) on the right. Both sides take the same room,
/// so the sign stays centred.
class BookHeader extends StatelessWidget {
  const BookHeader({
    super.key,
    required this.title,
    this.back = false,
    this.leading,
    this.ribbon,
    this.signSize = PencilTokens.handJitterFrom,
    this.stringLength = 12,
  });

  final String title;

  /// Show the dog-ear corner (Back) on the left.
  final bool back;

  /// A button on the left in place of the dog-ear (Home's scan button), or
  /// null. It takes the same room as the dog-ear.
  final Widget? leading;

  /// The bookmark on the right, or null.
  final Widget? ribbon;

  /// Size of the sign's hand lettering, and the length of its strings.
  final double signSize;
  final double stringLength;

  /// The room each side takes.
  static const double side = BookTokens.ribbonWidth + AppSpacing.s;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: side,
          child: leading != null
              ? Align(alignment: Alignment.topLeft, child: leading)
              : back
              ? const Align(alignment: Alignment.topLeft, child: DogEarBack())
              : null,
        ),
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Semantics(
                header: true,
                child: SwingSign(
                  title: title,
                  size: signSize,
                  stringLength: stringLength,
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          width: side,
          child: Align(alignment: Alignment.topRight, child: ribbon),
        ),
      ],
    );
  }
}

/// The ribbon bookmark that hangs from the top edge of the page: it opens
/// Settings on Home (owner decision D2). A 48 x 96 dp hit area, a flat
/// ribbon with a notched end and the [glyph] on it, labelled [label] for
/// screen readers and as a tooltip.
class RibbonBookmark extends StatelessWidget {
  const RibbonBookmark({
    super.key,
    required this.label,
    required this.onPressed,
    this.glyph = PencilGlyph.settings,
    this.tint = PencilTint.lavender,
  });

  final String label;
  final VoidCallback onPressed;
  final PencilGlyph glyph;
  final PencilTint tint;

  @override
  Widget build(BuildContext context) {
    final colors = context.pencil.colors;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: PencilPressable(
        onTap: onPressed,
        semanticLabel: label,
        builder: (context, press, lift, focused) => SizedBox.fromSize(
          size: BookTokens.ribbonHit,
          child: CustomPaint(
            painter: RibbonPainter(
              fill: colors.noteFill(tint),
              line: colors.pencil,
            ),
            child: Align(
              alignment: const Alignment(0, 0.35),
              child: PencilIcon(glyph, size: 28, ink: colors.noteInk),
            ),
          ),
        ),
      ),
    );
  }
}

/// The ribbon: a band from the top edge, narrower than its hit box, with a
/// V notch cut in its free end.
class RibbonPainter extends CustomPainter {
  RibbonPainter({required this.fill, required this.line});

  final Color fill;
  final Color line;

  /// The ribbon is this wide inside its hit box, and the notch this deep.
  static const double width = 32, notch = 10;

  /// The ribbon's outline in a box of [size].
  static Path shape(Size size) {
    final l = (size.width - width) / 2;
    final r = l + width;
    return Path()
      ..moveTo(l, 0)
      ..lineTo(r, 0)
      ..lineTo(r, size.height)
      ..lineTo(size.width / 2, size.height - notch)
      ..lineTo(l, size.height)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = shape(size);
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = PencilTokens.lineWidth
        ..color = line,
    );
  }

  @override
  bool shouldRepaint(RibbonPainter old) => old.fill != fill || old.line != line;
}

/// Back as the page's top-left corner folded over (owner decision D2): a
/// 48 dp corner with the back glyph, labelled [Strings.back]. Goes back with
/// `AppRoutes.back`.
class DogEarBack extends StatelessWidget {
  const DogEarBack({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.pencil.colors;
    return Tooltip(
      message: Strings.back,
      excludeFromSemantics: true,
      child: PencilPressable(
        onTap: () => AppRoutes.back(context),
        semanticLabel: Strings.back,
        builder: (context, press, lift, focused) => SizedBox.square(
          dimension: BookTokens.dogEar,
          child: CustomPaint(
            painter: DogEarPainter(
              fold: colors.card,
              under: colors.paperEdge,
              line: colors.pencil,
            ),
            child: const Align(
              alignment: Alignment(-0.45, -0.45),
              child: PencilIcon(PencilGlyph.back, size: 24),
            ),
          ),
        ),
      ),
    );
  }
}

/// The folded corner: a triangle of the page's back over the corner, with
/// a flat band of the page under it along the fold.
class DogEarPainter extends CustomPainter {
  DogEarPainter({required this.fold, required this.under, required this.line});

  final Color fold;
  final Color under;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final corner = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(corner, Paint()..color = under);
    final flap = Path()
      ..moveTo(w, 0)
      ..lineTo(w * 0.86, h * 0.86)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(flap, Paint()..color = fold);
    canvas.drawPath(
      flap,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = PencilTokens.lineWidth
        ..color = line,
    );
  }

  @override
  bool shouldRepaint(DogEarPainter old) =>
      old.fold != fold || old.under != under || old.line != line;
}

/// The gutter at the spine: flat ink bands at the left edge of the page
/// (`BookTokens.gutterBands`, `gutterAlphas`). No gradient, no layer.
class BookGutter extends StatelessWidget {
  const BookGutter({super.key});

  /// The width of all bands together.
  static double get width =>
      BookTokens.gutterBands.fold(0.0, (sum, w) => sum + w);

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size(width, double.infinity),
        painter: GutterPainter(context.pencil.colors.ink),
      ),
    );
  }
}

/// Paints the gutter bands from the left edge inward.
class GutterPainter extends CustomPainter {
  GutterPainter(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    var x = 0.0;
    for (var i = 0; i < BookTokens.gutterBands.length; i++) {
      final w = BookTokens.gutterBands[i];
      canvas.drawRect(
        Rect.fromLTWH(x, 0, w, size.height),
        Paint()..color = ink.withValues(alpha: BookTokens.gutterAlphas[i]),
      );
      x += w;
    }
  }

  @override
  bool shouldRepaint(GutterPainter old) => old.ink != ink;
}

/// The page stack: thin pencil lines along the right and the bottom edge,
/// the pages under this one. Fills its parent and takes no taps.
class PageStackEdge extends StatelessWidget {
  const PageStackEdge({super.key, this.bottom = true});

  /// Draw the lines along the bottom edge too (under the tabs on Home).
  final bool bottom;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: PageStackPainter(
          line: context.pencil.colors.ink,
          paper: context.pencil.colors.card,
          bottom: bottom,
        ),
      ),
    );
  }
}

/// Paints the page stack lines.
class PageStackPainter extends CustomPainter {
  PageStackPainter({
    required this.line,
    required this.paper,
    required this.bottom,
  });

  final Color line;
  final Color paper;
  final bool bottom;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = BookTokens.stackLineGap;
    final edge = BookTokens.stackEdge;
    final paint = Paint()
      ..color = line.withValues(alpha: BookTokens.stackLineAlpha)
      ..strokeWidth = 1;
    final fill = Paint()..color = paper;
    canvas.drawRect(
      Rect.fromLTWH(size.width - edge, 0, edge, size.height),
      fill,
    );
    if (bottom) {
      canvas.drawRect(
        Rect.fromLTWH(0, size.height - edge, size.width, edge),
        fill,
      );
    }
    for (var i = 0; i < BookTokens.stackLines; i++) {
      final d = 0.5 + i * gap;
      final x = size.width - edge + d;
      canvas.drawLine(Offset(x, d), Offset(x, size.height - d), paint);
      if (bottom) {
        final y = size.height - edge + d;
        canvas.drawLine(Offset(d, y), Offset(size.width - d, y), paint);
      }
    }
  }

  @override
  bool shouldRepaint(PageStackPainter old) =>
      old.line != line || old.paper != paper || old.bottom != bottom;
}
