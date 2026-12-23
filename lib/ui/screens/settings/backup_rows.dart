// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/backup_size.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../backup_scope.dart';
import '../../collection_scope.dart';
import '../../motion/sticky_note_toast.dart';
import '../../pencil/pencil.dart';
import 'backup_actions.dart';
import 'note_row.dart';
import 'setting_row.dart';
import 'setting_segments.dart';
import 'setting_text.dart';

/// Who has the mugs, in plain words: only the owner, and Android's own backup
/// is a bonus nobody can check. Printed text, no button.
class DataStaysRow extends StatelessWidget {
  const DataStaysRow({super.key});

  @override
  Widget build(BuildContext context) {
    final soft = settingState(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(Strings.backupStaysBody, style: soft),
        const SizedBox(height: AppSpacing.s),
        Text(Strings.backupAndroidNote, style: soft),
      ],
    );
  }
}

/// What is true about copies now, and the one main button that makes one.
class CopyNowRow extends StatelessWidget {
  const CopyNowRow({super.key});

  @override
  Widget build(BuildContext context) {
    final status = BackupScope.statusOf(context);
    return ListenableBuilder(
      listenable: status,
      builder: (context, _) {
        final last = status.lastBackupAt;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (last == null) ...[
              Text(Strings.onlyOnPhone, style: settingTitle(context)),
              Text(Strings.lastCopyNever, style: settingState(context)),
            ] else ...[
              Text(Strings.lastCopyOn(last), style: settingTitle(context)),
              if (status.unsaved > 0)
                Text(Strings.changesSinceCopy, style: settingState(context)),
            ],
            const SizedBox(height: AppSpacing.sm),
            PencilButton(
              label: Strings.copyNow,
              onPressed: () => exportBackup(context),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(Strings.exportState, style: settingState(context)),
            // The share sheet may offer only apps to send with.
            if (BackupScope.autoCopyOf(context).supported) ...[
              const SizedBox(height: AppSpacing.sm),
              PencilButton(
                key: const ValueKey('copy-on-phone'),
                label: Strings.copyOnPhone,
                primary: false,
                onPressed: () => exportBackup(context, onPhone: true),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// "Save a copy automatically": a folder the user picks in the system picker
/// (Google Drive, Dropbox, Nextcloud or the phone). Only on a phone that can
/// do it.
class AutoCopyRow extends StatefulWidget {
  const AutoCopyRow({super.key});

  @override
  State<AutoCopyRow> createState() => _AutoCopyRowState();
}

class _AutoCopyRowState extends State<AutoCopyRow> {
  bool _busy = false;

  /// Runs [job]. With [announce], it answers whether a copy was written, or
  /// null when the user cancelled: then nothing is said.
  Future<void> _run(
    Future<Object?> Function() job, {
    bool announce = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    Object? written;
    try {
      written = await job();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!announce || !mounted || written == null) return;
    final status = BackupScope.statusOf(context);
    final problem = written == true ? null : status.problem;
    var message = Strings.copySaved;
    if (problem != null) {
      message = copyProblemText(problem);
    } else if (written == false) {
      // Nothing was copied: say why in one line, never "saved".
      final store = CollectionScope.storeOf(context);
      message = store.value.entries.isEmpty && !store.readOnly
          ? Strings.copyNothingYet
          : Strings.copyNotNow;
    }
    StickyNoteToast.show(
      context,
      message: message,
      tint: problem == null ? StickyTint.lamp : StickyTint.heart,
      isError: problem != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = BackupScope.statusOf(context);
    final copy = BackupScope.autoCopyOf(context);
    return ListenableBuilder(
      listenable: status,
      builder: (context, _) {
        final folder = status.folder;
        final last = status.lastCopyAt;
        final problem = status.problem;
        final lines = [
          if (folder == null) Strings.copyBody,
          if (folder != null && status.folderName != null)
            Strings.copyFolder(status.folderName!),
          if (folder != null)
            last == null ? Strings.copyNever : Strings.copyLast(last),
          if (_busy) Strings.copyWorking,
        ];
        return NoteRow(
          title: Strings.copyTitle,
          state: lines.join('\n'),
          error: problem == null ? null : copyProblemText(problem),
          actions: [
            if (folder == null)
              PencilButton(
                pullTab: true,
                label: Strings.copyPick,
                onPressed: _busy
                    ? null
                    : () => _run(copy.choose, announce: true),
              )
            else ...[
              PencilButton(
                pullTab: true,
                label: Strings.copyFolderNow,
                onPressed: _busy
                    ? null
                    : () => _run(copy.copyNow, announce: true),
              ),
              PencilButton(
                pullTab: true,
                primary: false,
                index: 1,
                label: Strings.copyChange,
                onPressed: _busy
                    ? null
                    : () => _run(copy.choose, announce: true),
              ),
              PencilButton(
                pullTab: true,
                primary: false,
                index: 2,
                label: Strings.copyTurnOff,
                onPressed: _busy ? null : () => _run(copy.turnOff),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// How much space the collection and photos take, and a warning when Android's
/// Auto Backup may skip the app (it skips an app over 25 MB without a word).
class BackupSizeRow extends StatefulWidget {
  const BackupSizeRow({super.key});

  @override
  State<BackupSizeRow> createState() => _BackupSizeRowState();
}

class _BackupSizeRowState extends State<BackupSizeRow> {
  Future<BackupSize>? _size;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Measured once when Settings opens, off the UI thread.
    _size ??= BackupScope.measureOf(context)();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<BackupSize>(
      future: _size,
      builder: (context, snapshot) {
        final size = snapshot.data;
        if (size == null) return const SizedBox.shrink();
        final lines = [
          Strings.sizeState(Strings.fileSize(size.bytes)),
          if (size.large && size.legacyPhotos > 0)
            Strings.sizeLegacy(size.legacyPhotos),
        ];
        return NoteRow(
          title: Strings.sizeTitle,
          state: lines.join('\n'),
          error: size.large ? Strings.sizeLarge : null,
        );
      },
    );
  }
}

/// The switch of the backup reminders.
class RemindRow extends StatelessWidget {
  const RemindRow({super.key});

  @override
  Widget build(BuildContext context) {
    final status = BackupScope.statusOf(context);
    return ListenableBuilder(
      listenable: status,
      builder: (context, _) => SettingRow<bool>(
        title: Strings.remindTitle,
        state: status.remindersOff
            ? Strings.remindOffState
            : Strings.remindOnState,
        options: [
          SegmentOption(true, Strings.remindOn),
          SegmentOption(false, Strings.remindOff),
        ],
        value: !status.remindersOff,
        onChanged: (on) => status.setRemindersOff(!on),
      ),
    );
  }
}
