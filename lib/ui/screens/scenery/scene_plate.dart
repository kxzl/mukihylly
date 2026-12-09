// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/scene_art_source.dart';
import '../../../models/scene_art.dart';
import '../../../theme/app_theme.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import '../../scene/scene_diorama.dart';
import '../../widgets/scene_dim.dart';
import '../settings/scenes.dart';
import '../settings/setting_text.dart' show settingLabel;

/// The shape of the picture on a [ScenePlate]: wider than tall, like a
/// postcard.
const double scenePlateRatio = 1.4;

/// One scene on the Scenery page: its picture as a photo plate, the name on a
/// non-hanging tag under it (like a mug on the shelf) and, for a scene still
/// locked, a line on a second tag. A selected plate has the lavender radio
/// mark at its top corner; a locked one has the real picture under a flat
/// paper wash and the lock badge in the same corner.
///
/// The plate is one button for a screen reader (title, then the locked line);
/// a locked plate with no [onTap] is a faint plate with nothing to press.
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
  /// mugs", "14 days left"). Shown on one tag, a line each.
  final List<String> notes;

  /// Seeds the cut and the tilt of the tags.
  final int index;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = notes.isEmpty
        ? scene.title
        : settingLabel(scene.title, notes.join(', '));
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
                    PencilPhotoPlate(
                      index: pencilHashText(scene.id),
                      child: locked
                          ? Stack(
                              fit: StackFit.expand,
                              children: [
                                _Art(scene: scene),
                                // A flat see-through sheet of paper, no
                                // opacity layer.
                                ColoredBox(
                                  color: context.pencil.colors.card.withValues(
                                    alpha: .65,
                                  ),
                                ),
                              ],
                            )
                          : _Art(scene: scene),
                    ),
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
                child: PencilTag(
                  label: scene.title,
                  index: index,
                  hanging: false,
                  maxLines: 2,
                ),
              ),
              if (notes.isNotEmpty)
                ExcludeSemantics(
                  child: PencilTag(
                    label: notes.join('\n'),
                    index: index + 1,
                    hanging: false,
                    // A hint is a sentence and may wrap; progress is two
                    // short lines.
                    maxLines: notes.length == 1 ? 4 : notes.length,
                  ),
                ),
            ],
          ),
        ),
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
  const InkIcon(this.glyph, {super.key, required this.ink, this.size = 24});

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
        final set = snapshot.data?[scene.id];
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
