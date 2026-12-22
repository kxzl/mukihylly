import 'dart:async';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/backup_status.dart';
import '../../models/app_settings.dart';
import '../../strings.dart';
import '../backup_scope.dart';
import '../collection_scope.dart';
import '../motion/motion_specs.dart';
import '../motion/sticky_note_toast.dart';
import '../routes.dart';
import '../screens/settings/backup_actions.dart';

/// Sits once in the home screen and, when a backup is overdue, shows one sticky note
/// with a "Back up now" button a little after the app opens. The note goes
/// away by itself and nothing else changes. After it was shown, no other one
/// comes for [BackupReminder.wait]; "Back up now" opens the share sheet, and
/// the reminders can be switched off in Settings. It waits while another
/// screen or dialog is over Home, or another slip is up.
///
/// It also says that a change could not be saved: once, again when saving fails
/// anew after it worked, and each time the user comes back to the app while
/// saving still fails.
class BackupReminderHost extends StatefulWidget {
  const BackupReminderHost({super.key, required this.child, this.delay});

  final Widget child;

  /// How long after the first build the note may come. Tests shorten it.
  final Duration? delay;

  /// The pause after the app opens, so the note never competes with the first
  /// frames.
  static const Duration defaultDelay = Duration(seconds: 3);

  /// How long the note stays.
  static const Duration hold = MotionSpecs.noteHoldUndo;

  /// How soon it looks again when it has to wait.
  static const Duration retry = Duration(seconds: 1);

  /// How long the "could not be read" notice stays.
  static const Duration noticeHold = Duration(seconds: 15);

  @override
  State<BackupReminderHost> createState() => _BackupReminderHostState();
}

/// The stores whose failing saves the user has been told about. Home may be
/// built anew, so it does not belong to one host.
final Expando<bool> _toldNotSaved = Expando<bool>('toldNotSaved');

/// The stores whose unread collection the user has been told about: once per
/// run, also when Home is opened anew.
final Expando<bool> _toldUnread = Expando<bool>('toldUnread');

class _BackupReminderHostState extends State<BackupReminderHost>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _checked = false;
  ValueListenable<bool>? _saveFailed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  // A save that fails as the app goes to the background is told on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _toldNotSaved[CollectionScope.storeOf(context)] = false;
    }
    _notSaved();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final saveFailed = CollectionScope.storeOf(context).saveFailed;
    if (!identical(saveFailed, _saveFailed)) {
      _saveFailed?.removeListener(_notSaved);
      _saveFailed = saveFailed..addListener(_notSaved);
    }
    if (_checked) return;
    _checked = true;
    _timer = Timer(widget.delay ?? BackupReminderHost.defaultDelay, _show);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _saveFailed?.removeListener(_notSaved);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _notSaved() {
    if (!mounted) return;
    final store = CollectionScope.storeOf(context);
    // A save that went through: the next failure is news again.
    if (!(_saveFailed?.value ?? false)) {
      _toldNotSaved[store] = false;
      return;
    }
    if (_toldNotSaved[store] ?? false) return;
    final app = WidgetsBinding.instance.lifecycleState;
    if (app != null && app != AppLifecycleState.resumed) return;
    _toldNotSaved[store] = true;
    StickyNoteToast.show(
      context,
      message: Strings.saveFailed,
      tint: StickyTint.heart,
      isError: true,
      hold: BackupReminderHost.noticeHold,
    );
  }

  /// True, with another look booked, while a screen or dialog is over Home or
  /// another slip is up.
  bool _mustWait() {
    if (ModalRoute.of(context)?.isCurrent != false &&
        !StickyNoteToast.isShowing(context)) {
      return false;
    }
    _timer = Timer(BackupReminderHost.retry, _show);
    return true;
  }

  Future<void> _show() async {
    if (!mounted || _mustWait()) return;
    // A collection that could not be read comes first: say so, plainly.
    final store = CollectionScope.storeOf(context);
    if (store.readOnly || store.keptBadFile) {
      if (_toldUnread[store] ?? false) return;
      final restorable =
          !store.readOnly && await store.newestSetAside() != null;
      if (!mounted || _mustWait()) return;
      _toldUnread[store] = true;
      StickyNoteToast.show(
        context,
        message: store.readOnly
            ? Strings.collectionLocked(moveFailed: store.moveFailed)
            : Strings.collectionSetAside,
        tint: StickyTint.heart,
        isError: true,
        hold: BackupReminderHost.noticeHold,
        // The first page's two big buttons are low: the note goes above.
        atTop:
            CollectionScope.of(context).entries.isEmpty &&
            CollectionScope.of(context).settings.homeView == HomeView.shelf,
        actionLabel: restorable ? Strings.collectionNoticeAction : null,
        onAction: restorable
            ? () => Navigator.of(context).pushNamed(AppRoutes.safe)
            : null,
      );
      return;
    }
    final status = BackupScope.statusOf(context);
    final now = DateTime.now();
    final due = BackupReminder.evaluate(
      status: status,
      mugs: CollectionScope.of(context).entries.length,
      now: now,
    );
    if (due == null) return;
    // Marked first, so the note cannot come twice.
    status.remindLater(BackupReminder.wait);
    final stopped = due.kind == ReminderKind.copyStopped;
    if (stopped) status.noteCopyWarned();
    StickyNoteToast.show(
      context,
      message: switch (due.kind) {
        ReminderKind.changes => Strings.remindChanges(due.count),
        ReminderKind.month => Strings.remindMonth(due.since!),
        ReminderKind.never => Strings.remindNever(
          CollectionScope.of(context).entries.length,
        ),
        ReminderKind.copyStopped => Strings.remindCopyStopped,
      },
      hold: BackupReminderHost.hold,
      actionLabel: stopped
          ? Strings.collectionNoticeAction
          : Strings.remindAction,
      onAction: () => stopped
          ? Navigator.of(context).pushNamed(AppRoutes.safe)
          : exportBackup(context),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
