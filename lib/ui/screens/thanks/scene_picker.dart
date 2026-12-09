// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../pencil/pencil.dart';
import '../../widgets/scene_thumb.dart';
import '../settings/scenes.dart';

/// Shows the scenes a tip can unlock on a sticky note and returns the one the
/// user taps, or null if the note is closed (a tap outside, or Back). The
/// caller records the choice.
Future<SceneInfo?> showScenePicker(
  BuildContext context,
  List<SceneInfo> choices,
) {
  return showPencilDialog<SceneInfo>(
    context,
    builder: (context) => ScenePicker(choices: choices),
  );
}

/// The contents of the picker note: a title, a line of explanation and one
/// kit card per scene. The note scrolls at large text sizes.
class ScenePicker extends StatelessWidget {
  const ScenePicker({super.key, required this.choices});

  final List<SceneInfo> choices;

  @override
  Widget build(BuildContext context) {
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
    return PencilNoteDialog(
      title: Strings.tipPickerTitle,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(Strings.tipPickerNote),
          for (var i = 0; i < choices.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: PencilCard(
                key: ValueKey(choices[i].id),
                index: i + 1,
                semanticLabel: Strings.tipSceneLabel(
                  choices[i].title,
                  choices[i].styleNote,
                ),
                onTap: () => Navigator.of(context).pop(choices[i]),
                child: Row(
                  children: [
                    SceneThumb(sceneId: choices[i].id, style: choices[i].style),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(choices[i].title, style: title),
                          Text(choices[i].styleNote, style: note),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
