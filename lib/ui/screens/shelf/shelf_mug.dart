// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../motion/mug_flight.dart';
import '../../pencil/pencil.dart';
import '../../routes.dart';
import '../../widgets/flyby_target.dart';
import '../../widgets/mug_menu.dart';
import '../../widgets/mug_picture.dart';
import '../../widgets/whole_name.dart';

/// One mug standing on a step: the die-cut mug picture (in its slot line) and,
/// for extra copies, an "x2" badge. It fills its cell, so the gaps beside the mug take the tap
/// too. Tapping it opens the mug detail; pressing and holding it opens the
/// quick actions menu (a screen reader gets the same as a custom action).
/// The name is printed under the step ([ShelfName]), not on the mug.
class ShelfMug extends StatelessWidget {
  const ShelfMug({
    super.key,
    required this.mug,
    required this.size,
    required this.copies,
    this.steam = false,
  });

  final Mug mug;

  /// Width and height of the mug picture.
  final double size;

  /// Copies of this mug, at least 1.
  final int copies;

  /// A curl of steam over the mouth of the mug: the one just added.
  final bool steam;

  /// How far the steam rises above the top of the picture, into the gap over
  /// it. The rest of it lies over the mug picture, above the mouth.
  static const double _steamRise = 12;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // The long press is a touch shortcut; a screen reader gets the same
      // menu as the "Menu" action below, so this detector adds no node.
      excludeFromSemantics: true,
      onLongPressStart: (press) =>
          showMugMenu(context, mug, at: press.globalPosition),
      child: PencilPressable(
        onTap: () => AppRoutes.openMug(context, mug.id),
        semanticLabel: copies > 1
            ? Strings.shelfMugOwnedCopies(mug.localName, copies)
            : Strings.shelfMugOwned(mug.localName),
        builder: (context, press, lift, focused) => Semantics(
          customSemanticsActions: {
            CustomSemanticsAction(label: Strings.menuAction): () =>
                showMugMenu(context, mug),
          },
          child: ExcludeSemantics(
            child: Center(
              child: SizedBox.square(
                dimension: size,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    PencilLiftChild(
                      press: press,
                      lift: lift,
                      child: MugHero(
                        mugId: mug.id,
                        spot: MugHeroSpot.list,
                        child: FlybyTarget(
                          child: MugPicture(mug: mug, size: size, dieCut: true),
                        ),
                      ),
                    ),
                    if (steam && !context.pencil.clear.isPlain)
                      Positioned(
                        top: -_steamRise,
                        left: size * 0.42 - PencilTokens.steamSize.width / 2,
                        child: const IgnorePointer(child: PencilDoodle.steam()),
                      ),
                    if (copies > 1)
                      Positioned(
                        top: -10,
                        right: -10,
                        child: PencilBadge(
                          label: Strings.copiesBadge(copies),
                          index: pencilHashText(mug.id),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The name of a mug, printed flat on the page under its step: two lines at
/// most, an ellipsis after. It takes the same taps as the mug and is hidden
/// from a screen reader (the mug speaks the name).
class ShelfName extends StatelessWidget {
  const ShelfName({super.key, required this.mug});

  final Mug mug;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => AppRoutes.openMug(context, mug.id),
        onLongPressStart: (press) =>
            showMugMenu(context, mug, at: press.globalPosition),
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: WholeName(
            mug.localName,
            joints: mug.nameJoints,
            maxLines: 2,
            align: TextAlign.center,
            style: pencilLabelStyle(
              context,
              AppTextSizes.bodySmall,
              context.pencil.colors.ink,
            ),
          ),
        ),
      ),
    );
  }
}
