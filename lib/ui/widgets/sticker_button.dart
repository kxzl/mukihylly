// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';

/// A round icon button drawn as a sticker: a filled disc with a thick outline,
/// so it stays readable on any picture behind it.
///
/// Give it a [pencil] glyph. [icon] (a Material icon) is the old way and is
/// being replaced screen by screen; exactly one of the two is needed.
class StickerButton extends StatelessWidget {
  const StickerButton({
    super.key,
    this.pencil,
    this.icon,
    required this.label,
    required this.onPressed,
  }) : assert((pencil == null) != (icon == null));

  final PencilGlyph? pencil;
  final IconData? icon;

  /// What a screen reader says. Also the tooltip.
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final sticker = context.appSticker;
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
                color: colors.card,
                shape: BoxShape.circle,
                border: Border.fromBorderSide(sticker.outline),
              ),
              child: SizedBox(
                width: AppSticker.iconStickerSize,
                height: AppSticker.iconStickerSize,
                child: pencil != null
                    ? Center(child: PencilIcon(pencil!))
                    : Icon(icon, color: colors.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
