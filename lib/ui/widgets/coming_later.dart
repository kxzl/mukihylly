// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../motion/sticky_note_toast.dart';

/// Tells the user that a feature is not built yet, on a sticky note.
void showComingLater(BuildContext context) {
  StickyNoteToast.show(context, message: Strings.comingLater);
}

/// A stub screen body for a feature that comes later.
class ComingLaterBody extends StatelessWidget {
  const ComingLaterBody({super.key, this.intro});

  /// A line that says what the screen will hold.
  final String? intro;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final intro = this.intro;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (intro != null) Text(intro, style: text.bodyLarge),
          Text(Strings.comingLater, style: text.titleMedium),
        ],
      ),
    );
  }
}
