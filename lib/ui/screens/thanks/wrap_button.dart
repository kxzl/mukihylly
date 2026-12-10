// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../pencil/pencil.dart';
import '../../pencil/pencil_painters.dart' show PillPainter;

/// The kit button for labels that must never be cut off: a [PencilButton]
/// whose label wraps instead of ending in an ellipsis. The tip buttons carry
/// the price, and at text scale 2.0 a long Finnish or Norwegian name plus a
/// price does not fit on one line. Same pill, wash, press and semantics as
/// [PencilButton] (a pull-tab: a primary one stands, the others are printed);
/// built from the kit's [PencilPressable] and [PillPainter].
class WrapButton extends StatelessWidget {
  const WrapButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.index = 0,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  /// The place among its neighbours: seeds the cut.
  final int index;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    final washed = primary && onPressed != null;
    final color = onPressed == null
        ? c.inkSoft
        : (washed ? style.onPrimaryWash : c.ink);
    return PencilPressable(
      onTap: onPressed,
      builder: (context, press, lift, focused) => ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: PencilTokens.buttonHeight,
          minWidth: AppSizes.tap * 2,
        ),
        child: CustomPaint(
          painter: PillPainter(
            style,
            accent: washed ? c.primary : null,
            wash: style.primaryWash,
            seed: 2 + pencilHash(index) % 8,
            focused: focused,
            pullTab: true,
            printed: !washed,
            standing: washed,
            press: press,
            lift: lift,
          ),
          child: PencilLiftChild(
            press: press,
            lift: lift,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal:
                    PencilTokens.buttonBand +
                    PencilTokens.calmSide +
                    AppSpacing.m +
                    PencilPopUp.slotWidth,
                vertical: AppSpacing.s,
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.only(
                    bottom: PencilTokens.labelLift,
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: pencilLabelStyle(
                      context,
                      AppTextSizes.button,
                      color,
                      weight: AppFontWeights.title,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
