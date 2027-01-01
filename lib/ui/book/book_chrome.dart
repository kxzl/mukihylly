import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../ui_scale.dart';
import 'swing_sign.dart';

/// The top of a book page, pinned on the back wall: the title on its paper
/// sign in the middle, the [DogEarBack] on the left when [back] is true, and
/// [ribbon] (a [RibbonBookmark]) on the right.
///
/// It spans the page from its left edge, so the Back corner is the very corner
/// of the screen; everything else starts after the gutter. Both sides take the
/// same room while the sign has enough left, so it stays centred; on a narrow
/// phone with large text the empty side gives its room to the sign.
class BookHeader extends StatelessWidget {
  const BookHeader({
    super.key,
    required this.title,
    this.joints = const [],
    this.subtitle,
    this.back = false,
    this.leading,
    this.ribbon,
    this.signSize = PencilTokens.handJitterFrom,
    this.stringLength = 12,
  });

  final String title;

  /// `Mug.nameJoints` when [title] is a mug's name.
  final List<String> joints;

  /// A line on a slip under the sign (the number of mugs), or null.
  final String? subtitle;

  /// Show the dog-ear corner (Back) on the left.
  final bool back;

  /// A button on the left in place of the dog-ear, or
  /// null. It takes the same room as the dog-ear.
  final Widget? leading;

  /// The bookmark on the right, or null.
  final RibbonBookmark? ribbon;

  /// Size of the sign's hand lettering, and the length of its strings.
  final double signSize;
  final double stringLength;

  /// About the room each side takes at normal text.
  static const double side = BookTokens.ribbonWidth + AppSpacing.s;

  /// The least room the sign keeps before the sides stop matching.
  static const double _signRoom = 150;

  @override
  Widget build(BuildContext context) {
    final gutter = BookGutter.width;
    // Both sides without the gutter: the sign is centred on the page between
    // the gutter and the page stack.
    final left = leading != null
        ? side
        : back
        ? DogEarBack.sizeOf(context).width - gutter
        : 0.0;
    final right = ribbon?.sizeOf(context).width ?? 0;
    final sign = Semantics(
      header: true,
      child: SwingSign(
        title: title,
        joints: joints,
        size: signSize,
        stringLength: stringLength,
      ),
    );
    final subtitle = this.subtitle;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = math.max(left, right);
        final centred = constraints.maxWidth - gutter - 2 * wide >= _signRoom;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: gutter + (centred ? wide : left),
              child: leading != null
                  ? Padding(
                      padding: EdgeInsets.only(left: gutter),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: leading,
                      ),
                    )
                  : back
                  ? const Align(
                      alignment: Alignment.topLeft,
                      child: DogEarBack(),
                    )
                  : null,
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // A title of several words wraps at its spaces; one long
                  // word shrinks, so no word ever breaks.
                  title.contains(' ')
                      ? sign
                      : FittedBox(fit: BoxFit.scaleDown, child: sign),
                  if (subtitle != null) _SignSlip(subtitle),
                ],
              ),
            ),
            SizedBox(
              width: centred ? wide : right,
              child: Align(alignment: Alignment.topRight, child: ribbon),
            ),
          ],
        );
      },
    );
  }
}

/// The small slip of paper under the sign. Words only: no frame that looks
/// like a button.
class _SignSlip extends StatelessWidget {
  const _SignSlip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.pencil.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.card,
          border: context.pencil.clear
              ? Border.all(color: colors.ink, width: 2)
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              text,
              maxLines: 1,
              style: pencilLabelStyle(
                context,
                AppTextSizes.word,
                colors.ink,
                weight: AppFontWeights.title,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The size [word] takes on a corner or a ribbon.
Size _wordSize(BuildContext context, String word) {
  final painter = TextPainter(
    text: TextSpan(text: word, style: _wordStyle(context)),
    textDirection: TextDirection.ltr,
    textScaler: cappedTextScaler(context, AppTextSizes.word),
    maxLines: 1,
  )..layout();
  final size = painter.size;
  painter.dispose();
  return size;
}

TextStyle _wordStyle(BuildContext context) => pencilLabelStyle(
  context,
  AppTextSizes.word,
  context.pencil.colors.noteInk,
  weight: AppFontWeights.title,
);

/// An icon with its word under it, on the ribbon and the Back corner.
class _IconWord extends StatelessWidget {
  const _IconWord(this.glyph, this.word, {required this.ink});

  final PencilGlyph glyph;
  final String word;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PencilIcon(glyph, size: AppIconSizes.medium, ink: ink),
          Text(
            word,
            maxLines: 1,
            softWrap: false,
            textScaler: cappedTextScaler(context, AppTextSizes.word),
            style: _wordStyle(context).copyWith(color: ink),
          ),
        ],
      ),
    );
  }
}

