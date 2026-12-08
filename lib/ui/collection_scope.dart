import 'package:flutter/widgets.dart';

import '../data/collection_store.dart';

/// Gives every screen the collection store. A screen that reads [of] rebuilds
/// when any mark or setting changes.
class CollectionScope extends InheritedNotifier<CollectionStore> {
  const CollectionScope({
    super.key,
    required CollectionStore store,
    required super.child,
  }) : super(notifier: store);

  /// The current collection and settings. Needs a [CollectionScope] above
  /// [context], and makes [context] rebuild on every change.
  static CollectionState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<CollectionScope>();
    assert(scope != null, 'No CollectionScope above this context');
    return scope!.notifier!.value;
  }

  /// The store, to mark mugs or change settings. Does not rebuild [context]:
  /// use it in a gesture callback.
  static CollectionStore storeOf(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<CollectionScope>();
    assert(scope != null, 'No CollectionScope above this context');
    return scope!.notifier!;
  }
}
