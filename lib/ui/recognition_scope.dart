import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../logic/mug_matcher.dart';

/// Gives the screens the [MugMatcher], or nothing: without a model and the
/// catalog vectors on the phone there is no matcher.
class RecognitionScope extends InheritedWidget {
  const RecognitionScope({
    super.key,
    required this.matcher,
    this.live,
    this.reload,
    required super.child,
  });

  /// A matcher that never changes (tests, a fake).
  final MugMatcher? matcher;

  /// The matcher of the files on the phone now, when they can change while the
  /// app runs (`MatcherHost.current`). It wins over [matcher].
  final ValueListenable<MugMatcher?>? live;

  /// Looks at the files again (`MatcherHost.reload`).
  final Future<MugMatcher?> Function()? reload;

  /// The matcher there is now, or null. Read it when it is needed: [context]
  /// is not rebuilt when it changes.
  static MugMatcher? maybeOf(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<RecognitionScope>();
    return scope?.live?.value ?? scope?.matcher;
  }

  /// The [reload] of the app, or null when its matcher cannot change.
  static Future<MugMatcher?> Function()? reloadOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RecognitionScope>()?.reload;

  @override
  bool updateShouldNotify(RecognitionScope old) =>
      old.matcher != matcher || old.live != live;
}
