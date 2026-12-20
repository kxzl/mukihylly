// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import '../missing/dotted_rule.dart';

/// The last page of a long shelf, like the back of a book: a dotted rule, a
/// small pencil mug, "That is every mug on your shelf." and "Fin.", and the
/// book's small print. Printed flat on the page, static, and only built when
/// the shelf is longer than one screen ([ShelfView]).
class ShelfColophon extends StatelessWidget {
  const ShelfColophon({super.key});

  @override
  Widget build(BuildContext context) {
    final ink = context.pencil.colors.ink;
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.l,
        AppSpacing.l,
        AppSpacing.m,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const DottedRule(),
          const SizedBox(height: AppSpacing.m),
          PencilIcon(PencilGlyph.mug, size: 48, ink: ink),
          const SizedBox(height: AppSpacing.s),
          Text(
            Strings.colophonEnd,
            textAlign: TextAlign.center,
            style: theme.bodyLarge?.copyWith(color: ink),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            Strings.colophonFin,
            textAlign: TextAlign.center,
            style: theme.headlineSmall?.copyWith(color: ink),
          ),
          const SizedBox(height: AppSpacing.m),
          Text(
            Strings.colophonPrint,
            textAlign: TextAlign.center,
            style: pencilLabelStyle(
              context,
              AppTextSizes.tag,
              ink,
              weight: AppFontWeights.body,
            ),
          ),
        ],
      ),
    );
  }
}
