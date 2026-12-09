// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../motion/mug_flight.dart';
import '../../motion/pop_up.dart';
import '../../routes.dart';
import '../../widgets/mug_picture.dart';
import '../../widgets/mug_menu.dart';

/// One mug standing on a plank: the sticker, a paper name tag under it and, for
/// extra copies, an "x2" badge. Tapping it opens the mug detail; pressing and
/// holding it opens the quick actions menu (a screen reader gets the same as a
/// custom action).
class ShelfMug extends StatelessWidget {
  const ShelfMug({
    super.key,
    required this.mug,
    required this.size,
    required this.copies,
    required this.column,
  });

  final Mug mug;

  /// Width and height of the mug picture.
  final double size;

  /// Copies of this mug, at least 1.
  final int copies;

  /// Place on the plank. The tags tilt a little differently along a plank.
  final int column;

  /// Least height of the tag area under a mug. The tag itself is as tall as
  /// its text, so a one-line name sits in the middle of its tag.
  static const double tagHeight = 40;

  /// Gap between the foot of the mug and the top of the tag. The tag tilts a
  /// little; the gap is more than a corner of it can rise (half the tag width
  /// times the sine of the tilt), so the tag never overlaps the mug foot.
  static const double footGap = 4;
  static const List<double> _tagTilt = [-2, 1.5, -1];

  @override
  Widget build(BuildContext context) {
    return PopUp(
      child: Semantics(
        button: true,
        label: mug.name,
        excludeSemantics: true,
        onTap: () => AppRoutes.openMug(context, mug.id),
        customSemanticsActions: {
          CustomSemanticsAction(label: Strings.menuAction): () =>
              showMugMenu(context, mug),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => AppRoutes.openMug(context, mug.id),
          onLongPressStart: (press) =>
              showMugMenu(context, mug, at: press.globalPosition),
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: AppSpacing.s),
                  // The user's own photo when there is one, else the catalog
                  // picture, else the placeholder.
                  MugHero(
                    mugId: mug.id,
                    spot: MugHeroSpot.list,
                    child: MugPicture(mug: mug, size: size),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: tagHeight),
                    // Align lets the tag take the height of its text. The
                    // minimum keeps the plank under the tags where it was.
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(top: footGap),
                        child: _Tag(
                          name: mug.name,
                          degrees: _tagTilt[column % _tagTilt.length],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (copies > 1)
                Positioned(
                  top: 2,
                  right: 2,
                  child: _CopiesBadge(copies: copies),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.name, required this.degrees});

  final String name;
  final double degrees;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Transform.rotate(
      angle: degrees * 3.141592653589793 / 180,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.cream,
          borderRadius: AppSticker.tagRadius,
          border: Border.all(color: colors.plankEdge),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: colors.inkFixed, height: 1.15),
          ),
        ),
      ),
    );
  }
}

class _CopiesBadge extends StatelessWidget {
  const _CopiesBadge({required this.copies});

  final int copies;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Transform.rotate(
      angle: 6 * 3.141592653589793 / 180,
      child: DecoratedBox(
        decoration: context.appSticker.decoration(
          colors.lamp,
          radius: AppSticker.pillRadius,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: Text(
            Strings.copiesBadge(copies),
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: colors.inkFixed, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }
}
