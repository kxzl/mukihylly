// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/collection_store.dart';
import '../../../strings.dart';
import '../../collection_scope.dart';
import '../../pencil/pencil.dart';
import 'backup_actions.dart';
import 'delete_kept.dart';
import 'note_row.dart';
import 'printed_panel.dart';
import 'setting_text.dart';

/// Shows [child], and below it a row for each collection that a copy replaced:
/// the Undo of "Bring a copy back", for as long as it is kept. Then, only when the phone holds a collection that
/// was set aside because it could not be read (`set_aside/`), a "Restore
/// set-aside collection" row with its date and mug count. A tap asks first;
/// the restore keeps the current collection aside, so nothing is lost.
class RestoreAsideRow extends StatefulWidget {
  const RestoreAsideRow({super.key, required this.child, this.onDeleted});

  final Widget child;

  /// Called after the user deleted a kept collection.
  final VoidCallback? onDeleted;

  @override
  State<RestoreAsideRow> createState() => _RestoreAsideRowState();
}

class _RestoreAsideRowState extends State<RestoreAsideRow> {
  SetAsideCollection? _aside;
  List<SetAsideCollection> _undoable = const [];
  Object? _entries;
  bool _working = false;
  bool _asking = false;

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
      await askBringBack(context, aside);
    } finally {
      _working = false;
    }
    if (mounted) await _look();
  }

  /// "Delete these": only for a collection whose promised day is over.
  Future<void> _delete(SetAsideCollection aside) async {
    if (_asking) return;
    _asking = true;
    try {
      if (await askDeleteKept(context, aside) && mounted) {
        widget.onDeleted?.call();
      }
    } finally {
      _asking = false;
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
            state: _stateOf(a),
            arrow: true,
            onTap: () => _restore(a),
            actions: [
              if (a.deletable)
                PencilButton(
                  pullTab: true,
                  primary: false,
                  label: Strings.deleteKept,
                  // Two rows can have the same button: say which mugs.
                  semanticLabel: settingLabel(Strings.deleteKept, _stateOf(a)),
                  onPressed: () => _delete(a),
                ),
            ],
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
              aside.state.ownedCount,
              wanted: aside.state.wishlistIds.length,
            ),
            arrow: true,
            onTap: () => _restore(aside),
          ),
        ],
      ],
    );
  }

  /// What was on the phone and when, and how long it stays or that it may go.
  static String _stateOf(SetAsideCollection a) {
    final owned = a.state.ownedCount;
    final wanted = a.state.wishlistIds.length;
    return a.deletable
        ? Strings.keptPastState(a.at, owned, wanted: wanted)
        : Strings.undoRestoreState(a.at, owned, a.until!, wanted: wanted);
  }
}
