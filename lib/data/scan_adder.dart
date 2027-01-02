import 'dart:typed_data';

import '../models/collection_entry.dart';
import 'collection_store.dart';
import 'photo_migrator.dart';
import 'photo_store.dart';

/// What [ScanAdder.add] changed, so [ScanAdder.undo] can put it back.
class ScanAdded {
  /// Set by [ScanAdder.undo]: a photo still being saved is not attached.
  bool _undone = false;

  /// [CollectionStore.swapCount] at the add: after another one took its place,
  /// neither the photo nor the Undo is about the collection in use.
  int? _swaps;

  ScanAdded({required this.mugId, required this.before, required this.copy});

  final String mugId;

  /// The entry before the add, or null when the mug had no mark. Undo takes
  /// only the mark, the copies and the date from it, never its photo.
  final CollectionEntry? before;

  /// True when the add was one more copy of a mug that was already owned.
  final bool copy;

  String? _photoPath;
  int? _photoAt;

  /// The path and the save time of the photo this add wrote, or null when it
  /// wrote none (the mug had a photo, or the photo is not saved yet). Set
  /// synchronously at the moment the entry gets the photo, so an Undo during
  /// the save sees it. Undo removes a photo only when the entry still has
  /// exactly this one.
  String? get photoPath => _photoPath;
  int? get photoAt => _photoAt;

  /// True when the scan's cut-out was saved as the mug's photo.
  bool get photoSaved => _photoPath != null;

  bool _photoFailed = false;

  /// True when saving the photo ended in an error: it is not kept.
  bool get photoFailed => _photoFailed;
}

/// Adds a scanned mug to the collection: the mark, and the scan's style C
/// cut-out as the user's own photo. All the catalog data (name, year, series,
/// value range) stays in the catalog entry the mug id points to, so nothing
/// else is copied.
class ScanAdder {
  ScanAdder({required this.store, required this.photos, this.migrator});

  final CollectionStore store;
  final PhotoStore photos;

  /// Undo runs inside its [PhotoMigrator.exclusive] turn, so a conversion or a
  /// backup import never works on the collection between its steps.
  final PhotoMigrator? migrator;

  /// True when the mug is already owned (a scan then asks before it adds one
  /// more copy).
  bool owns(String mugId) => store.value.isOwned(mugId);

  /// True when [mugId] is owned and already has the most copies the app counts
  /// ([CollectionEntry.maxDuplicates] extra ones): one more cannot be added.
  bool atCopyLimit(String mugId) {
    final entry = store.value.entryOf(mugId);
    return entry != null &&
        entry.mark == Mark.owned &&
        entry.duplicates >= CollectionEntry.maxDuplicates;
  }

  /// Marks [mugId] as owned and keeps [png] as its photo (none when [png] is
  /// null: [attachPhoto] adds it later). A wishlist mug moves to owned. An owned
  /// mug gets one more copy ([CollectionEntry.duplicates]); the caller asks
  /// first. A mug that already has a photo keeps it: a scan never replaces the
  /// user's own picture. A photo that cannot be saved does not stop the add.
  /// [cutout] false: [png] is the photo as it is (a square), not a cut-out.
  /// [broughtBack] true: the entry was put back for this add, just before it,
  /// from a removal still on offer. It is no new copy, and [undo] leaves the
  /// mug with that entry.
  Future<ScanAdded> add(
    String mugId,
    Uint8List? png, {
    bool cutout = true,
    bool broughtBack = false,
  }) async {
    final before = store.value.entryOf(mugId);
    final copy = !broughtBack && before != null && before.mark == Mark.owned;
    if (copy) {
      store.setDuplicates(mugId, before.duplicates + 1);
    } else {
      store.mark(mugId, Mark.owned);
    }
    final added = ScanAdded(mugId: mugId, before: before, copy: copy)
      .._swaps = store.swapCount;
    if (png != null && before?.photo == null) {
      await _save(added, png, cutout: cutout);
    }
    return added;
  }

  /// Keeps [png] as the photo of the mug [added] (an [add] that had none),
  /// when the mug is still owned and has no photo. Returns [added], which
  /// notes the photo ([ScanAdded.photoSaved]) when one was saved. [cancelled]
  /// is asked inside the lock of the mug, just before the file is written:
  /// true (the add was undone meanwhile) writes nothing. A save that ended in
  /// an error is noted too ([ScanAdded.photoFailed]).
  Future<ScanAdded> attachPhoto(
    ScanAdded added,
    Uint8List png, {
    bool Function()? cancelled,
    bool cutout = true,
  }) async {
    if (added.photoSaved || !_canAttach(added)) return added;
    await _save(
      added,
      png,
      cutout: cutout,
      allowed: () => !(cancelled?.call() ?? false),
    );
    return added;
  }

