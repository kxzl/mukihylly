// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';

/// A round icon button drawn as a sticker: a filled disc with a thick outline,
/// so it stays readable on any picture behind it.
///
/// The [pencil] glyph is drawn in the middle of the disc. Glyphs are drawn
/// optically centred on their grid (see `tools/icons/gen_icons.py`), so no
/// offset is needed here.
class StickerButton extends StatelessWidget {
  const StickerButton({
    super.key,
    required this.pencil,
    required this.label,
    required this.onPressed,
  });

  final PencilGlyph pencil;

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
                child: Center(child: PencilIcon(pencil)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
