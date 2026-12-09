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
import 'scene_title_tag.dart';
import 'settings/scenes.dart';
import 'settings/setting_segments.dart';
import 'settings/setting_text.dart';

/// Settings, Scenery: which picture sits at the top of the shelf. "Change each
/// time" comes first; its style card (pencil, ink or both) shows only while it
/// is on. Then the scenes in two groups, coloured pencil and ink print, each
/// under a tag title (no text stands straight on the washed scene). A scene
/// that a tip unlocks is listed faint with a hint, and a tap on it opens Thanks.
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
    return SubPage(
      title: Strings.sceneryTitle,
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.m),
        children: [
          _Choice(
            key: const ValueKey(AppSettings.randomScenery),
            index: 1,
            thumb: const _RandomThumb(),
            title: Strings.sceneryRandomTitle,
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
            SceneTitleTag(group, index: style.index),
            for (var i = 0; i < allScenes.length; i++)
              if (allScenes[i].style == style)
                _sceneChoice(context, allScenes[i], i + 2, settings, store),
          ],
        ],
      ),
    );
  }
}

/// One scene as a choice card. A scene a tip or use has not unlocked is a
/// faint locked card: with the progress when use unlocks it, with a hint
/// that opens Thanks when a tip does. An open scene needs no second line:
/// its group title already says the style.
Widget _sceneChoice(
  BuildContext context,
  SceneInfo scene,
  int index,
  AppSettings settings,
  CollectionStore store,
) {
  final thumb = SceneThumb(sceneId: scene.id, style: scene.style);
  if (scene.isAvailable(settings.unlockedScenes)) {
    return _Choice(
      key: ValueKey(scene.id),
      index: index,
      thumb: thumb,
      title: scene.title,
      selected: settings.scenery == scene.id,
      onTap: () => store.updateSettings((s) => s.copyWith(scenery: scene.id)),
    );
  }
  return _Choice(
    key: ValueKey(scene.id),
    index: index,
    thumb: thumb,
    title: scene.title,
    // Use unlocks this one for everyone: show the rule and the progress and
    // leave nothing to tap. A tip scene opens Thanks.
    note: scene.treatUnlocks
        ? _progressText(context)
        : Strings.sceneryLockedHint,
    selected: false,
    locked: true,
    onTap: scene.treatUnlocks
        ? null
        : () => Navigator.of(context).pushNamed(AppRoutes.thanks),
  );
}

/// The rule of the treat scene and how far the user is, in one line.
String _progressText(BuildContext context) {
  final progress = TreatScope.of(context).progress;
  return Strings.treatProgress(
    mugs: progress.ownedMugs,
    mugsNeeded: treatMugs,
    daysLeft: progress.daysLeft,
    daysNeeded: treatDays,
  );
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
          child: _InkIcon(PencilGlyph.shuffle, size: 32, ink: c.inkFixed),
        ),
      ),
    );
  }
}

/// One scene on its own pencil card: a thumbnail, the title and a note, and a
/// radio mark on the right. A [locked] card is faint, shows a lock and, when it
/// has an [onTap], opens Thanks.
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.index,
    required this.thumb,
    required this.title,
    this.note,
    required this.selected,
    this.onTap,
    this.locked = false,
  });

  final int index;
  final Widget thumb;
  final String title;
  final String? note;
  final bool selected;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final ink = locked ? c.inkSoft : c.ink;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Semantics(
        inMutuallyExclusiveGroup: !locked,
        selected: selected,
        child: PencilCard(
          index: index,
          onTap: onTap,
          semanticLabel: note == null ? title : settingLabel(title, note!),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.m,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              if (locked)
                // A flat see-through sheet of card paper, no opacity layer.
                Stack(
                  children: [
                    thumb,
                    Positioned.fill(
                      child: ColoredBox(color: c.card.withValues(alpha: .65)),
                    ),
                  ],
                )
              else
                thumb,
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: settingTitle(context, soft: locked)),
                    if (note != null) Text(note!, style: settingState(context)),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              if (locked)
                _InkIcon(PencilGlyph.lock, ink: ink)
              else
                PencilRadioMark(selected: selected),
            ],
          ),
        ),
      ),
    );
  }
}

/// A [PencilIcon] whose red hatch is drawn in ink: red is only for the main
/// tap action, so the lock and the shuffle arrows stay ink. Only the theme's
/// `cottage` is swapped, for this icon.
class _InkIcon extends StatelessWidget {
  const _InkIcon(this.glyph, {required this.ink, this.size = 24});

  final PencilGlyph glyph;
  final Color ink;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Theme(
      data: theme.copyWith(
        extensions: [
          for (final e in theme.extensions.values)
            if (e is! AppColors) e,
          colors.copyWith(cottage: ink),
        ],
      ),
      child: PencilIcon(glyph, size: size, ink: ink),
    );
  }
}
