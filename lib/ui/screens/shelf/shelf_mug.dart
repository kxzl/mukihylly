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
        onTap: () => AppRoutes.openMug(context, mug.id),
        customSemanticsActions: {
          CustomSemanticsAction(label: Strings.menuAction): () =>
              showMugMenu(context, mug),
        },
        child: GestureDetector(
          // Behind the card: the tag and the gaps open the mug too. The card
          // takes its own tap (it lifts), and this one takes the long press.
          behavior: HitTestBehavior.opaque,
          onTap: () => AppRoutes.openMug(context, mug.id),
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
                      onTap: () => AppRoutes.openMug(context, mug.id),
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
                        ),
                      ),
                    ),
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
              // The tag may reach a little past the card, never past the cell.
              LayoutBuilder(
                builder: (context, constraints) => _ShelfTag(
                  name: mug.name,
                  index: place,
                  maxWidth: constraints.maxWidth + _ShelfTag.overhang,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The name tag under a mug card. A name that does not fit shrinks the tag to
/// its cell, down to [minScale]; one that is longer is cut with an ellipsis
/// (the full name is the card's label for a screen reader and the title of
/// the detail page). Big text shrinks the tag the same way.
class _ShelfTag extends StatelessWidget {
  const _ShelfTag({
    required this.name,
    required this.index,
    required this.maxWidth,
  });

  final String name;
  final int index;
  final double maxWidth;

  /// How far a tag may stick out past its card, in all.
  static const double overhang = 8;

  /// The smallest share of the kit's tag type size a name is shrunk to.
  static const double minScale = 0.7;

  @override
  Widget build(BuildContext context) {
    // The tag is as wide as its text plus padding, rounded up to a bucket:
    // find the longest name text that stays inside [maxWidth].
    const bucket = PencilTokens.tagWidthBucket;
    final room =
        (maxWidth / bucket).floor() * bucket - 2 * PencilTokens.tagSidePad;
    final label = fitTagLabel(context, name, room / minScale);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: PencilTag(label: label, index: index),
    );
  }
}

/// [name] cut to at most [width] dp at the kit's tag type size (without the
/// system text scale, which the tag then takes by shrinking), ending in an
/// ellipsis when something was cut.
String fitTagLabel(BuildContext context, String name, double width) {
  final style = pencilLabelStyle(
    context,
    AppTextSizes.tag,
    context.pencil.colors.ink,
  );
  final painter = TextPainter(textDirection: TextDirection.ltr, maxLines: 1);
  double measure(String text) {
    painter.text = TextSpan(text: text, style: style);
    painter.layout();
    return painter.width;
  }

  try {
    if (measure(name) <= width) return name;
    // The longest prefix that fits with the ellipsis, by bisection.
    final chars = name.characters.toList();
    var low = 0, high = chars.length;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (measure('${chars.take(mid).join().trimRight()}…') <= width) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return '${chars.take(low).join().trimRight()}…';
  } finally {
    painter.dispose();
  }
}
