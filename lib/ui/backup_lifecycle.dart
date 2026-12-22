import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/backup_status.dart';
import '../data/collection_store.dart';
import '../data/folder_copy.dart';

/// Watches the app leaving the screen. It saves the collection at once, so a
/// change made a moment before the phone kills the app is not lost. When the
/// app goes to the background it also saves what it remembers about backups, and writes the automatic copy when one is due
/// (changes since the last copy, none tried today). It does not need a
/// background worker: the data only changes while the app is open.
class BackupLifecycle extends StatefulWidget {
  const BackupLifecycle({
    super.key,
    required this.store,
    required this.status,
    required this.autoCopy,
    required this.child,
  });

  final CollectionStore store;
  final BackupStatus status;
  final AutoCopyService autoCopy;
  final Widget child;

  @override
  State<BackupLifecycle> createState() => _BackupLifecycleState();
}

class _BackupLifecycleState extends State<BackupLifecycle>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A copy that was due when the app was last closed is written after the
    // first frame, so it never delays the start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.autoCopy.copyIfDue();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    // A save that throws is reported, and stops nothing below.
    unawaited(
      Future.sync(widget.store.flush).catchError((Object e, StackTrace stack) {
        FlutterError.reportError(
          FlutterErrorDetails(exception: e, stack: stack),
        );
      }),
    );
    if (state != AppLifecycleState.paused) return;
    // Both calls never throw. The copy asks the store for its document, which
    // saves any change first.
    widget.status.save();
    widget.autoCopy.copyIfDue();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
