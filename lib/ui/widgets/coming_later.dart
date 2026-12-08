// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';

/// Tells the user that a feature is not built yet.
// TODO(motion): the sticky-note toast from the motion kit replaces this.
void showComingLater(BuildContext context) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    const SnackBar(content: Text(Strings.comingLater)),
  );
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
