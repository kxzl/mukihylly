// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';

/// Opens the Add choice as a note flap: two big buttons, the camera and the
/// list. The chosen one runs after the flap has closed. Opened by the ghost
/// mug at the end of the shelf.
Future<void> showAddMugChoice(
  BuildContext context, {
  required VoidCallback onCamera,
  required VoidCallback onList,
}) async {
  final camera = await showPencilDialog<bool>(
    context,
    builder: (_) => const _AddChoice(),
  );
  if (camera == null || !context.mounted) return;
  camera ? onCamera() : onList();
}

class _AddChoice extends StatelessWidget {
  const _AddChoice();

  @override
  Widget build(BuildContext context) => PencilNoteDialog(
    title: Strings.addChoiceTitle,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        _Door(
          key: const ValueKey('add-camera'),
          glyph: PencilGlyph.camera,
          title: Strings.addCameraTitle,
          line: Strings.addCameraLine,
          onTap: () => Navigator.of(context).pop(true),
        ),
        _Door(
          key: const ValueKey('add-list'),
          glyph: PencilGlyph.search,
          title: Strings.addListTitle,
          line: Strings.addListLine,
          index: 1,
          onTap: () => Navigator.of(context).pop(false),
        ),
      ],
    ),
    actions: [
      PencilButton(
        label: Strings.dialogCancel,
        primary: false,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );
}

/// One of the two big buttons of the Add choice: an icon, a title and a line.
class _Door extends StatelessWidget {
  const _Door({
    super.key,
    required this.glyph,
    required this.title,
    required this.line,
    required this.onTap,
    this.index = 0,
  });

  final PencilGlyph glyph;
  final String title;
  final String line;
  final VoidCallback onTap;
  final int index;

  @override
  Widget build(BuildContext context) {
    final ink = context.pencil.colors.ink;
    final spoken = '$title. $line';
    return PencilCard(
      index: index + 1,
      onTap: onTap,
      semanticLabel: spoken,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.sm,
      ),
      child: ExcludeSemantics(
        child: Row(
          spacing: AppSpacing.m,
          children: [
            PencilIcon(glyph, size: AppIconSizes.large),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: pencilLabelStyle(
                      context,
                      AppTextSizes.button,
                      ink,
                      weight: AppFontWeights.body,
                    ),
                  ),
                  Text(
                    line,
                    style: pencilLabelStyle(
                      context,
                      AppTextSizes.bodyLarge,
                      ink,
                      weight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
