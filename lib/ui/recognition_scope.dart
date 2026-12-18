import 'package:flutter/widgets.dart';

import '../logic/mug_matcher.dart';

/// Gives the screens the [MugMatcher], or nothing: without a model and the
/// catalog vectors on the phone the matcher is null and quick scan is absent.
class RecognitionScope extends InheritedWidget {
  const RecognitionScope({
    super.key,
    required this.matcher,
    required super.child,
  });

  final MugMatcher? matcher;

  /// The matcher, or null. Does not rebuild [context] later: the matcher of an
  /// app never changes while it runs.
  static MugMatcher? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RecognitionScope>()?.matcher;

  @override
  bool updateShouldNotify(RecognitionScope old) => old.matcher != matcher;
}
