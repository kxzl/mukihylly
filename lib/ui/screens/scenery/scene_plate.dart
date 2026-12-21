// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/scene_art_source.dart';
import '../../../models/scene_art.dart';
import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import '../../scene/scene_diorama.dart';
import '../../widgets/scene_dim.dart';
import '../settings/scenes.dart';
import '../settings/setting_text.dart'
    show settingLabel, settingState, settingTitle;
import 'tipped_print.dart';

/// The shape of the picture on a [ScenePlate]: wider than tall, like a
/// postcard.
const double scenePlateRatio = 1.4;

/// One scene on the Scenery page. The chosen scene's plate stands up on the
/// page (a die-cut photo plate with the radio mark ticked); every other
/// scene is a print tipped into the page with four paper corners. A scene
/// still locked is the same print under a flat see-through sheet of paper,
/// with the lock badge in the corner. The name, and for a locked scene its
/// hint or progress, are printed flat under the plate: text never stands up.
///
/// The plate is one button for a screen reader (title, then the locked line);
/// a locked plate with no [onTap] is a faint print with nothing to press.
class ScenePlate extends StatelessWidget {
  const ScenePlate({
    super.key,
    required this.scene,
    required this.selected,
    required this.index,
    this.notes = const [],
    this.locked = false,
    this.onTap,
  });

  final SceneInfo scene;
  final bool selected;
  final bool locked;

  /// The short lines of a locked scene: its hint, or its progress ("5 of 10
  /// mugs", "14 days left"). Printed under the name, a line each.
  final List<String> notes;

  /// Seeds the cut of the standing plate.
  final int index;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = notes.isEmpty
        ? scene.title
        : settingLabel(scene.title, notes.join(', '));
    final c = context.pencil.colors;
    return Semantics(
      inMutuallyExclusiveGroup: !locked,
      selected: selected,
      child: PencilPressable(
        onTap: onTap,
        semanticLabel: label,
        builder: (context, press, lift, focused) => PencilLiftChild(
          press: press,
          lift: lift,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.xs,
            children: [
              AspectRatio(
                aspectRatio: scenePlateRatio,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _picture(context),
                    Positioned(
                      top: AppSpacing.xs,
                      right: AppSpacing.xs,
                      child: locked
                          ? const _LockBadge()
                          : PencilRadioMark(selected: selected),
                    ),
                  ],
                ),
              ),
              ExcludeSemantics(
                child: Text(
                  scene.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: settingTitle(context),
                ),
              ),
              if (notes.isNotEmpty)
                ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final line in notes)
                        Text(
                          line,
                          style: settingState(context)
                              .copyWith(color: c.inkSoft),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _picture(BuildContext context) {
    if (locked) {
      return TippedPrint(
        child: Stack(
          fit: StackFit.expand,
          children: [
            _Art(scene: scene),
            // A flat see-through sheet of paper, no opacity layer.
            ColoredBox(
              color: context.pencil.colors.card.withValues(alpha: .65),
            ),
          ],
        ),
      );
    }
    if (!selected) return TippedPrint(child: _Art(scene: scene));
    return StandUp(
      depth: BookDepth.floor,
      order: index,
      // The plate's flat shadow: its box, as long as the cut is a plate.
      shadow: const PaperShadow.path(PaperShadow.boxOf),
      child: PencilPhotoPlate(
        index: pencilHashText(scene.id),
        child: _Art(scene: scene),
      ),
    );
  }
}

/// The lock on a locked plate: ink pencil lock on a small paper disc.
class _LockBadge extends StatelessWidget {
  const _LockBadge();

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(color: c.card, shape: BoxShape.circle),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: InkIcon(PencilGlyph.lock, ink: c.ink),
        ),
      ),
    );
  }
}

/// A [PencilIcon] whose red hatch is drawn in ink: red is only for the main
/// tap action, so the lock and the shuffle arrows stay ink. Only the theme's
/// `cottage` is swapped, for this icon.
class InkIcon extends StatelessWidget {
  const InkIcon(
    this.glyph, {
    super.key,
    required this.ink,
    this.size = AppIconSizes.icon,
  });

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

/// The scene's own picture (the evening art in dark mode), decoded at the
/// size it is drawn, or a flat stand-in of its colours until the art has
/// loaded or for a scene that has none yet.
class _Art extends StatelessWidget {
  const _Art({required this.scene});

  final SceneInfo scene;

  @override
  Widget build(BuildContext context) {
    final bundle = DefaultAssetBundle.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return FutureBuilder<Map<String, SceneArtSet>>(
      future: loadSceneArt(bundle),
      // Loaded already (Home has drawn its scene): art in the first frame.
      initialData: loadedSceneArt(bundle),
      builder: (context, snapshot) {
        final set = sceneArtOf(snapshot.data, scene.id);
        if (set == null) return _Flat(sceneId: scene.id);
        return SceneDiorama(art: set.forBrightness(dark: dark));
      },
    );
  }
}

/// Sky over ground in the scene's palette, dimmed in dark mode.
class _Flat extends StatelessWidget {
  const _Flat({required this.sceneId});

  final String sceneId;

  @override
  Widget build(BuildContext context) {
    final palette = ScenePalettes.of(sceneId);
    return SceneDim(
      child: Column(
        children: [
          Expanded(flex: 3, child: ColoredBox(color: palette.sky)),
          Expanded(flex: 2, child: ColoredBox(color: palette.ground)),
        ],
      ),
    );
  }
}
