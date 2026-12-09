// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../pencil/pencil.dart';

/// A block of text on a kit card: real [Text] on the card's calm paper, in
/// the kit's body style. [index] seeds the cut and the small tilt; without
/// it the card sits straight (a status line).
class TextCard extends StatelessWidget {
  const TextCard(this.text, {super.key, this.index, this.strong = false});

  final String text;
  final int? index;

  /// A line to notice (thank you), set bolder.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final ink = context.pencil.colors.ink;
    return PencilCard(
      index: index,
      child: Text(
        text,
        style: pencilLabelStyle(
          context,
          AppTextSizes.body,
          ink,
          weight: strong ? AppFontWeights.title : AppFontWeights.body,
        ).copyWith(height: 1.4),
      ),
    );
  }
}

/// Several paragraphs on one kit card, in reading order. With [divided] a thin
/// pencil-grey line sits between them, so each paragraph reads as its own
/// section; without it they are only spaced apart. [strongFirst] sets the
/// first paragraph bolder, as the lead. With a [tint] the text sits on a taped
/// note of that tint (note ink) instead of a paper card.
class TextSections extends StatelessWidget {
  const TextSections(
    this.texts, {
    super.key,
    this.index,
    this.divided = true,
    this.strongFirst = false,
    this.tint,
    this.doodle,
  });

  final List<String> texts;
  final int? index;
  final bool divided;
  final bool strongFirst;

  /// A note tint, or null for a card of paper.
  final PencilTint? tint;

  /// A note doodle in the top right corner of the note, or null.
  final PencilDoodleKind? doodle;

  @override
  Widget build(BuildContext context) {
    final colors = context.pencil.colors;
    final note = tint != null;
    final ink = note ? colors.noteInk : colors.ink;
    TextStyle style(bool strong) => pencilLabelStyle(
      context,
      AppTextSizes.body,
      ink,
      weight: strong ? AppFontWeights.title : AppFontWeights.body,
    ).copyWith(height: 1.4);
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (doodle != null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: PencilDoodle.note(doodle!),
          ),
        for (var i = 0; i < texts.length; i++) ...[
          if (i > 0)
            divided
                ? Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.sm,
                    ),
                    // A flat 1 dp line in the soft ink: no shadow, no layer.
                    child: ColoredBox(
                      color: (note ? colors.noteInkSoft : colors.inkSoft)
                          .withValues(alpha: .45),
                      child: const SizedBox(height: 1),
                    ),
                  )
                : const SizedBox(height: AppSpacing.sm),
          Text(texts[i], style: style(strongFirst && i == 0)),
        ],
      ],
    );
    final t = tint;
    return t == null
        ? PencilCard(index: index, child: column)
        : PencilNote(tint: t, index: index, child: column);
  }
}
