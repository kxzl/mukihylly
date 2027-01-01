// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import '../../routes.dart';
import '../../ui_scale.dart';
import '../../widgets/add_mug.dart';

/// "Camera" and "Find a mug", printed on the page under the scene. On
/// paper of its own, so the shelf can scroll under it.
class ShelfActions extends StatelessWidget {
  const ShelfActions({super.key});

  @override
  Widget build(BuildContext context) {
    final roomy = UiScale.isRoomy(context);
    Widget button({
      required String key,
      required String label,
      required PencilGlyph glyph,
      required bool primary,
      required VoidCallback onPressed,
    }) => Expanded(
      // "Kamera" is one long word: huge text gives it a little more width.
      flex: roomy && primary ? 9 : 8,
      child: PencilButton(
        key: ValueKey(key),
        label: label,
        glyph: roomy ? null : glyph,
        primary: primary,
        index: primary ? 0 : 1,
        // Huge text takes a third line, so no word is cut.
        maxLines: roomy ? 3 : 2,
        tight: true,
        onPressed: onPressed,
      ),
    );
    return ColoredBox(
      color: context.pencil.colors.paper,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.m,
          roomy ? AppSpacing.s : AppSpacing.sm,
          AppSpacing.m,
          roomy ? 0 : AppSpacing.s,
        ),
        child: MediaQuery.withClampedTextScaling(
          // Two words side by side must still be words.
          maxScaleFactor: UiScale.roomyButtonText,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: BookTokens.floorColumn,
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.s,
                  children: [
                    button(
                      key: 'shelf-camera',
                      label: Strings.scanSign,
                      glyph: PencilGlyph.camera,
                      primary: true,
                      onPressed: () => openCamera(context),
                    ),
                    button(
                      key: 'shelf-find',
                      label: Strings.findMug,
                      glyph: PencilGlyph.search,
                      primary: false,
                      onPressed: () =>
                          Navigator.of(context).pushNamed(AppRoutes.find),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
