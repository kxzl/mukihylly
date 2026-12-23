// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import '../../pencil/pencil.dart';

/// Parts of a page of the book that is printed flat on the floor sheet: text
/// and pencil rules (owner decisions D1 and D6). Nothing here stands up.

/// A flat 1 dp pencil rule between two printed rows: no shadow, no layer.
class PrintedRule extends StatelessWidget {
  const PrintedRule({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.pencil.colors.inkSoft.withValues(
      alpha: context.pencil.clear.on ? 1 : DetailBookTokens.ruleAlpha,
    ),
    child: SizedBox(
      height: context.pencil.clear.on ? 1.5 : 1,
      width: double.infinity,
    ),
  );
}

/// The room a floor sliver keeps clear of the spine and of the page stack.
EdgeInsets printedSides({double top = 0, double bottom = 0}) =>
    EdgeInsets.fromLTRB(
      BookGutter.width + AppSpacing.m,
      top,
      BookTokens.stackEdge + AppSpacing.m,
      bottom,
    );

/// A row title, printed in the ink.
TextStyle printedTitle(BuildContext context) => pencilLabelStyle(
  context,
  AppTextSizes.field,
  context.pencil.colors.ink,
  weight: AppFontWeights.title,
).copyWith(height: 1.2);

/// A line of small print, in the soft ink.
TextStyle printedMeta(BuildContext context) => pencilLabelStyle(
  context,
  AppTextSizes.body,
  context.pencil.colors.inkSoft,
  weight: AppFontWeights.body,
).copyWith(height: 1.25);

/// What a screen reader says for a [title] and its [detail]: the two texts
/// with a comma between them.
String printedLabel(String title, String detail) => '$title, $detail';
