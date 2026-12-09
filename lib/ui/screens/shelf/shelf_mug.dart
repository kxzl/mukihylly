// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../motion/mug_flight.dart';
import '../../motion/pop_up.dart';
import '../../pencil/pencil.dart';
import '../../routes.dart';
import '../../widgets/mug_picture.dart';
import '../../widgets/mug_menu.dart';

/// One mug standing on a plank: a paper card with the mug picture, a name tag
/// hanging under it and, for extra copies, an "x2" badge. Tapping it opens the
/// mug detail; pressing and holding it opens the quick actions menu (a screen
/// reader gets the same as a custom action).
class ShelfMug extends StatelessWidget {
  const ShelfMug({
    super.key,
    required this.mug,
    required this.size,
    required this.copies,
    required this.column,
    this.index,
    this.steam = false,
    this.placeholderSlot,
  });

  final Mug mug;

  /// Width and height of the mug picture.
  final double size;

  /// Copies of this mug, at least 1.
  final int copies;

  /// Place on the plank.
  final int column;

  /// Place in the whole shelf: seeds the cut and the tilt of the card and the
  /// tag, so they stay put on scroll. Defaults to [column].
  final int? index;

  /// A curl of steam over the mouth of the mug: the one just added.
  final bool steam;

  /// The placeholder colour slot from `MugPicture.placeholderSlots` of the
  /// whole plank, so neighbours on it differ.
  final int? placeholderSlot;

  /// How far the steam rises above the top of the card, into the gap over
  /// it. The rest of it lies over the mug picture, above the mouth.
  static const double _steamRise = 12;

  /// Paper between the card edge and the picture.
  static const double cardPad = 8;

  /// Width and height of the card for a picture of [size].
  static double cardSize(double size) => size + 2 * cardPad;

  @override
  Widget build(BuildContext context) {
    final place = index ?? column;
    final card = cardSize(size);
    return PopUp(
      child: Semantics(
        button: true,
        label: mug.name,
        excludeSemantics: true,
        onTap: () => AppRoutes.openMug(
          context,
          mug.id,
          placeholderSlot: placeholderSlot,
        ),
        customSemanticsActions: {
          CustomSemanticsAction(label: Strings.menuAction): () =>
              showMugMenu(context, mug),
        },
        child: GestureDetector(
          // Behind the card: the tag and the gaps open the mug too. The card
          // takes its own tap (it lifts), and this one takes the long press.
          behavior: HitTestBehavior.opaque,
          onTap: () => AppRoutes.openMug(
            context,
            mug.id,
            placeholderSlot: placeholderSlot,
          ),
          onLongPressStart: (press) =>
              showMugMenu(context, mug, at: press.globalPosition),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox.square(
                    dimension: card,
                    child: PencilCard(
                      index: place,
                      carriesText: false,
                      padding: const EdgeInsets.all(cardPad),
                      onTap: () => AppRoutes.openMug(
                        context,
                        mug.id,
                        placeholderSlot: placeholderSlot,
                      ),
                      semanticLabel: mug.name,
                      // The user's own photo when there is one, else the
                      // catalog picture, else the cut-paper placeholder.
                      child: MugHero(
                        mugId: mug.id,
                        spot: MugHeroSpot.list,
                        child: MugPicture(
                          mug: mug,
                          size: size,
                          pencilPlaceholder: true,
                          placeholderSlot: placeholderSlot,
                        ),
                      ),
                    ),
                  ),
                  if (steam)
                    Positioned(
                      top: -_steamRise,
                      left: card * 0.42 - PencilTokens.steamSize.width / 2,
                      child: const IgnorePointer(child: PencilDoodle.steam()),
                    ),
                  if (copies > 1)
                    Positioned(
                      top: -10,
                      right: -10,
                      child: PencilBadge(
                        label: Strings.copiesBadge(copies),
                        index: place,
                      ),
                    ),
                ],
              ),
              // Two lines at the one tag size: a long name wraps, and only a
              // name longer than two lines ends in an ellipsis (the full name
              // is the card's label for a screen reader and the title of the
              // detail page).
              PencilTag(label: mug.name, index: place, maxLines: 2),
            ],
          ),
        ),
      ),
    );
  }
}