  bool _swapped(ScanAdded added) =>
      added._swaps != null && added._swaps != store.swapCount;

  bool _canAttach(ScanAdded added) {
    final entry = store.value.entryOf(added.mugId);
    return !store.readOnly &&
        !_swapped(added) &&
        entry != null &&
        entry.mark == Mark.owned &&
        entry.photo == null;
  }

  /// The file, the entry and the collection on disk, in that order, under the
  /// lock of the mug ([PhotoStore.keep]). The lock-side checks ([allowed] and
  /// "owned, no photo yet") run before the file is written and again when the
  /// entry is changed. The moment the entry gets the photo, its path and save
  /// time are noted on [added], with no await in between, so an Undo that
  /// lands while the collection is being saved knows the photo is this add's.
  /// A photo that cannot be saved does not stop the add.
  Future<void> _save(
    ScanAdded added,
    Uint8List png, {
    required bool cutout,
    bool Function()? allowed,
  }) async {
    final mugId = added.mugId;
    final at = DateTime.now().millisecondsSinceEpoch;
    try {
      await photos.keep(
        mugId,
        png,
        current: () =>
            !added._undone && (allowed?.call() ?? true) && _canAttach(added),
        record: (path) {
          // Undone while the file was written: nothing is attached, and the
          // store removes the file no entry points at.
          if (added._undone ||
              !(allowed?.call() ?? true) ||
              !_canAttach(added) ||
              !store.setPhoto(mugId, path, at: at, cutout: cutout)) {
            return false;
          }
          added._photoPath = path;
          added._photoAt = at;
          return true;
        },
        flush: store.flushChecked,
      );
    } catch (_) {
      // The mug is added; only its own picture is missing. The entry may have
      // it all the same, when the error came after it was recorded.
      added._photoFailed = !added.photoSaved;
    }
  }

  /// True when the entry's photo is the one [added] wrote. A conversion to
  /// WebP changes the path but not the save time, so the other format of the
  /// path counts too.
  bool _isOurs(CollectionEntry entry, ScanAdded added) {
    final path = added.photoPath;
    final photo = entry.photo;
    if (path == null || photo == null || entry.photoAt != added.photoAt) {
      return false;
    }
    return photo == path || photo == PhotoStore.otherFormat(path);
  }

  /// Takes back what [added] did and nothing else, on the entry as it is now:
  /// the mark, the copies and the date go back to what they were; the photo
  /// stays, unless the entry has exactly the one this add wrote (path and save
  /// time), which is then removed. A photo the mug had before the add, or got
  /// from another add, is never touched, whatever the saved snapshot says (the
  /// migrator may have converted it since).
  ///
  /// The change to the collection happens at once, before the call returns, so
  /// a scan of the same mug right after sees the undone state. The checked
  /// save and the deletes then run inside the migrator's exclusive turn: files
  /// go only when that save worked, and only those no entry points at. A
  /// failed save leaves the files to the photo janitor.
  Future<void> undo(ScanAdded added) {
    added._undone = true;
    if (_swapped(added) || !_revert(added)) return Future.value();
    final m = migrator;
    return m == null ? _clean(added) : m.exclusive(() => _clean(added));
  }

  /// Puts the entry back (see [undo]). True when files may need clearing: the
  /// add wrote the photo, or began without one (a bake that was still being
  /// saved may have left a file).
  bool _revert(ScanAdded added) {
    final id = added.mugId;
    final now = store.value.entryOf(id);
    final before = added.before;
    var ours = false;
    if (now != null) {
      ours = _isOurs(now, added);
      if (before == null) {
        // A mug the add marked. A photo that is not this add's keeps the mark
        // rather than be lost.
        if (now.photo == null || ours) store.unmark(id);
      } else {
        var back = now.copyWith(
          mark: before.mark,
          added: before.added,
          duplicates: before.duplicates,
          everOwned: before.everOwned,
        );
        if (ours) back = back.withoutPhoto();
        store.unmark(id);
        store.restore(id, back);
      }
    }
    return ours || before?.photo == null;
  }

  Future<void> _clean(ScanAdded added) async {
    final id = added.mugId;
    try {
      if (!await store.flushChecked()) return;
      for (final webp in [false, true]) {
        final path = PhotoStore.relativePath(id, webp: webp);
        await photos.deleteAtIf(
          path,
          () =>
              !store.readOnly &&
              !_swapped(added) &&
              !store.undoHolds.holds(id) &&
              store.value.entryOf(id)?.photo?.toLowerCase() != path,
        );
      }
    } catch (_) {
      // An orphan file costs a little space, nothing else.
    }
  }
}
