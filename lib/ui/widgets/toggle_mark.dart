// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../logic/easter_eggs.dart';
import '../../models/collection_entry.dart';
import '../../models/owned_since.dart';
import '../../strings.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../motion/flipbook_flick.dart';
import '../motion/motion_specs.dart';
import '../motion/sticky_note_toast.dart';
import '../pencil/pencil.dart';

/// The last entry a mark action removed, with its "removed" note.
typedef _Removed = ({
  String mugId,
  CollectionEntry entry,
  StickyNoteToastHandle note,
});

final Expando<_Removed> _removed = Expando<_Removed>('removedMark');

/// True, with a note that says why, when the session saves nothing: a mark
/// would only look kept.
bool refuseIfReadOnly(BuildContext context, CollectionStore store) {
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

/// What the user made on [entry] and would lose with it, a line for each.
List<String> _losses(CollectionEntry entry) => [
  if (entry.note != null) Strings.removeLosesNote,
  if (entry.photo != null) Strings.removeLosesPhoto,
  if (entry.duplicates > 0) Strings.removeLosesCount(1 + entry.duplicates),
  if (entry.value != null) Strings.removeLosesValue,
  if (entry.since.kind != OwnedSinceKind.app) Strings.ownedWhen,
];

/// Whether removing [entry] takes something with it, so it is asked first.
bool removalLoses(CollectionEntry entry) => _losses(entry).isNotEmpty;

/// The question before a removal that loses something: it names what. Only
/// for an [entry] that [removalLoses].
Future<bool> confirmRemoval(BuildContext context, CollectionEntry entry) =>
    showPencilConfirm(
      context,
      title: entry.mark == Mark.owned
          ? Strings.removeAskOwned
          : Strings.removeAskWishlist,
      message: [
        Strings.removeLoses,
        for (final line in _losses(entry)) '• $line',
      ].join('\n'),
      confirmLabel: Strings.photoRemoveConfirm,
      cancelLabel: Strings.photoCancel,
      loses: true,
    );

/// Removes the mark and pins a sticky note with an Undo button that puts the
/// entry back exactly as it was. An entry with something of the user's own on
/// it (note, photo, number, value, date) is asked about first.
void removeMark(BuildContext context, String mugId) {
  final store = CollectionScope.storeOf(context);
  if (refuseIfReadOnly(context, store)) return;
  final entry = store.value.entryOf(mugId);
  if (entry == null) return;
  if (!removalLoses(entry)) return _removeNow(context, store, mugId);
  confirmRemoval(context, entry).then((yes) {
    if (yes && context.mounted) _removeNow(context, store, mugId);
  });
}

void _removeNow(BuildContext context, CollectionStore store, String mugId) {
  final old = store.value.entryOf(mugId);
  if (old == null) return;
  // Before the removal, and until the note is gone: the photo stays.
  final release = store.undoHolds.hold(mugId);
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
    onGone: release,
  );
  _removed[store] = (mugId: mugId, entry: old, note: note);
}

/// The entry that a "removed" note still up could put back on [mugId], or null.
/// The mug page takes the Undo over from the note with it.
CollectionEntry? removedByNote(CollectionStore store, String mugId) {
  final last = _removed[store];
  if (last == null || last.mugId != mugId || last.note.isGone) return null;
  return store.value.entryOf(mugId) == null ? last.entry : null;
}

/// Sets [mark] on the mug, or removes it if the mug already has that mark, and
/// pins a sticky note. Setting a mark while the mug's "removed" note is still
/// up brings the removed entry back first. Moving an owned mug to the wishlist
/// pins a note with Undo. Use it in a gesture callback.
///
/// With [note] false (a page that says the state itself) only a note with
/// something the page does not say is pinned: the rubber stamp of a round
/// number.
///
/// With [undo] the slip has an Undo button that makes the mug what it was
/// before the tap, unless it was changed again since. [message] replaces the
/// slip's own words for a mug put on the shelf.
void toggleMark(
  BuildContext context,
  String mugId,
  Mark mark, {
  bool note = true,
  bool undo = false,
  String? message,
  List<String>? joints,
}) {
  final store = CollectionScope.storeOf(context);
  if (refuseIfReadOnly(context, store)) return;
  if (store.value.markOf(mugId) == mark) {
    removeMark(context, mugId);
    return;
  }
  // Before anything comes back: the Undo of a move to the wishlist is only for
  // a mug that was on the shelf at the tap, not one removed on purpose.
  final before = store.value.entryOf(mugId);
  final wasOwned = before?.mark == Mark.owned;
  final last = _removed[store];
  if (last != null && last.mugId == mugId && !last.note.isGone) {
    // Does nothing if the mug has a mark again.
    store.restore(mugId, last.entry);
    last.note.dismiss();
  }
  store.mark(mugId, mark);
  if (store.saveFailed.value) {
    // The mark waits for the next try. Until one works, no note says it is in.
    _problem(context, Strings.saveFailed);
    return;
  }
  final after = store.value.entryOf(mugId);
  final takeBack = !undo
      ? null
      : () {
          if (!identical(store.value.entryOf(mugId), after)) return;
          store.unmark(mugId);
          if (before != null) store.restore(mugId, before);
        };
  switch (mark) {
    case Mark.owned:
      // A round number of owned mugs gets a rubber stamp on the slip, once.
      // Only this mark action can stamp (never an import or a restore), and
      // the highest stamped milestone is kept in the settings.
      // Counted as My mugs counts (`shownOwnedCount`), without subscribing.
      final mugs = context
          .getInheritedWidgetOfExactType<CatalogScope>()
          ?.notifier
          ?.value
          .catalog
          ?.mugs;
      final int? due = stampDue(
        mugs?.where((m) => store.value.isOwned(m.id)).length ??
            store.value.ownedCount,
        store.value.settings.stampedMilestone,
      );
      if (due != null) {
        store.updateSettings((s) => s.copyWith(stampedMilestone: due));
        // The page riffles once as the stamp shows.
        FlipbookFlick.play(context);
      }
      if (!note && due == null) return;
      StickyNoteToast.show(
        context,
        message: message ?? Strings.toastOwned,
        joints: joints,
        tint: StickyTint.spruce,
        stamp: due == null ? null : Strings.stampNumber(due),
        hold: undo ? MotionSpecs.noteHoldUndo : null,
        actionLabel: undo ? Strings.undo : null,
        onAction: takeBack,
      );
    case Mark.wishlist when wasOwned && note:
      // The entry keeps everything; marking it owned again is the whole Undo.
      StickyNoteToast.show(
        context,
        message: Strings.movedToWishlist,
        tint: StickyTint.lavender,
        actionLabel: Strings.undo,
        onAction: () {
          if (store.value.markOf(mugId) == Mark.wishlist) {
            store.mark(mugId, Mark.owned);
          }
        },
      );
    case Mark.wishlist:
      // On the mug page "I have this mug" takes it back.
      if (!note) return;
      StickyNoteToast.show(
        context,
        message: Strings.toastWishlist,
        tint: StickyTint.heart,
        actionLabel: undo ? Strings.undo : null,
        onAction: takeBack,
      );
  }
}
