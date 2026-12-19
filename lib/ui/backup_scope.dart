import 'package:flutter/widgets.dart';

import '../data/backup_service.dart';
import '../data/backup_size.dart';
import '../data/backup_status.dart';
import '../data/folder_copy.dart';

/// Gives the Settings rows and the reminder the backup service, what is
/// remembered about backups and the automatic copy. Nothing is read or
/// written until a row is tapped.
class BackupScope extends InheritedWidget {
  const BackupScope({
    super.key,
    required this.service,
    required this.status,
    required this.autoCopy,
    this.measure = BackupSize.measureApp,
    required super.child,
  });

  final BackupService service;

  /// When the last backup was made and how many changes came since.
  final BackupStatus status;

  /// The automatic copy to a folder the user picked.
  final AutoCopyService autoCopy;

  /// Measures what the collection and photos take. Tests pass a fake.
  final Future<BackupSize> Function() measure;

  static BackupScope _scope(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<BackupScope>();
    assert(scope != null, 'No BackupScope above this context');
    return scope!;
  }

  /// The service. Needs a [BackupScope] above [context]. Does not rebuild
  /// [context]: use it in a gesture callback.
  static BackupService of(BuildContext context) => _scope(context).service;

  /// The backup status. It is a listenable: listen to it with a
  /// `ListenableBuilder`. Does not rebuild [context] by itself.
  static BackupStatus statusOf(BuildContext context) => _scope(context).status;

  /// The automatic copy.
  static AutoCopyService autoCopyOf(BuildContext context) =>
      _scope(context).autoCopy;

  /// The size measure.
  static Future<BackupSize> Function() measureOf(BuildContext context) =>
      _scope(context).measure;

  @override
  bool updateShouldNotify(BackupScope oldWidget) =>
      service != oldWidget.service ||
      status != oldWidget.status ||
      autoCopy != oldWidget.autoCopy;
}
