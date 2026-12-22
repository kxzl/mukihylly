// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/collection_file.dart';
import '../../../data/collection_store.dart';
import '../../../strings.dart';
import '../../collection_scope.dart';
import '../../pencil/pencil.dart';
import 'backup_actions.dart';
import 'note_row.dart';
import 'printed_panel.dart';
import 'setting_text.dart';

/// Shows [child], and below it a row for each collection that a copy replaced:
/// the Undo of "Bring a copy back", for as long as it is kept. Then, only when the phone holds a collection that
/// was set aside because it could not be read (`set_aside/`), a "Restore
/// set-aside collection" row with its date and mug count. A tap asks first;
/// the restore keeps the current collection aside, so nothing is lost.
class RestoreAsideRow extends StatefulWidget {
  const RestoreAsideRow({super.key, required this.child});

  final Widget child;

  @override
  State<RestoreAsideRow> createState() => _RestoreAsideRowState();
}

class _RestoreAsideRowState extends State<RestoreAsideRow> {
  SetAsideCollection? _aside;
  List<SetAsideCollection> _undoable = const [];
  Object? _entries;
  bool _working = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A copy brought back, or an Undo, changes the lists too.
    final entries = CollectionScope.of(context).entries;
    if (!identical(entries, _entries)) {
      _entries = entries;
      _look();
    }
  }

  Future<void> _look() async {
    final store = CollectionScope.storeOf(context);
    final (aside, undoable) = await (
      store.newestSetAside(),
      store.undoable(),
    ).wait;
    if (!mounted) return;
    setState(() {
      _aside = aside;
      _undoable = undoable;
    });
  }

  Future<void> _restore(SetAsideCollection aside) async {
    if (_working) return;
    _working = true;
    try {
      final mugs = aside.state.entries.length;
      final undo = aside.until != null;
      final switchBack = undo && aside.byUndo;
      final ok = await showPencilConfirm(
        context,
        title: switchBack
            ? Strings.switchBackTitle
            : undo
            ? Strings.undoRestoreTitle
            : Strings.restoreAsideTitle,
        message: undo
            ? Strings.undoRestoreBody(
                aside.at,
                mugs,
                DateTime.now().add(CollectionFile.undoKept),
              )
            : Strings.restoreAsideBody(mugs),
        confirmLabel: switchBack
            ? Strings.switchBackYes
            : undo
            ? Strings.undo
            : Strings.importReplace,
        cancelLabel: Strings.importCancel,
      );
      if (!ok || !mounted) return;
      await bringBack(
        context,
        aside,
        done: undo ? Strings.undoRestoreDone : Strings.restoreAsideDone,
      );
    } finally {
      _working = false;
    }
    if (mounted) await _look();
  }

  @override
  Widget build(BuildContext context) {
    final aside = _aside;
    final store = CollectionScope.storeOf(context);
    final notice = store.readOnly
        ? Strings.collectionLocked(moveFailed: store.moveFailed)
        : store.keptBadFile
        ? Strings.collectionSetAside
        : null;
    if (aside == null && notice == null && _undoable.isEmpty) {
      return widget.child;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.child,
        for (final a in _undoable) ...[
          const PrintedRule(),
          NoteRow(
            key: ValueKey(a.file.path),
            title: a.byUndo
                ? Strings.switchBackTitle
                : Strings.undoRestoreTitle,
            state: Strings.undoRestoreState(
              a.at,
              a.state.entries.length,
              a.until!,
            ),
            arrow: true,
            onTap: () => _restore(a),
          ),
        ],
        if (notice != null) ...[
          const PrintedRule(),
          Text(
            notice,
            key: const ValueKey('collection-notice'),
            style: settingState(context),
          ),
        ],
        if (aside != null) ...[
          const PrintedRule(),
          NoteRow(
            key: const ValueKey('restore-aside'),
            title: Strings.restoreAsideTitle,
            state: Strings.restoreAsideState(
              aside.at,
              aside.state.entries.length,
            ),
            arrow: true,
            onTap: () => _restore(aside),
          ),
        ],
      ],
    );
  }
}
