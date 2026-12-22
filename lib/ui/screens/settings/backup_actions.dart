// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/backup_service.dart';
import '../../../data/backup_status.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../backup_scope.dart';
import '../../motion/sticky_note_toast.dart';
import '../../pencil/pencil.dart';

/// What a backup problem says on a sticky note.
String backupProblemText(BackupProblem problem) => switch (problem) {
  BackupProblem.notAPack => Strings.importNotAPack,
  BackupProblem.noCollection => Strings.importNoCollection,
  BackupProblem.badCollection => Strings.importBadCollection,
  BackupProblem.newerVersion => Strings.importNewer,
  BackupProblem.unreadable => Strings.importUnreadable,
};

/// What a failed automatic copy says.
String copyProblemText(CopyProblem problem) => switch (problem) {
  CopyProblem.lost => Strings.copyProblemLost,
  CopyProblem.failed => Strings.copyProblemFailed,
};

void _error(BuildContext context, String message) {
  if (!context.mounted) return;
  StickyNoteToast.show(
    context,
    message: message,
    tint: StickyTint.heart,
    isError: true,
  );
}

/// "Save a copy now" (and "Send my mugs"): writes the copy and opens the share
/// sheet. A second tap while the file is being made does nothing. After the
/// sheet closes it says only what is known. With no mug there is nothing to
/// send or to remember.
Future<void> exportBackup(BuildContext context) async {
  final service = BackupScope.of(context);
  if (service.busy) return;
  final store = service.store;
  // A session that cannot read the mugs cannot copy them: say that, not that
  // a file could not be read.
  if (store.readOnly) {
    _error(context, Strings.collectionLocked(moveFailed: store.moveFailed));
    return;
  }
  if (store.value.entries.isEmpty) {
    StickyNoteToast.show(context, message: Strings.copyNothingYet);
    return;
  }
  service.busy = true;
  try {
    final sent = await service.exportAndShare();
    if (context.mounted) {
      StickyNoteToast.show(
        context,
        message: sent ? Strings.copyMade : Strings.copyNotSent,
      );
    }
  } on BackupException catch (e) {
    if (context.mounted) _error(context, backupProblemText(e.problem));
  } catch (_) {
    if (context.mounted) _error(context, Strings.exportFailed);
  } finally {
    service.busy = false;
  }
}

/// "Bring a copy back" (and "Get my mugs back"): picks a file, checks it, asks before it replaces
/// anything, then restores it. Any problem leaves the collection as it was
/// and shows a message.
Future<void> importBackup(BuildContext context) async {
  final service = BackupScope.of(context);
  if (service.busy) return;
  // A session that cannot save cannot bring a copy back: say so first.
  final store = service.store;
  if (store.readOnly) {
    _error(context, Strings.collectionLocked(moveFailed: store.moveFailed));
    return;
  }
  service.busy = true;
  try {
    final file = await service.pickFile();
    if (file == null || !context.mounted) return;
    final preview = await service.inspect(file);
    if (!context.mounted) return;
    final result = await showPencilDialog<_ImportResult>(
      context,
      barrierDismissible: false,
      builder: (_) => _ImportDialog(service: service, preview: preview),
    );
    if (result == null || !context.mounted) return;
    final problem = result.problem;
    if (problem != null) {
      _error(context, backupProblemText(problem));
    } else if (result.failed) {
      _error(context, Strings.importFailed);
    } else {
      StickyNoteToast.show(
        context,
        message: Strings.importDone(preview.owned, preview.photos),
      );
    }
  } on BackupException catch (e) {
    _error(context, backupProblemText(e.problem));
  } catch (_) {
    _error(context, Strings.importUnreadable);
  } finally {
    service.busy = false;
  }
}

/// How the confirm dialog ended. A null result means the user cancelled.
class _ImportResult {
  const _ImportResult({this.problem, this.failed = false});

  final BackupProblem? problem;
  final bool failed;
}

/// Says what will happen on a sticky note and waits for a yes. Nothing is replaced before the
/// user taps Replace. While it restores, both buttons are off.
class _ImportDialog extends StatefulWidget {
  const _ImportDialog({required this.service, required this.preview});

  final BackupService service;
  final BackupPreview preview;

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  bool _working = false;

  Future<void> _replace() async {
    setState(() => _working = true);
    _ImportResult result;
    try {
      await widget.service.apply(widget.preview);
      result = const _ImportResult();
    } on BackupException catch (e) {
      result = _ImportResult(problem: e.problem);
    } catch (_) {
      result = const _ImportResult(failed: true);
    }
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    final now = widget.service.store.value;
    return PopScope(
      // Back does not close the note while it restores: the restore pops it.
      canPop: !_working,
      child: PencilNoteDialog(
        title: Strings.importConfirmTitle,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(Strings.importConfirmBody),
            const SizedBox(height: AppSpacing.s),
            Text(Strings.importYouHave(now.ownedCount, now.wishlistIds.length)),
            Text(
              Strings.importFileHas(
                preview.owned,
                preview.wanted,
                preview.photos,
              ),
            ),
            if (_working) Text(Strings.importWorking),
          ],
        ),
        actions: [
          PencilButton(
            pullTab: true,
            label: Strings.importCancel,
            primary: false,
            index: 1,
            onPressed: _working ? null : () => Navigator.of(context).pop(),
          ),
          PencilButton(
            pullTab: true,
            label: Strings.importReplace,
            onPressed: _working ? null : _replace,
          ),
        ],
      ),
    );
  }
}
