// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/collection_store.dart';
import '../../../strings.dart';
import '../../backup_scope.dart';
import '../../motion/sticky_note_toast.dart';
import '../../pencil/pencil.dart';

/// Asks, then deletes the kept collection [aside] for good. True when it is
/// gone. While a copy is saved or mugs are swapped it says so and does nothing,
/// before the question and again after the answer.
Future<bool> askDeleteKept(
  BuildContext context,
  SetAsideCollection aside,
) async {
  if (_cannotDelete(context)) return false;
  Future<Object?>? closed;
  final ok = await showPencilDialog<bool>(
    context,
    builder: (context) {
      closed = ModalRoute.of(context)?.completed;
      return PencilNoteDialog(
        title: Strings.deleteKeptTitle,
        content: Text(
          Strings.deleteKeptBody(
            aside.at,
            aside.state.ownedCount,
            wanted: aside.state.wishlistIds.length,
          ),
        ),
        actions: [
          PencilButton(
            pullTab: true,
            label: Strings.deleteKept,
            primary: false,
            index: 1,
            onPressed: () => _answer(context, true),
          ),
          // The safe answer is the coloured one, as a tap outside and Back are.
          PencilButton(
            pullTab: true,
            label: Strings.importKeep,
            onPressed: () => _answer(context, false),
          ),
        ],
      );
    },
  );
  // A row that goes while the note still folds away can break what a screen
  // reader is told (a null error in the semantics of Flutter).
  await closed;
  if (ok != true || !context.mounted || _cannotDelete(context)) return false;
  final service = BackupScope.of(context);
  try {
    await service.deleteKept(aside);
  } catch (e) {
    if (context.mounted) _say(context, Strings.deleteKeptFailed, error: true);
    return false;
  }
  if (context.mounted) _say(context, Strings.deleteKeptDone);
  return true;
}

/// Closes the question once: a second tap must not close the page under it.
void _answer(BuildContext context, bool delete) {
  if (ModalRoute.of(context)?.isCurrent ?? false) {
    Navigator.of(context).pop(delete);
  }
}

bool _cannotDelete(BuildContext context) {
  final service = BackupScope.of(context);
  final store = service.store;
  if (BackupScope.autoCopyOf(context).running) {
    _say(context, Strings.copyBusy);
  } else if (service.busy) {
    // Before the next one: a swap locks the store while it runs.
    _say(context, Strings.mugsBusy);
  } else if (store.readOnly) {
    _say(
      context,
      Strings.collectionLocked(moveFailed: store.moveFailed),
      error: true,
    );
  } else {
    return false;
  }
  return true;
}

void _say(BuildContext context, String message, {bool error = false}) =>
    StickyNoteToast.show(
      context,
      message: message,
      tint: error ? StickyTint.heart : StickyTint.lamp,
      isError: error,
    );
