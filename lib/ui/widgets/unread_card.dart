// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/backup_status.dart';
import '../../data/collection_store.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../backup_scope.dart';
import '../collection_scope.dart';
import '../pencil/pencil.dart';
import '../screens/settings/backup_actions.dart';
import '../screens/settings/printed_panel.dart';

/// The stores whose "nothing can be saved" card was put away. Only for this
/// run: the next start says it again if it still holds.
final Expando<bool> _hidden = Expando<bool>('unreadCardHidden');

/// The card at the top of My mugs when the saved mugs could not be read. It
/// stays, past restarts too, until they are brought back or it is put away,
/// which deletes nothing. Takes no room otherwise.
class UnreadCard extends StatefulWidget {
  const UnreadCard({super.key, this.stays = false});

  /// No button to put the card away: the page under it needs it.
  final bool stays;

  @override
  State<UnreadCard> createState() => _UnreadCardState();
}

class _UnreadCardState extends State<UnreadCard> {
  SetAsideCollection? _aside;
  Object? _entries;
  bool _working = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A copy brought back, or an Undo, changes what was set aside.
    final entries = CollectionScope.of(context).entries;
    if (!identical(entries, _entries)) {
      _entries = entries;
      _look();
    }
  }

  Future<void> _look() async {
    final store = CollectionScope.storeOf(context);
    if (store.readOnly ||
        !(store.keptBadFile || BackupScope.statusOf(context).unreadNotice)) {
      return;
    }
    // Only the newest: an older one would not be the mugs that were just lost.
    final aside = await store.lastSetAside();
    if (mounted) setState(() => _aside = aside);
  }

  /// The way back: the mugs kept aside when this app can read them, else a
  /// copy the user saved.
  Future<void> _bringBack(SetAsideCollection? aside) async {
    if (_working) return;
    _working = true;
    try {
      // The state's context: the card may be gone when the flow goes on.
      await (aside == null
          ? importBackup(context)
          : askBringBack(context, aside));
    } finally {
      _working = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = CollectionScope.storeOf(context);
    final status = BackupScope.statusOf(context);
    return ListenableBuilder(
      listenable: status,
      builder: (_, _) {
        final locked = store.staysReadOnly;
        if (locked
            ? !widget.stays && (_hidden[store] ?? false)
            : !status.unreadNotice) {
          return const SizedBox.shrink();
        }
        return _card(status, locked: locked);
      },
    );
  }

  Widget _card(BackupStatus status, {required bool locked}) {
    final store = CollectionScope.storeOf(context);
    final ink = context.pencil.colors.noteInk;
    final aside = _aside;
    return Padding(
      key: const ValueKey('unread-card'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.m,
        AppSpacing.s,
        AppSpacing.m,
        0,
      ),
      child: PrintedPanel(
        tint: PencilTint.heart,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.s,
          children: [
            Text(
              locked
                  ? Strings.collectionLocked(moveFailed: store.moveFailed)
                  : Strings.unreadCardBody,
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: ink),
            ),
            // Nothing can be swapped in a session that saves nothing.
            if (!locked)
              PencilButton(
                key: const ValueKey('unread-back'),
                label: aside == null
                    ? Strings.importTitle
                    : Strings.restoreAsideTitle,
                maxLines: 3,
                onPressed: () => _bringBack(aside),
              ),
            if (!widget.stays)
              PencilButton(
                key: const ValueKey('unread-hide'),
                label: Strings.unreadCardHide,
                primary: false,
                index: 1,
                maxLines: 3,
                onPressed: () {
                  if (locked) {
                    setState(() => _hidden[store] = true);
                  } else {
                    status.setUnreadNotice(false);
                  }
                },
              ),
          ],
        ),
      ),
    );
  }
}
