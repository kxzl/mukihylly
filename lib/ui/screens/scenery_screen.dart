// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../logic/treat_rule.dart';
import '../../models/app_settings.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../treat_scope.dart';
import '../widgets/scene_thumb.dart';
import '../widgets/sub_page.dart';
import 'scenery/scene_plate.dart';
import 'settings/scenes.dart';
import 'settings/setting_segments.dart';
import 'settings/setting_text.dart';

/// Settings, Scenery: which picture sits at the top of the shelf. "Change each
/// time" comes first; its style card (pencil, ink or both) shows only while it
/// is on. Then the scenes in two groups, coloured pencil and ink print, each
/// under a tag title (no text stands straight on the washed scene), as a
/// two-column grid of photo plates with their names on tags. A scene that a
/// tip or use unlocks is a locked plate (its picture under a paper wash, the
/// lock badge) with a hint; a tap on a tip scene opens Thanks. While a use
/// scene is locked, the rule ("Add 10 mugs or wait 14 days...") shows once on
/// a paper tag above its group.
class SceneryScreen extends StatelessWidget {
  const SceneryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = CollectionScope.of(context).settings;
    final store = CollectionScope.storeOf(context);
    final fixed = sceneById(
      settings.scenery,
      unlocked: settings.unlockedScenes,
    );
    // The group whose locked plate the use rule unlocks; null when none is
    // locked, so the rule shows once or not at all.
    final ruleStyle = allScenes
        .where((s) => s.treatUnlocks && !s.isAvailable(settings.unlockedScenes))
        .map((s) => s.style)
        .firstOrNull;
    return SubPage(
      title: Strings.sceneryTitle,
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.m),
        children: [
          _Choice(
            key: const ValueKey(AppSettings.randomScenery),
            index: 1,
            title: Strings.sceneryPlateRandomTitle,
            note: Strings.sceneryRandomNote,
            selected: fixed == null,
            onTap: () => store.updateSettings(
              (s) => s.copyWith(scenery: AppSettings.randomScenery),
            ),
          ),
          if (fixed == null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: PencilCard(
                index: 0,
                tint: PencilTint.lavender,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PencilSectionTitle(
                      Strings.sceneryStyleHeading,
                      first: true,
                    ),
                    SettingSegments<SceneStyleSet>(
                      options: [
                        SegmentOption(
                          SceneStyleSet.pencil,
                          Strings.sceneStylePencil,
                        ),
                        SegmentOption(SceneStyleSet.ink, Strings.sceneStyleInk),
                        SegmentOption(
                          SceneStyleSet.both,
                          Strings.sceneStyleBoth,
                        ),
                      ],
                      value: settings.sceneStyle,
                      onChanged: (v) => store.updateSettings(
                        (s) => s.copyWith(sceneStyle: v),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s),
                    Text(
                      Strings.sceneryStyleNote,
                      style: settingState(context),
                    ),
                  ],
                ),
              ),
            ),
          for (final (group, style) in [
            (Strings.sceneryPencilNote, SceneStyleSet.pencil),
            (Strings.sceneryInkNote, SceneStyleSet.ink),
          ]) ...[
            // The rule once, above the first group with a locked use plate.
            if (style == ruleStyle) const _UnlockRule(),
            PencilSectionTitle(group, onScene: true),
            _Grid(
              plates: [
                for (var i = 0; i < allScenes.length; i++)
                  if (allScenes[i].style == style)
                    _plate(context, allScenes[i], i + 2, settings, store),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One scene as a plate. A scene a tip or use has not unlocked is a locked
/// plate: with the progress when use unlocks it, with a hint that opens Thanks
/// when a tip does. An open scene needs no second line: its group title
/// already says the style.
Widget _plate(
  BuildContext context,
  SceneInfo scene,
  int index,
  AppSettings settings,
  CollectionStore store,
) {
  if (scene.isAvailable(settings.unlockedScenes)) {
    return ScenePlate(
      key: ValueKey(scene.id),
      scene: scene,
      index: index,
      selected: settings.scenery == scene.id,
      onTap: () => store.updateSettings((s) => s.copyWith(scenery: scene.id)),
    );
  }
  return ScenePlate(
    key: ValueKey(scene.id),
    scene: scene,
    index: index,
    // Use unlocks this one for everyone: show the rule and the progress and
    // leave nothing to tap. A tip scene opens Thanks.
    notes: scene.treatUnlocks
        ? _progressLines(context)
        : [Strings.sceneryLockedHint],
    selected: false,
    locked: true,
    onTap: scene.treatUnlocks
        ? null
        : () => Navigator.of(context).pushNamed(AppRoutes.thanks),
  );
}

/// The unlock rule on a small paper tag, left-aligned above a group title.
/// The tag is its own paper, so no text stands straight on the washed scene.
class _UnlockRule extends StatelessWidget {
  const _UnlockRule();

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: PencilTag(
      label: Strings.sceneryUnlockRule(treatMugs, treatDays),
      index: 3,
      hanging: false,
      maxLines: 4,
    ),
  );
}

/// Plates two to a row, each row as tall as its tallest plate.
class _Grid extends StatelessWidget {
  const _Grid({required this.plates});

  final List<Widget> plates;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.m,
    children: [
      for (var i = 0; i < plates.length; i += 2)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.m,
          children: [
            Expanded(child: plates[i]),
            Expanded(
              child: i + 1 < plates.length ? plates[i + 1] : const SizedBox(),
            ),
          ],
        ),
      const SizedBox(height: AppSpacing.s),
    ],
  );
}

/// How far the user is towards the treat scene, on two short lines.
List<String> _progressLines(BuildContext context) {
  final progress = TreatScope.of(context).progress;
  return [
    Strings.sceneryLockedMugs(progress.ownedMugs, treatMugs),
    Strings.sceneryLockedDays(progress.daysLeft),
  ];
}

/// The picture slot of the "change each time" choice: a shuffle mark on a flat
/// tile the size of a scene thumbnail.
class _RandomThumb extends StatelessWidget {
  const _RandomThumb();

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return SceneThumbFrame(
      child: ColoredBox(
        color: c.lavender,
        child: Center(
          child: InkIcon(PencilGlyph.shuffle, size: 32, ink: c.inkFixed),
        ),
      ),
    );
  }
}

/// The "change each time" choice on its own pencil card: the shuffle tile, the
/// title and a note, and a radio mark on the right.
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.index,
    required this.title,
    required this.note,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final String title;
  final String note;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      child: PencilCard(
        index: index,
        onTap: onTap,
        semanticLabel: settingLabel(title, note),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            const _RandomThumb(),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: settingTitle(context)),
                  Text(note, style: settingState(context)),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            PencilRadioMark(selected: selected),
          ],
        ),
      ),
    ),
  );
}
