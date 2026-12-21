// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../logic/easter_eggs.dart';
import '../../models/collection_entry.dart';
import '../../strings.dart';
import '../collection_scope.dart';
import '../motion/flipbook_flick.dart';
import '../motion/sticky_note_toast.dart';

/// The last entry a mark action removed, with its "removed" note.
typedef _Removed = ({
  String mugId,
  CollectionEntry entry,
  StickyNoteToastHandle note,
});

final Expando<_Removed> _removed = Expando<_Removed>('removedMark');

/// True, with a note that says why, when the session saves nothing: a mark
/// would only look kept.
bool _locked(BuildContext context, CollectionStore store) {
  if (!store.readOnly) return false;
  _problem(context, Strings.collectionLocked(moveFailed: store.moveFailed));
  return true;
}

void _problem(BuildContext context, String message) => StickyNoteToast.show(
  context,
  message: message,
  tint: StickyTint.heart,
  isError: true,
);

/// Removes the mark and pins a sticky note with an Undo button that puts the
/// entry back exactly as it was (value, copies, date, note, photo).
void removeMark(BuildContext context, String mugId) {
  final store = CollectionScope.storeOf(context);
  if (_locked(context, store)) return;
  final old = store.value.entryOf(mugId);
  if (old == null) return;
  store.unmark(mugId);
  // The same call, before the next frame, so [context] is still mounted.
  final note = StickyNoteToast.show(
    context,
    message: old.mark == Mark.owned
        ? Strings.toastRemovedOwned
        : Strings.toastRemovedWishlist,
    tint: StickyTint.lavender,
    actionLabel: Strings.undo,
    onAction: () => store.restore(mugId, old),
  );
  _removed[store] = (mugId: mugId, entry: old, note: note);
}

/// Sets [mark] on the mug, or removes it if the mug already has that mark, and
/// pins a sticky note. Setting a mark while the mug's "removed" note is still
/// up brings the removed entry back first. Use it in a gesture callback.
void toggleMark(BuildContext context, String mugId, Mark mark) {
  final store = CollectionScope.storeOf(context);
  if (_locked(context, store)) return;
  if (store.value.markOf(mugId) == mark) {
    removeMark(context, mugId);
    return;
  }
  final last = _removed[store];
  if (last != null && last.mugId == mugId && !last.note.isGone) {
    // Does nothing if the mug has a mark again.
    store.restore(mugId, last.entry);
  }
  store.mark(mugId, mark);
  if (store.saveFailed.value) {
    // The mark waits for the next try. Until one works, no note says it is in.
    _problem(context, Strings.saveFailed);
    return;
  }
  switch (mark) {
    case Mark.owned:
      // A round number of owned mugs gets a rubber stamp on the slip, once.
      // Only this mark action can stamp (never an import or a restore), and
      // the highest stamped milestone is kept in the settings.
      final int? due = stampDue(
        store.value.ownedCount,
        store.value.settings.stampedMilestone,
      );
      if (due != null) {
        store.updateSettings((s) => s.copyWith(stampedMilestone: due));
        // The page riffles once as the stamp shows.
        FlipbookFlick.play(context);
      }
      StickyNoteToast.show(
        context,
        message: Strings.toastOwned,
        tint: StickyTint.spruce,
        stamp: due == null ? null : Strings.stampNumber(due),
      );
    case Mark.wishlist:
      StickyNoteToast.show(
        context,
        message: Strings.toastWishlist,
        tint: StickyTint.heart,
      );
  }
}
