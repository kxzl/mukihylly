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

/// One change that the Undo slip of lists and menus can take back.
typedef _Change = ({
  String mugId,
  // What a removal took away, or null for another change.
  CollectionEntry? removed,
  // A mug put on the shelf or the wishlist: only the newest is on offer.
  bool add,
  // What the slip says when this is its only change.
  String message,
  List<String>? joints,
  StickyTint tint,
  VoidCallback undo,
  // Lets go of the photo ([CollectionStore.undoHolds]).
  VoidCallback release,
});

/// The Undo slip and what its one button takes back, oldest first.
class _Offer {
  _Offer(this.changes, this.swaps);

  final List<_Change> changes;

  /// [CollectionStore.swapCount] when the slip was pinned: once another
  /// collection has taken its place, these changes are not for it.
  final int swaps;
  late final StickyNoteToastHandle note;
}

final Expando<_Offer> _offers = Expando<_Offer>('undoOffer');

/// The changes whose slip is still up.
List<_Change> _offered(CollectionStore store) {
  final offer = _offers[store];
  return offer == null || offer.note.isGone || offer.swaps != store.swapCount
      ? []
      : [...offer.changes];
}

/// What is left of [changes] when [mugId] changes again: one change per mug,
/// the newest.
List<_Change> _without(List<_Change> changes, String mugId) {
  for (final c in changes) {
    if (c.mugId == mugId) c.release();
  }
  return [...changes.where((c) => c.mugId != mugId)];
}

/// Pins the one Undo slip for [changes]. A slip already up is replaced by one
/// that still offers all it did, so no Undo is lost and no slips pile up.
void _offer(
  BuildContext context,
  CollectionStore store,
  List<_Change> changes, {
  String? stamp,
}) {
  // What the slip before offered and this one does not is let go of.
  for (final c in _offers[store]?.changes ?? const <_Change>[]) {
    if (!changes.contains(c)) c.release();
  }
  // Taken out first: the slip replaced below must not let go of its changes.
  _offers[store] = null;
  final offer = _Offer(changes, store.swapCount);
  final one = changes.length == 1 ? changes.single : null;
  offer.note = StickyNoteToast.show(
    context,
    message: one?.message ?? Strings.undoChanges(changes.length),
    joints: one?.joints,
    tint: one?.tint ?? StickyTint.lavender,
    stamp: stamp,
    hold: MotionSpecs.noteHoldUndo,
    actionLabel: Strings.undo,
    keep: true,
    onAction: () {
      // Newest first, so each finds its mug as it left it.
      for (final c in offer.changes.reversed) {
        if (offer.swaps == store.swapCount) c.undo();
        c.release();
      }
      offer.changes.clear();
    },
    onGone: () {
      if (!identical(_offers[store], offer)) return;
      _offers[store] = null;
      for (final c in offer.changes) {
        c.release();
      }
    },
  );
  _offers[store] = offer;
}

/// True, with a note that says why, when the session saves nothing: a mark
/// would only look kept. While the mugs are swapped it says to wait.
bool refuseIfReadOnly(BuildContext context, CollectionStore store) {
  if (!store.readOnly) return false;
  if (store.swapping) {
    StickyNoteToast.show(context, message: Strings.mugsBusy);
  } else {
    _problem(
      context,
      Strings.collectionLocked(moveFailed: store.moveFailed),
      about: SlipTopic.restore,
    );
  }
  return true;
}

void _problem(
  BuildContext context,
  String message, {
  required SlipTopic about,
}) => StickyNoteToast.show(
  context,
  message: message,
  tint: StickyTint.heart,
  isError: true,
  about: about,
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
  // Before the removal, and until the slip is gone: the photo stays.
  final release = store.undoHolds.hold(mugId);
  final offered = _without(_offered(store), mugId);
  store.unmark(mugId);
  // The same call, before the next frame, so [context] is still mounted.
  _offer(context, store, [
    ...offered,
    (
      mugId: mugId,
      removed: old,
      add: false,
      message: old.mark == Mark.owned
          ? Strings.toastRemovedOwned
          : Strings.toastRemovedWishlist,
      joints: null,
      tint: StickyTint.lavender,
      undo: () => store.restore(mugId, old),
      release: release,
    ),
  ]);
}

