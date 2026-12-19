import 'package:flutter/widgets.dart';

import '../data/recognition_repository.dart';

/// Gives every screen the quick scan files (model and vectors on the phone).
/// Only a widget that reads [of] rebuilds when the download progresses.
class RecognitionFilesScope extends InheritedNotifier<RecognitionRepository> {
  const RecognitionFilesScope({
    super.key,
    required RecognitionRepository files,
    required super.child,
  }) : super(notifier: files);

  /// The files, and [context] rebuilds when they change.
  static RecognitionRepository of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<RecognitionFilesScope>();
    assert(scope != null, 'No RecognitionFilesScope above this context');
    return scope!.notifier!;
  }
}
