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

/// Several paragraphs printed flat on the page, in reading order. With
/// [divided] a thin printed rule sits between them, so each paragraph reads
/// as its own section; without it they are only spaced apart. [strongFirst]
/// sets the first paragraph bolder, as the lead. With a [doodle] one small
/// drawing stands at the top right: the only piece of the block that stands.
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

  /// A note doodle in the top right corner, or null.
  final PencilDoodleKind? doodle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (doodle != null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: StandUp(
              depth: BookDepth.floor,
              child: PencilDoodle.note(doodle!),
            ),
          ),
        for (var i = 0; i < texts.length; i++) ...[
          if (i > 0)
            divided
                ? const PrintedRule(space: AppSpacing.sm)
                : const SizedBox(height: AppSpacing.sm),
          Text(
            texts[i],
            style: _bodyStyle(context, strong: strongFirst && i == 0),
          ),
        ],
      ],
    );
  }
}
