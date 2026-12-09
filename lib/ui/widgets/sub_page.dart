// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../scene/scene_backdrop.dart';
import '../scene_scope.dart';

/// What stands behind a [SubPage] (art pass, finding 1).
enum SubPageBackdrop {
  /// The session's scene, as on Home: a diorama page (Mug, Overview). Text
  /// must sit on kit cards, notes or tags.
  scene,

  /// The session's scene under a flat paper wash
  /// ([PencilTokens.sceneWash]): the note pad over the inside cover
  /// (Settings, Scenery, Say thanks, About, My photo).
  washedScene,

  /// Plain paper with the faint grain, no scene.
  paper,
}

/// A screen with a pencil sticker back button and a hanging sign title:
/// everything but Home. The session's scene (the one Home shows) stands
/// behind it, washed or not as [backdrop] says; the body sits under the
/// sign. The title wraps at word breaks, so a long one or a large text size
/// grows the sign and never clips it.
///
/// Without a scene session above it (a widget test) the page is plain paper.
class SubPage extends StatelessWidget {
  const SubPage({
    super.key,
    required this.title,
    required this.body,
    this.backdrop = SubPageBackdrop.washedScene,
  });

  final String title;
  final Widget body;

  /// What stands behind the page. The washed scene unless the page is a
  /// diorama page.
  final SubPageBackdrop backdrop;

  /// The room the back button takes on the left, and the same on the right so
  /// the sign stays centred.
  static const double _side = AppSizes.tap + AppSpacing.sm;

  /// The sub-page sign is the small one: the smallest size that still has the
  /// word-by-word tilt, on a short string, so it takes about 68 dp, not 88.
  static const double _signSize = PencilTokens.handJitterFrom;
  static const double _signString = 12;

  @override
  Widget build(BuildContext context) {
    final page = SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  AppSpacing.s,
                  0,
                  0,
                ),
                child: Tooltip(
                  message: Strings.back,
                  excludeFromSemantics: true,
                  child: PencilStickerButton(
                    glyph: PencilGlyph.back,
                    label: Strings.back,
                    onPressed: () => AppRoutes.back(context),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: PencilSignTitle(
                    title,
                    size: _signSize,
                    stringLength: _signString,
                  ),
                ),
              ),
              const SizedBox(width: _side),
            ],
          ),
          Expanded(child: body),
        ],
      ),
    );
    if (backdrop == SubPageBackdrop.paper || !SceneBackdrop.canShow(context)) {
      return Scaffold(body: PaperPage(child: page));
    }
    // The scene is the page, as on Home. It stands still where Home's scene
    // stood when this page opened, so the fade or turn between the two shows
    // the strips in one place, with no jump when the page lands or leaves.
    final palette = context.appColors;
    final at = AlwaysStoppedAnimation(SceneScope.of(context).scroll);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: SceneBackdrop(
            scroll: at,
            wash: backdrop == SubPageBackdrop.washedScene
                ? PencilTokens.sceneWash
                : 0,
          ),
        ),
        Scaffold(
          backgroundColor: palette.paper.withValues(alpha: 0),
          body: page,
        ),
      ],
    );
  }
}
