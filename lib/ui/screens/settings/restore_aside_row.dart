// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/collection_store.dart';
import '../../../strings.dart';
import '../../backup_scope.dart';
import '../../collection_scope.dart';
import '../../motion/sticky_note_toast.dart';
import '../../pencil/pencil.dart';
import 'note_row.dart';
import 'printed_panel.dart';
import 'setting_text.dart';

/// Shows [child], and below it, only when the phone holds a collection that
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
  CollectionStore? _store;
  bool _working = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = CollectionScope.storeOf(context);
    if (!identical(store, _store)) {
      _store = store;
      _look();
    }
  }

  Future<void> _look() async {
    final store = _store;
    if (store == null) return;
    final aside = await store.newestSetAside();
    if (mounted) setState(() => _aside = aside);
  }

  Future<void> _restore() async {
    final aside = _aside;
    if (aside == null || _working) return;
    final mugs = aside.state.entries.length;
    final ok = await showPencilConfirm(
      context,
      title: Strings.restoreAsideTitle,
      message: Strings.restoreAsideBody(mugs),
      confirmLabel: Strings.importReplace,
      cancelLabel: Strings.importCancel,
    );
    if (!ok || !mounted) return;
    final store = CollectionScope.storeOf(context);
    _working = true;
    try {
      await BackupScope.of(context).restoreSetAside(aside);
      if (mounted) {
        StickyNoteToast.show(context, message: Strings.restoreAsideDone);
      }
    } catch (_) {
      if (mounted) {
        StickyNoteToast.show(
          context,
          // Broken off half way: the next start finishes it.
          message: store.readOnly
              ? Strings.collectionLocked(moveFailed: store.moveFailed)
              : Strings.restoreAsideFailed,
          tint: StickyTint.heart,
          isError: true,
        );
      }
    } finally {
      _working = false;
    }
    await _look();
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
    if (aside == null && notice == null) return widget.child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.child,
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
            onTap: _restore,
          ),
        ],
      ],
    );
  }
}
