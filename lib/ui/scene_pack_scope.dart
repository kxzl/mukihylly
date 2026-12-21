import 'package:flutter/widgets.dart';

import '../data/scene_pack_repository.dart';

/// Gives Settings the scene pack. Only a widget that reads [of] rebuilds when
/// the download progresses.
class ScenePackScope extends InheritedNotifier<ScenePackRepository> {
  const ScenePackScope({
    super.key,
    required ScenePackRepository pack,
    required super.child,
  }) : super(notifier: pack);

  /// The pack, and [context] rebuilds when it changes. Needs a
  /// [ScenePackScope] above [context].
  static ScenePackRepository of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ScenePackScope>();
    assert(scope != null, 'No ScenePackScope above this context');
    return scope!.notifier!;
  }
}
