import 'package:flutter/widgets.dart';

import '../data/support_store.dart';

/// Gives the Thanks screen the tips. A screen that reads [of] rebuilds when
/// the products, a purchase or the credits change.
class SupportScope extends InheritedNotifier<SupportStore> {
  const SupportScope({
    super.key,
    required SupportStore store,
    required super.child,
  }) : super(notifier: store);

  /// The tips, rebuilding [context] on every change.
  static SupportStore of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SupportScope>();
    assert(scope != null, 'No SupportScope above this context');
    return scope!.notifier!;
  }
}
