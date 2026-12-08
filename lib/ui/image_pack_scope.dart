import 'package:flutter/widgets.dart';

import '../data/image_pack_repository.dart';

/// Gives every screen the image pack. Only a widget that reads [of] rebuilds
/// when the download progresses.
class ImagePackScope extends InheritedNotifier<ImagePackRepository> {
  const ImagePackScope({
    super.key,
    required ImagePackRepository pack,
    required super.child,
  }) : super(notifier: pack);

  /// The pack, and [context] rebuilds when it changes. Needs an
  /// [ImagePackScope] above [context].
  static ImagePackRepository of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ImagePackScope>();
    assert(scope != null, 'No ImagePackScope above this context');
    return scope!.notifier!;
  }

  /// The pack, to start a download from a gesture. Does not rebuild
  /// [context].
  static ImagePackRepository readOf(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<ImagePackScope>();
    assert(scope != null, 'No ImagePackScope above this context');
    return scope!.notifier!;
  }
}
