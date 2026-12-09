// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../pencil/pencil.dart';
import '../../widgets/scene_thumb.dart';
import '../settings/scenes.dart';

/// Shows the scenes a tip can unlock and returns the one the user taps, or
/// null if the sheet is closed. The caller records the choice.
Future<SceneInfo?> showScenePicker(
  BuildContext context,
  List<SceneInfo> choices,
) {
  return showModalBottomSheet<SceneInfo>(
    context: context,
    isScrollControlled: true,
    // Paper under the kit cards; the hard clip keeps the paper inside the
    // sheet's rounded top.
    backgroundColor: context.pencil.colors.paper,
    clipBehavior: Clip.hardEdge,
    builder: (context) => ScenePicker(choices: choices),
  );
}

/// The contents of the picker sheet: a title, a line of explanation and one
/// kit card per scene. It is all one list, so it scrolls at large text sizes.
class ScenePicker extends StatelessWidget {
  const ScenePicker({super.key, required this.choices});

  final List<SceneInfo> choices;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = context.pencil.colors;
    final title = pencilLabelStyle(
      context,
      AppTextSizes.button,
      c.ink,
      weight: AppFontWeights.title,
    );
    final note = pencilLabelStyle(
      context,
      AppTextSizes.bodySmall,
      c.inkSoft,
      weight: AppFontWeights.body,
    );
    return PaperPage(
      child: SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          padding: const EdgeInsets.all(AppSpacing.m),
          // Row 0 is the header, then one row per scene.
          itemCount: choices.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.m),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(Strings.tipPickerTitle, style: text.titleLarge),
                    const SizedBox(height: AppSpacing.xs),
                    Text(Strings.tipPickerNote, style: text.bodyMedium),
                  ],
                ),
              );
            }
            final scene = choices[index - 1];
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: PencilCard(
                key: ValueKey(scene.id),
                index: index,
                semanticLabel: Strings.tipSceneLabel(
                  scene.title,
                  scene.styleNote,
                ),
                onTap: () => Navigator.of(context).pop(scene),
                child: Row(
                  children: [
                    SceneThumb(sceneId: scene.id, style: scene.style),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(scene.title, style: title),
                          Text(scene.styleNote, style: note),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
