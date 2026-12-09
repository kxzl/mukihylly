// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';

/// A round icon button on the pencil kit: a paper disc with a pencil outline
/// ([PencilStickerButton]), so it stays readable on any picture behind it.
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
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xs),
      // The tooltip stays for a pointer; the kit button already speaks the
      // label, so the tooltip adds no second node for a screen reader.
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: PencilStickerButton(
          glyph: pencil,
          label: label,
          onPressed: onPressed,
        ),
      ),
    );
  }
}
