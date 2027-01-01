// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../data/scene_pack_library.dart';
import '../../logic/treat_rule.dart';
import '../../models/app_settings.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../icons/pencil_icons.dart';
import '../motion/flipbook_flick.dart';
import '../book/book.dart';
import '../pencil/pencil.dart';
import '../treat_scope.dart';
import '../widgets/scene_thumb.dart';
import '../widgets/sub_page.dart';
import '../widgets/toggle_mark.dart';
import 'scenery/scene_plate.dart';
import 'scenery/tipped_print.dart';
import 'settings/printed_panel.dart';
import 'settings/scenes.dart';
import 'settings/setting_segments.dart';
import 'settings/setting_text.dart';

/// Settings, Scenery: which picture sits at the top of the shelf. "Change each
/// time" comes first; its style panel (pencil, ink or both) shows only while
/// it is on. Then the scenes in two groups, coloured pencil and ink print,
/// each under a printed title, two plates to a row. The chosen scene's plate
/// stands up on the page; the others are prints tipped in with four paper
/// corners. A scene that use unlocks is a faint print with the lock badge and
/// the progress. While a use scene is locked, the rule ("Add 10 mugs or wait 14 days...") is printed once above
/// its group. The scenes of the free scene pack join their style groups while
/// the pack is on the phone.
class SceneryScreen extends StatelessWidget {
  const SceneryScreen({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ScenePackLibrary.installed,
    builder: (context, _, _) => _page(context),
  );

  Widget _page(BuildContext context) {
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
    return SubPage.slivers(
      title: Strings.sceneryTitle,
      slivers: [
        SliverToBoxAdapter(
          child: _Choice(
            key: const ValueKey(AppSettings.randomScenery),
            title: Strings.sceneryPlateRandomTitle,
            note: Strings.sceneryRandomNote,
            selected: fixed == null,
            onTap: () =>
                _pick(context, store, settings, AppSettings.randomScenery),
          ),
        ),
        if (fixed == null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: PrintedPanel(
                tint: PencilTint.spruce,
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
                      onChanged: (v) {
                        if (refuseIfReadOnly(context, store)) return;
                        store.updateSettings((s) => s.copyWith(sceneStyle: v));
                      },
                    ),
                    const SizedBox(height: AppSpacing.s),
                    Text(
                      Strings.sceneryStyleNote,
                      style: settingState(context, onNote: true),
                    ),
                  ],
                ),
              ),
            ),
          ),
        for (final (group, style) in [
          (Strings.sceneryPencilNote, SceneStyleSet.pencil),
          (Strings.sceneryInkNote, SceneStyleSet.ink),
        ]) ...[
          // The rule once, above the first group with a locked use plate.
          if (style == ruleStyle)
            const SliverToBoxAdapter(child: _UnlockRule()),
          SliverToBoxAdapter(child: PencilSectionTitle(group)),
          _grid(context, style, settings, store),
        ],
      ],
    );
  }

  /// The plates of one [style], two to a row, each row as tall as its
  /// tallest plate. Rows are built on demand.
  Widget _grid(
    BuildContext context,
    SceneStyleSet style,
    AppSettings settings,
    CollectionStore store,
  ) {
    final of = [
      for (var i = 0; i < allScenes.length; i++)
        if (allScenes[i].style == style) i,
    ];
    return SliverList.builder(
      itemCount: (of.length + 1) ~/ 2,
      itemBuilder: (context, row) {
        Widget? plate(int k) => k < of.length
            ? _plate(context, allScenes[of[k]], of[k] + 2, settings, store)
            : null;
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.m),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.m,
            children: [
              Expanded(child: plate(row * 2)!),
              Expanded(child: plate(row * 2 + 1) ?? const SizedBox()),
            ],
          ),
        );
      },
    );
  }
}

/// Picks scene [id]. A new pick riffles the page once (the flipbook flick).
void _pick(
  BuildContext context,
  CollectionStore store,
  AppSettings settings,
  String id,
) {
  if (refuseIfReadOnly(context, store)) return;
  void change() => store.updateSettings((s) => s.copyWith(scenery: id));
  if ((replacedScenes[settings.scenery] ?? settings.scenery) == id) {
    change();
    return;
  }
  FlipbookFlick.play(context, change: change);
}

/// One scene as a plate. A scene that use has not unlocked is a locked plate
/// with the progress. An open scene needs no second line: its group title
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
      // Through the lookup: a saved id may name a scene this one replaced.
      selected:
          sceneById(settings.scenery, unlocked: settings.unlockedScenes) ==
          scene,
      onTap: () => _pick(context, store, settings, scene.id),
    );
  }
  return ScenePlate(
    key: ValueKey(scene.id),
    scene: scene,
    index: index,
    // Use unlocks these for everyone, all at once: the first plate shows the
    // progress, the others only the lock; nothing to tap.
    notes: scene.id == treatScenes.first.id
        ? _progressLines(context)
        : const <String>[],
    selected: false,
    locked: true,
  );
}

/// The unlock rule, printed on the page above a group: a small flat panel of
/// lamp paper, left-aligned. It is part of the print, so no tape and no
/// tilt.
class _UnlockRule extends StatelessWidget {
  const _UnlockRule();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.s),
    child: Align(
      alignment: Alignment.centerLeft,
      child: PrintedPanel(
        tint: PencilTint.lamp,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.s,
        ),
        child: Text(
          Strings.sceneryUnlockRule(treatMugs, treatDays),
          style: settingState(context, onNote: true),
        ),
      ),
    ),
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
/// tile the size of a scene thumbnail. Chosen, it stands up as a die-cut
/// plate; otherwise it is a print tipped into the page.
class _RandomThumb extends StatelessWidget {
  const _RandomThumb({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final tile = ColoredBox(
      color: context.pencil.clear ? c.card : c.lavender,
      child: Center(
        child: PencilIcon(
          PencilGlyph.shuffle,
          ink: context.pencil.clear ? c.ink : c.inkFixed,
        ),
      ),
    );
    if (selected) {
      return StandUp(
        depth: BookDepth.floor,
        shadow: const PaperShadow.path(PaperShadow.boxOf),
        child: SceneThumbFrame(child: tile),
      );
    }
    return SizedBox(
      width: SceneThumbFrame.width,
      height: SceneThumbFrame.height,
      child: TippedPrint(child: tile),
    );
  }
}

/// The "change each time" choice, printed on the page: the shuffle tile, the
/// title and a note, and a radio mark on the right, a pencil rule under it.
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
  Widget build(BuildContext context) => Semantics(
    inMutuallyExclusiveGroup: true,
    selected: selected,
    child: PencilPressable(
      onTap: onTap,
      semanticLabel: settingLabel(title, note),
      builder: (context, press, lift, focused) => PencilLiftChild(
        press: press,
        lift: lift,
        child: Column(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSizes.tap),
              child: Row(
                children: [
                  _RandomThumb(selected: selected),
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
            const PrintedRule(),
          ],
        ),
      ),
    ),
  );
}
