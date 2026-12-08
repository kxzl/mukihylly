// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/app_settings.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../widgets/sub_page.dart';
import 'settings/scenes.dart';
import 'settings/setting_pills.dart';

/// Settings, Scenery: which picture sits at the top of the shelf. A style for
/// the changing scenes, then "change each time" or one named scene.
// TODO(design): each choice shows a small thumbnail of its scene in the
// prototype. The thumbnails come with the scenery task, which bundles the
// pictures. Until then a plain mark shows what is picked.
// TODO(design): the style pills only matter while "change each time" is on,
// and the random pick itself is not built yet.
class SceneryScreen extends StatelessWidget {
  const SceneryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final settings = CollectionScope.of(context).settings;
    final store = CollectionScope.storeOf(context);
    final heading = text.titleMedium?.copyWith(color: colors.inkFixed);
    // The note stays light in both themes, so it uses the fixed inks.
    return SubPage(
      title: Strings.sceneryTitle,
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.m),
        children: [
          Card(
            color: colors.tintLavender,
            shape: context.appSticker.noteShape,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(Strings.sceneryStyleHeading, style: heading),
                  const SizedBox(height: AppSpacing.s),
                  SettingPills<SceneStyleSet>(
                    options: const [
                      PillOption(
                        SceneStyleSet.pencil,
                        Strings.sceneStylePencil,
                      ),
                      PillOption(SceneStyleSet.ink, Strings.sceneStyleInk),
                      PillOption(SceneStyleSet.both, Strings.sceneStyleBoth),
                    ],
                    value: settings.sceneStyle,
                    onChanged: (v) =>
                        store.updateSettings((s) => s.copyWith(sceneStyle: v)),
                  ),
                  Text(
                    Strings.sceneryStyleNote,
                    style: text.bodyMedium?.copyWith(
                      color: colors.inkFixedSoft,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.m),
                  Text(Strings.sceneryScenesHeading, style: heading),
                  _Choice(
                    key: const ValueKey(AppSettings.randomScenery),
                    title: Strings.sceneryRandomTitle,
                    note: Strings.sceneryRandomNote,
                    selected: sceneById(settings.scenery) == null,
                    onTap: () => store.updateSettings(
                      (s) => s.copyWith(scenery: AppSettings.randomScenery),
                    ),
                  ),
                  for (final scene in scenes)
                    _Choice(
                      key: ValueKey(scene.id),
                      title: scene.title,
                      note: scene.styleNote,
                      selected: settings.scenery == scene.id,
                      onTap: () => store.updateSettings(
                        (s) => s.copyWith(scenery: scene.id),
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

/// One line of the scene list: a radio mark, the title and a note.
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.title,
    required this.note,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String note;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        textColor: colors.inkFixed,
        iconColor: colors.inkFixed,
        subtitleTextStyle: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: colors.inkFixedSoft),
        leading: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        ),
        title: Text(title),
        subtitle: Text(note),
        onTap: onTap,
      ),
    );
  }
}
