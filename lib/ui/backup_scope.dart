import 'package:flutter/widgets.dart';

import '../data/backup_service.dart';

/// Gives the Settings rows the backup service. Nothing is read or written
/// until a row is tapped.
class BackupScope extends InheritedWidget {
  const BackupScope({super.key, required this.service, required super.child});

  final BackupService service;

  /// The service. Needs a [BackupScope] above [context]. Does not rebuild
  /// [context]: use it in a gesture callback.
  static BackupService of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<BackupScope>();
    assert(scope != null, 'No BackupScope above this context');
    return scope!.service;
  }

  @override
  bool updateShouldNotify(BackupScope oldWidget) =>
      service != oldWidget.service;
}
