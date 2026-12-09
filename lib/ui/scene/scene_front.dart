import 'package:flutter/widgets.dart';

import 'scene_backdrop.dart';
import 'scene_diorama.dart';

/// The front layer of the session's scene (the grass, rocks or snow of style
/// guide section 2, depth "Front"), drawn in front of the page body (art pass
/// 3, finding 1; owner decision Q).
///
/// A page that shows its scene places two pieces in one [Stack]: a
/// [SceneBackdrop] with `layers: SceneLayers.back` at the bottom, then the
/// body, then this widget, then anything that must stay on top (the nav
/// strip). Both pieces fill the same box, the page. The front strips are the
/// same pictures as in the whole scene (same image cache keys, no extra
/// decode), stand up together with the back layers and never slide on
/// scroll.
///
/// It takes no taps and no semantics ([IgnorePointer]), sits on its own
/// [RepaintBoundary] so a scrolling body under it does not repaint it, and
/// adds no layer of its own beyond that boundary: no opacity, no clip with
/// anti-aliasing, no `saveLayer`.
///
/// A list under it leaves [insetOf] of bottom padding, so at rest no text and
/// no tap target sits under the front: only margins and the last card's
/// bottom edge.
class SceneFront extends StatelessWidget {
  const SceneFront({super.key});

  /// The share of the page height, from the page bottom, that the front
  /// layer may cover: the top of the guide's band of "10 to 14 percent". The
  /// shipped front strips stay inside it (`scene_front_test.dart`).
  static const double reserve = 0.14;

  /// How far up from its bottom edge the front may cover a page of [page]
  /// size.
  static double reserveFor(Size page) => page.height * reserve;

  /// The bottom padding a scrolling list under [context] gives itself, so it
  /// can scroll its last row clear of the front: the [SceneFrontInset] above
  /// it, or 0 on a page with no front layer.
  static double insetOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SceneFrontInset>()?.bottom ??
      0;

  @override
  Widget build(BuildContext context) {
    if (!SceneBackdrop.canShow(context)) return const SizedBox.shrink();
    return const RepaintBoundary(
      child: IgnorePointer(child: SceneBackdrop(layers: SceneLayers.front)),
    );
  }
}

/// Tells the lists of a page how much bottom room the [SceneFront] needs
/// ([SceneFront.insetOf]). The page that places the front puts this around
/// its body: [bottom] is [SceneFront.reserveFor] of the page, less the room
/// the page already leaves under the body (the safe area).
class SceneFrontInset extends InheritedWidget {
  const SceneFrontInset({
    super.key,
    required this.bottom,
    required super.child,
  });

  /// The bottom padding a list needs, in logical pixels.
  final double bottom;

  @override
  bool updateShouldNotify(SceneFrontInset old) => bottom != old.bottom;
}
