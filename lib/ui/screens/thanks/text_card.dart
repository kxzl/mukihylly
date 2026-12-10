// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import '../../pencil/pencil.dart';
import '../settings/printed_panel.dart';

TextStyle _bodyStyle(BuildContext context, {bool strong = false}) =>
    pencilLabelStyle(
      context,
      AppTextSizes.body,
      context.pencil.colors.ink,
      weight: strong ? AppFontWeights.title : AppFontWeights.body,
    ).copyWith(height: 1.4);

/// A block of text printed flat on the page (owner decision D6: no card, no
/// note): real [Text] in the kit's body style on the calm endpaper. A status
/// line, a notice.
class TextCard extends StatelessWidget {
  const TextCard(this.text, {super.key, this.strong = false});

  final String text;

  /// A line to notice (thank you), set bolder.
  final bool strong;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: _bodyStyle(context, strong: strong));
}

/// Where a critter may land on About and Say thanks ([BookGag], owner
/// decision D8): on top of the page's doodle.
abstract final class TextGags {
  static const doodle = BookGagSpot('text-doodle');
}

/// Several paragraphs printed flat on the page, in reading order. With
/// [divided] a thin printed rule sits between them, so each paragraph reads
/// as its own section; without it they are only spaced apart. [strongFirst]
/// sets the first paragraph bolder, as the lead. With a [doodle] one
/// [doodleSize] drawing stands at the top, beside the first paragraph, with
/// a die-cut edge and a flat shadow: the only piece of the block that
/// stands. A critter may perch on it ([TextGags.doodle]).
class TextSections extends StatelessWidget {
  const TextSections(
    this.texts, {
    super.key,
    this.divided = true,
    this.strongFirst = false,
    this.doodle,
  });

  final List<String> texts;
  final bool divided;
  final bool strongFirst;

  /// A note doodle standing at the top right, or null.
  final PencilDoodleKind? doodle;

  /// The doodle's box, margin included.
  static const double doodleSize = 72;

  /// The room kept over the doodle for a critter on it.
  static const double perchRoom = 28;

  /// The bird on the doodle.
  static const double birdSize = 48;

  @override
  Widget build(BuildContext context) {
    final mark = doodle;
    Widget text(int i) => Text(
      texts[i],
      style: _bodyStyle(context, strong: strongFirst && i == 0),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (mark != null)
          Padding(
            padding: const EdgeInsets.only(top: perchRoom),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.m,
              children: [
                Expanded(child: texts.isEmpty ? const SizedBox() : text(0)),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    StandUp(
                      depth: BookDepth.floor,
                      child: PencilDoodleSticker(mark, size: doodleSize),
                    ),
                    Positioned(
                      top: 6 - birdSize,
                      right: AppSpacing.s,
                      child: const BookGag(
                        spot: TextGags.doodle,
                        child: StandUp(
                          depth: BookDepth.floor,
                          child: PencilCritter(
                            PencilCritterKind.bird,
                            size: Size.square(birdSize),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        for (var i = mark != null ? 1 : 0; i < texts.length; i++) ...[
          if (i > 0)
            divided
                ? const PrintedRule(space: AppSpacing.sm)
                : const SizedBox(height: AppSpacing.sm),
          text(i),
        ],
      ],
    );
  }
}
