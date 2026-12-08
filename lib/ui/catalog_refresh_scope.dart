import 'package:flutter/widgets.dart';

import '../data/catalog_refresh.dart';

/// Gives every screen the catalog refresh: its last result and the image kill
/// switch. Only a widget that reads [of] rebuilds when it changes.
class CatalogRefreshScope extends InheritedNotifier<CatalogRefresh> {
  const CatalogRefreshScope({
    super.key,
    required CatalogRefresh refresh,
    required super.child,
  }) : super(notifier: refresh);

  /// The refresh, and [context] rebuilds when it changes. Needs a
  /// [CatalogRefreshScope] above [context].
  static CatalogRefresh of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<CatalogRefreshScope>();
    assert(scope != null, 'No CatalogRefreshScope above this context');
    return scope!.notifier!;
  }

  /// The refresh, to start a check from a gesture. Does not rebuild
  /// [context].
  static CatalogRefresh readOf(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<CatalogRefreshScope>();
    assert(scope != null, 'No CatalogRefreshScope above this context');
    return scope!.notifier!;
  }
}
