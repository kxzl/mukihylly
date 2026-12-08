// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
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
    builder: (context) => ScenePicker(choices: choices),
  );
}

/// The contents of the picker sheet: a title, a line of explanation and one
/// row per scene.
class ScenePicker extends StatelessWidget {
  const ScenePicker({super.key, required this.choices});

  final List<SceneInfo> choices;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(Strings.tipPickerTitle, style: text.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(Strings.tipPickerNote, style: text.bodyMedium),
            const SizedBox(height: AppSpacing.s),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: choices.length,
                itemBuilder: (context, index) {
                  final scene = choices[index];
                  return ListTile(
                    key: ValueKey(scene.id),
                    contentPadding: EdgeInsets.zero,
                    leading: SceneThumb(sceneId: scene.id, style: scene.style),
                    title: Text(scene.title),
                    subtitle: Text(scene.styleNote),
                    onTap: () => Navigator.of(context).pop(scene),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
