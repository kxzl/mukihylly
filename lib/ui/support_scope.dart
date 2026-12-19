import 'package:flutter/widgets.dart';

import '../data/support_store.dart';

/// Gives the Thanks screen the tips. A screen that reads [of] rebuilds when
/// the products, a purchase or the credits change.
class SupportScope extends InheritedNotifier<SupportStore> {
  const SupportScope({
    super.key,
    required SupportStore store,
    this.tipsEnabled = true,
    required super.child,
  }) : super(notifier: store);

  /// False in the first release: Settings and About then show no tips.
  final bool tipsEnabled;

  /// Whether tips are on. False without a scope (the About screen alone).
  static bool tipsOn(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SupportScope>()?.tipsEnabled ??
      false;

  /// The tips, rebuilding [context] on every change.
  static SupportStore of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SupportScope>();
    assert(scope != null, 'No SupportScope above this context');
    return scope!.notifier!;
  }
}
