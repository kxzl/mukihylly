import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'scene_backdrop.dart';
import 'scene_diorama.dart';

/// The front layer of the session's scene (the grass, rocks or snow of style
/// guide section 2, depth "Front"), drawn in front of the page body (art pass
/// 3, finding 1; owner decision Q).
///
/// A page that shows its scene places, in one [Stack] that fills the page
/// (outside any `SafeArea`): a [SceneBackdrop] with
/// `layers: SceneLayers.back`, then the body wrapped in a [SceneFrontInset],
/// then this widget, then anything that must stay on top (the nav strip).
/// The page owns one [SceneFrontExtent] and gives it to both this widget and
/// the [SceneFrontInset]. The front strips are the same pictures as in the
/// whole scene (same image cache keys, no extra decode), stand up together
/// with the back layers and never slide on scroll. On a page where the
/// front would reach above `SceneDiorama.frontMaxReach` of the height (wide
/// or landscape), the back part draws the whole scene and this part draws
/// nothing, so the inset is 0.
///
/// With [lip] the front is only a low lip (see [lip]).
///
/// It takes no taps ([IgnorePointer]) and says nothing to a screen reader
/// (the diorama excludes its semantics). It sits on its own
/// [RepaintBoundary], so a scrolling body under it does not repaint it, and
/// adds no other layer: no opacity, no anti-aliased clip, no `saveLayer`.
class SceneFront extends StatelessWidget {
  const SceneFront({super.key, required this.extent, this.lip});

  /// Told, after each layout, how far up the front strips reach.
  final SceneFrontExtent extent;

  /// With a value, draw only a low lip of this height (dp) at the page
  /// bottom, with a die-cut top line and no prop taller than it: for a page
  /// without index tabs, where a whole front would stand on its text
  /// (`BookTokens.frontLip`). The extent then reports at most this much.
  final double? lip;

  /// The bottom padding a scrolling list under [context] gives itself, so it
  /// can scroll its last row clear of the front: from the [SceneFrontInset]
  /// above it, or 0 on a page with no front layer. A list that also sits
  /// under Home's nav strip pads by the larger of the two, not the sum.
  static double insetOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SceneFrontInset>();
    if (scope == null) return 0;
    return math.max(0, scope.notifier!.value - scope.below);
  }

  @override
  Widget build(BuildContext context) {
    if (!SceneBackdrop.canShow(context)) return const SizedBox.shrink();
    final lip = this.lip;
    return RepaintBoundary(
      child: IgnorePointer(
        child: lip == null
            ? SceneBackdrop(layers: SceneLayers.front, frontExtent: extent)
            : SceneFrontLip(
                height: lip,
                child: SceneBackdrop(
                  layers: SceneLayers.front,
                  frontExtent: extent,
                ),
              ),
      ),
    );
  }
}

/// Tells the lists of a page how much bottom room the [SceneFront] needs
/// ([SceneFront.insetOf]): the front's measured [SceneFrontExtent] less
/// [below], the room the page already leaves under the body (the safe area,
/// or the keyboard when it is up). The lists rebuild when the front
/// arrives, changes scene or the page changes size; the inset follows the
/// drawn front one frame later.
class SceneFrontInset extends InheritedNotifier<SceneFrontExtent> {
  const SceneFrontInset({
    super.key,
    required SceneFrontExtent extent,
    this.below = 0,
    required super.child,
  }) : super(notifier: extent);

  /// The room between the body's bottom edge and the page's, in logical
  /// pixels.
  final double below;

  @override
  bool updateShouldNotify(SceneFrontInset oldWidget) =>
      below != oldWidget.below || super.updateShouldNotify(oldWidget);
}
