// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../motion/sticky_note_toast.dart';
import '../pencil/pencil.dart';

/// Tells the user that a feature is not built yet, on a sticky note.
void showComingLater(BuildContext context) {
  StickyNoteToast.show(context, message: Strings.comingLater);
}

/// A stub screen body for a feature that comes later: one pencil card.
class ComingLaterBody extends StatelessWidget {
  const ComingLaterBody({super.key, this.intro});

  /// A line that says what the screen will hold.
  final String? intro;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final intro = this.intro;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.m),
        child: PencilCard(
          index: 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (intro != null)
                Text(
                  intro,
                  textAlign: TextAlign.center,
                  style: pencilLabelStyle(
                    context,
                    AppTextSizes.body,
                    c.ink,
                    weight: AppFontWeights.body,
                  ),
                ),
              Text(
                Strings.comingLater,
                textAlign: TextAlign.center,
                style: PencilStyle.hand(
                  Theme.of(context).textTheme.headlineSmall ??
                      const TextStyle(),
                  AppTextSizes.title,
                  c.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
