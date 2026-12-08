import 'package:flutter/widgets.dart';

import '../data/catalog_repository.dart';

/// Gives every screen the catalog repository. A screen that reads [of]
/// rebuilds when the catalog state changes.
class CatalogScope extends InheritedNotifier<CatalogRepository> {
  const CatalogScope({
    super.key,
    required CatalogRepository repository,
    required super.child,
  }) : super(notifier: repository);

  /// The current catalog state. Needs a [CatalogScope] above [context].
  static CatalogState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<CatalogScope>();
    assert(scope != null, 'No CatalogScope above this context');
    return scope!.notifier!.value;
  }
}
