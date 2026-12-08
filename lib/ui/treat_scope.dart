import 'package:flutter/widgets.dart';

import '../data/treat_store.dart';

/// Gives screens the treat: its progress and its one message.
class TreatScope extends InheritedWidget {
  const TreatScope({super.key, required this.store, required super.child});

  final TreatStore store;

  /// The treat. Needs a [TreatScope] above [context]. It does not rebuild
  /// [context]; the screens that show progress also read `CollectionScope`,
  /// which changes whenever the progress does.
  static TreatStore of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<TreatScope>();
    assert(scope != null, 'No TreatScope above this context');
    return scope!.store;
  }

  @override
  bool updateShouldNotify(TreatScope oldWidget) => store != oldWidget.store;
}
