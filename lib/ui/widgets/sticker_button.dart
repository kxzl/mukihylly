// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// A round icon button drawn as a sticker: a filled disc with a thick outline,
/// so it stays readable on any picture behind it.
// TODO(design): pencil-line icons replace the Material icons (style guide 6).
class StickerButton extends StatelessWidget {
  const StickerButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;

  /// What a screen reader says. Also the tooltip.
  final String label;
  final VoidCallback onPressed;

  /// Side of the disc. Also the touch target.
  static const double _size = 44;
  static const double _outline = 3;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Tooltip(
          message: label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onPressed,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                shape: BoxShape.circle,
                border: Border.all(
                  color: colors.surfaceContainerLowest,
                  width: _outline,
                ),
              ),
              child: SizedBox(
                width: _size,
                height: _size,
                child: Icon(icon, color: colors.onSurface),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