/// The ribbon bookmark that hangs from the top edge of the page: it opens
/// Settings on Home (owner decision D2). A flat ribbon with a notched end, the
/// [glyph] on it and [label] in words under the icon; at least 60 x 96 dp,
/// and wider for a longer word.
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

  /// The hit box under [context]. Shorter on a low screen, where it sets the
  /// height of the header band.
  Size sizeOf(BuildContext context) {
    final word = _wordSize(context, label);
    final low = BookTokens.isLow(MediaQuery.sizeOf(context));
    return Size(
      math.max(BookTokens.ribbonWidth, word.width + 2 * AppSpacing.sm),
      math.max(
        low ? BookTokens.dogEarHeight : BookTokens.ribbonHit.height,
        AppIconSizes.medium +
            word.height +
            RibbonPainter.notch +
            2 * (low ? AppSpacing.xs : AppSpacing.s),
      ),
    );
  }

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
          size: sizeOf(context),
          child: CustomPaint(
            painter: RibbonPainter(
              fill: colors.noteFill(tint),
              line: colors.pencil,
              width: PencilTokens.lineWidth * context.pencil.lineScale,
            ),
            child: Padding(
              padding: const EdgeInsets.only(bottom: RibbonPainter.notch),
              child: Center(
                child: _IconWord(glyph, label, ink: colors.noteInk),
              ),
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
  RibbonPainter({
    required this.fill,
    required this.line,
    this.width = PencilTokens.lineWidth,
  });

  final double width;
  final Color fill;
  final Color line;

  /// The paper stops this far inside its hit box, and the notch is this deep.
  static const double margin = 4, notch = 10;

  /// The ribbon's outline in a box of [size].
  static Path shape(Size size) {
    const l = margin;
    final r = size.width - margin;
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
        ..strokeWidth = width
        ..color = line,
    );
  }

  @override
  bool shouldRepaint(RibbonPainter old) => old.fill != fill || old.line != line;
}

/// Back as the page's top-left corner folded over (owner decision D2): the
/// back glyph and the word, on a corner of at least 80 x 64 dp that is active
/// to the very edge of the screen. Goes back with `AppRoutes.back`.
class DogEarBack extends StatelessWidget {
  const DogEarBack({super.key});

  /// The size of the corner under [context]: it grows with the word.
  static Size sizeOf(BuildContext context) {
    final word = _wordSize(context, Strings.back);
    return Size(
      math.max(BookTokens.dogEarWidth, word.width + 3 * AppSpacing.sm),
      math.max(
        BookTokens.dogEarHeight,
        AppIconSizes.medium + word.height + AppSpacing.sm,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pencil.colors;
    return Tooltip(
      message: Strings.back,
      excludeFromSemantics: true,
      child: PencilPressable(
        onTap: () => AppRoutes.back(context),
        semanticLabel: Strings.back,
        builder: (context, press, lift, focused) => SizedBox.fromSize(
          size: sizeOf(context),
          child: CustomPaint(
            painter: DogEarPainter(
              fold: colors.card,
              under: colors.paperEdge,
              line: colors.pencil,
              width: PencilTokens.lineWidth * context.pencil.lineScale,
            ),
            child: Center(
              child: _IconWord(PencilGlyph.back, Strings.back, ink: colors.ink),
            ),
          ),
        ),
      ),
    );
  }
}

/// The folded corner: the page's corner turned over, its far tip folded once
/// more so it still reads as paper.
class DogEarPainter extends CustomPainter {
  DogEarPainter({
    required this.fold,
    required this.under,
    required this.line,
    this.width = PencilTokens.lineWidth,
  });

  final double width;

  final Color fold;
  final Color under;
  final Color line;

  /// The side of the folded tip.
  static const double tip = 16;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final flap = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h - tip)
      ..lineTo(w - tip, h)
      ..lineTo(0, h)
      ..close();
    final turned = Path()
      ..moveTo(w, h - tip)
      ..lineTo(w - tip, h - tip)
      ..lineTo(w - tip, h)
      ..close();
    final pencil = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = line;
    canvas.drawPath(flap, Paint()..color = fold);
    canvas.drawPath(flap, pencil);
    canvas.drawPath(turned, Paint()..color = under);
    canvas.drawPath(turned, pencil);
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
