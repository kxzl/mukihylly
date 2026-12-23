// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';

/// Information: a flat field of quiet colour behind the words, with no line, no
/// shadow and no tilt, so it cannot be taken for a button. In a [tint] of note
/// paper (heart for what is important; the text on it reads in `noteInk`), or
/// with none in plain paper, for words over the camera picture.
class PrintedPanel extends StatelessWidget {
  const PrintedPanel({
    super.key,
    this.tint,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.m),
  });

  final PencilTint? tint;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final note = tint;
    if (context.pencil.clear.on && note != null) {
      // White, with a thick bar at the start: not a frame, so not a button.
      return DecoratedBox(
        decoration: BoxDecoration(
          color: c.card,
          border: BorderDirectional(start: BorderSide(color: c.ink, width: 8)),
        ),
        child: Padding(
          padding: padding.add(const EdgeInsetsDirectional.only(start: 8)),
          child: child,
        ),
      );
    }
    return ColoredBox(
      color: note == null ? c.card : c.noteFill(note),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// A thin printed rule between rows: a flat 1 dp line in the soft ink, with
/// [space] above and below. No layer.
class PrintedRule extends StatelessWidget {
  const PrintedRule({
    super.key,
    this.onNote = false,
    this.space = AppSpacing.s,
  });

  /// True on a tinted panel (note ink), false on the page.
  final bool onNote;
  final double space;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final clear = context.pencil.clear.on;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: space),
      child: ExcludeSemantics(
        child: ColoredBox(
          color: (onNote ? c.noteInkSoft : c.inkSoft).withValues(
            alpha: clear ? 1 : .45,
          ),
          child: SizedBox(height: clear ? 1.5 : 1, width: double.infinity),
        ),
      ),
    );
  }
}
