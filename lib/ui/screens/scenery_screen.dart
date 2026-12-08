// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../logic/treat_rule.dart';
import '../../models/app_settings.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../routes.dart';
import '../treat_scope.dart';
import '../icons/pencil_icons.dart';
import '../widgets/scene_thumb.dart';
import '../widgets/sub_page.dart';
import 'settings/scenes.dart';
import 'settings/setting_segments.dart';

/// Settings, Scenery: which picture sits at the top of the shelf. A style for
/// the changing scenes, then "change each time" or one named scene. The style
/// choice is greyed while one scene is fixed. A scene that a tip unlocks is
/// listed greyed with a hint, and a tap on it opens Thanks.
class SceneryScreen extends StatelessWidget {
  const SceneryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final settings = CollectionScope.of(context).settings;
    final store = CollectionScope.storeOf(context);
    final heading = text.titleMedium?.copyWith(color: colors.noteInk);
    final fixed = sceneById(
      settings.scenery,
      unlocked: settings.unlockedScenes,
    );
    return SubPage(
      title: Strings.sceneryTitle,
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.m),
        children: [
          Card(
            color: colors.noteLavender,
            shape: context.appSticker.noteShape,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(Strings.sceneryStyleHeading, style: heading),
                  const SizedBox(height: AppSpacing.s),
                  SettingSegments<SceneStyleSet>(
                    enabled: fixed == null,
                    options: [
                      SegmentOption(
                        SceneStyleSet.pencil,
                        Strings.sceneStylePencil,
                      ),
                      SegmentOption(SceneStyleSet.ink, Strings.sceneStyleInk),
                      SegmentOption(SceneStyleSet.both, Strings.sceneStyleBoth),
                    ],
                    value: settings.sceneStyle,
                    onChanged: (v) =>
                        store.updateSettings((s) => s.copyWith(sceneStyle: v)),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    fixed == null
                        ? Strings.sceneryStyleNote
                        : Strings.sceneryStyleFixedNote,
                    style: text.bodyMedium?.copyWith(color: colors.noteInkSoft),
                  ),
                  const SizedBox(height: AppSpacing.m),
                  Text(Strings.sceneryScenesHeading, style: heading),
                  _Choice(
                    key: const ValueKey(AppSettings.randomScenery),
                    thumb: const _RandomThumb(),
                    title: Strings.sceneryRandomTitle,
                    note: Strings.sceneryRandomNote,
                    selected: fixed == null,
                    onTap: () => store.updateSettings(
                      (s) => s.copyWith(scenery: AppSettings.randomScenery),
                    ),
                  ),
                  for (final scene in allScenes)
                    if (scene.isAvailable(settings.unlockedScenes))
                      _Choice(
                        key: ValueKey(scene.id),
                        thumb: SceneThumb(
                          sceneId: scene.id,
                          style: scene.style,
                        ),
                        title: scene.title,
                        note: scene.styleNote,
                        selected: settings.scenery == scene.id,
                        onTap: () => store.updateSettings(
                          (s) => s.copyWith(scenery: scene.id),
                        ),
                      )
                    else if (scene.treatUnlocks)
                      // Use unlocks this one for everyone: show the rule and
                      // the progress. Nothing to tap.
                      _Choice(
                        key: ValueKey(scene.id),
                        thumb: SceneThumb(
                          sceneId: scene.id,
                          style: scene.style,
                        ),
                        title: scene.title,
                        note: _progressText(context),
                        selected: false,
                        locked: true,
                        onTap: null,
                      )
                    else
                      _Choice(
                        key: ValueKey(scene.id),
                        thumb: SceneThumb(
                          sceneId: scene.id,
                          style: scene.style,
                        ),
                        title: scene.title,
                        note: Strings.sceneryLockedHint,
                        selected: false,
                        locked: true,
                        onTap: () =>
                            Navigator.of(context).pushNamed(AppRoutes.thanks),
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
    final colors = context.appColors;
    return SizedBox(
      width: SceneThumb.width,
      height: SceneThumb.height,
      child: ColoredBox(
        color: colors.lavender,
        child: Center(
          child: PencilIcon(
            PencilGlyph.shuffle,
            size: 32,
            ink: colors.inkFixed,
          ),
        ),
      ),
    );
  }
}

/// One line of the scene list: a thumbnail, the title and a note, and a radio
/// mark on the right. A [locked] line is faint, shows a lock and opens Thanks.
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.thumb,
    required this.title,
    required this.note,
    required this.selected,
    this.onTap,
    this.locked = false,
  });

  final Widget thumb;
  final String title;
  final String note;
  final bool selected;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final soft = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: colors.noteInkSoft);
    return Semantics(
      inMutuallyExclusiveGroup: !locked,
      selected: selected,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        textColor: locked ? colors.noteInkSoft : colors.noteInk,
        iconColor: locked ? colors.noteInkSoft : colors.noteInk,
        subtitleTextStyle: soft,
        leading: locked
            ? Stack(
                children: [
                  thumb,
                  Positioned.fill(
                    child: ColoredBox(
                      color: colors.noteLavender.withValues(alpha: .65),
                    ),
                  ),
                ],
              )
            : thumb,
        title: Text(title),
        subtitle: Text(note),
        trailing: PencilIcon(
          locked
              ? PencilGlyph.lock
              : selected
              ? PencilGlyph.owned
              : PencilGlyph.radioOff,
          ink: locked ? colors.noteInkSoft : colors.noteInk,
        ),
        onTap: onTap,
      ),
    );
  }
}