/// The entry that a "removed" note still up could put back on [mugId], or null.
/// The mug page takes the Undo over from the note with it.
CollectionEntry? removedByNote(CollectionStore store, String mugId) {
  if (store.value.entryOf(mugId) != null) return null;
  return _offered(store).where((c) => c.mugId == mugId).firstOrNull?.removed;
}

/// [mugId] is marked again while the slip has a change for it: what a removal
/// took comes back, and that change is over. The others stay on offer. Returns
/// the entry the removal took, or null.
CollectionEntry? _endOffer(
  BuildContext context,
  CollectionStore store,
  String mugId,
) {
  final offered = _offered(store);
  final mine = offered.where((c) => c.mugId == mugId).firstOrNull;
  if (mine == null) return null;
  // Does nothing if the mug has a mark again.
  final removed = mine.removed;
  if (removed != null) store.restore(mugId, removed);
  final others = _without(offered, mugId);
  if (others.isEmpty) {
    final offer = _offers[store]!;
    offer.changes.clear();
    offer.note.dismiss();
  } else {
    _offer(context, store, others);
  }
  return removed;
}

/// For an add that does not go through [toggleMark] (a scan): brings back the
/// entry a "removed" note still up could put back on [mugId]. True when it did.
bool bringBackRemoved(
  BuildContext context,
  CollectionStore store,
  String mugId,
) =>
    removedByNote(store, mugId) != null &&
    _endOffer(context, store, mugId) != null;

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
  final removed = _endOffer(context, store, mugId);
  store.mark(mugId, mark);
  if (store.saveFailed.value) {
    // The mark waits for the next try. Until one works, no note says it is in.
    _problem(context, Strings.saveFailed, about: SlipTopic.save);
    return;
  }
  final after = store.value.entryOf(mugId);
  final takeBack = !undo
      ? null
      : () {
          if (!identical(store.value.entryOf(mugId), after)) return;
          store.unmark(mugId);
          // A mug marked again while its removal was on offer gets that
          // entry back: taking the add back must not lose note or photo.
          final back = before ?? removed;
          if (back != null) store.restore(mugId, back);
        };
  // While an Undo is on offer, a slip that only confirms is printed under it
  // ([StickyNoteToast.show]), so it has to name its mug.
  final under = takeBack == null && StickyNoteToast.isKeeping(context)
      ? CatalogScope.of(context).catalog?.mugs
            .where((m) => m.id == mugId)
            .firstOrNull
            ?.localName
      : null;
  void offer(
    String text,
    StickyTint tint,
    VoidCallback back, {
    bool add = true,
    List<String>? joints,
    String? stamp,
  }) => _offer(context, store, [
    // A new add takes the place of the one before it, so filling in a series
    // never piles up into one Undo. Removals and moves stay.
    ..._without(_offered(store), mugId).where((c) => !(add && c.add)),
    (
      mugId: mugId,
      removed: null,
      add: add,
      message: text,
      joints: joints,
      tint: tint,
      undo: back,
      release: () {},
    ),
  ], stamp: stamp);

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
      final text = under != null
          ? Strings.toastOwnedName(under)
          : message ?? Strings.toastOwned;
      final stamp = due == null ? null : Strings.stampNumber(due);
      if (takeBack != null) {
        offer(text, StickyTint.spruce, takeBack, joints: joints, stamp: stamp);
        return;
      }
      StickyNoteToast.show(
        context,
        message: text,
        joints: joints,
        tint: StickyTint.spruce,
        stamp: stamp,
      );
    case Mark.wishlist when wasOwned && note:
      // The entry keeps everything; marking it owned again is the whole Undo.
      offer(Strings.movedToWishlist, StickyTint.lavender, () {
        if (store.value.markOf(mugId) == Mark.wishlist) {
          store.mark(mugId, Mark.owned);
        }
      }, add: false);
    case Mark.wishlist:
      // On the mug page "I have this mug" takes it back.
      if (!note) return;
      if (takeBack != null) {
        offer(Strings.toastWishlist, StickyTint.heart, takeBack);
        return;
      }
      StickyNoteToast.show(
        context,
        message: under != null
            ? Strings.toastWishlistName(under)
            : Strings.toastWishlist,
        tint: StickyTint.heart,
      );
  }
}
