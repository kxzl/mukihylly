import 'package:flutter/widgets.dart';

import '../logic/scene_pick.dart';

/// Gives every screen the [SceneSession] of this app start, so the random
/// scene is picked once and stays the same until the app restarts.
class SceneScope extends InheritedWidget {
  const SceneScope({super.key, required this.session, required super.child});

  final SceneSession session;

  /// The session. Needs a [SceneScope] above [context].
  static SceneSession of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<SceneScope>();
    assert(scope != null, 'No SceneScope above this context');
    return scope!.session;
  }

  @override
  bool updateShouldNotify(SceneScope oldWidget) => session != oldWidget.session;
}
