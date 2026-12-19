import 'dart:typed_data';

import '../models/collection_entry.dart';
import 'collection_store.dart';
import 'photo_migrator.dart';
import 'photo_store.dart';

/// What [ScanAdder.add] changed, so [ScanAdder.undo] can put it back.
class ScanAdded {
  const ScanAdded({
    required this.mugId,
    required this.before,
    required this.copy,
    this.photoPath,
    this.photoAt,
  });

  final String mugId;

  /// The entry before the add, or null when the mug had no mark. Undo takes
  /// only the mark, the copies and the date from it, never its photo.
  final CollectionEntry? before;

  /// True when the add was one more copy of a mug that was already owned.
  final bool copy;

  /// The path and the save time of the photo this add wrote, or null when it
  /// wrote none (the mug had a photo, or the photo is still being baked).
  /// Undo removes a photo only when the entry still has exactly this one.
  final String? photoPath;
  final int? photoAt;

  /// True when the scan's cut-out was saved as the mug's photo.
  bool get photoSaved => photoPath != null;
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
  Future<ScanAdded> add(String mugId, Uint8List? png) async {
    final before = store.value.entryOf(mugId);
    final copy = before != null && before.mark == Mark.owned;
    if (copy) {
      store.setDuplicates(mugId, before.duplicates + 1);
    } else {
      store.mark(mugId, Mark.owned);
    }
    final saved = png != null && before?.photo == null
        ? await _save(mugId, png)
        : null;
    return ScanAdded(
      mugId: mugId,
      before: before,
      copy: copy,
      photoPath: saved?.$1,
      photoAt: saved?.$2,
    );
  }

  /// Keeps [png] as the photo of the mug [added] (an [add] that had none),
  /// when the mug is still owned and has no photo. Returns [added] with the
  /// photo noted, or [added] itself when nothing was saved. [cancelled] is
  /// asked inside the lock of the mug, just before the file is written: true
  /// (the add was undone meanwhile) writes nothing.
  Future<ScanAdded> attachPhoto(
    ScanAdded added,
    Uint8List png, {
    bool Function()? cancelled,
  }) async {
    if (added.photoSaved || !_canAttach(added.mugId)) return added;
    final saved = await _save(
      added.mugId,
      png,
      allowed: () => !(cancelled?.call() ?? false),
    );
    if (saved == null) return added;
    return ScanAdded(
      mugId: added.mugId,
      before: added.before,
      copy: added.copy,
      photoPath: saved.$1,
      photoAt: saved.$2,
    );
  }

  bool _canAttach(String mugId) {
    final entry = store.value.entryOf(mugId);
    return entry != null && entry.mark == Mark.owned && entry.photo == null;
  }

  /// The file, the entry and the collection on disk, in that order, under the
  /// lock of the mug ([PhotoStore.keep]). The lock-side checks ([allowed] and
  /// "owned, no photo yet") run before the file is written and again when the
  /// entry is changed. Returns the path and save time written, or null when
  /// nothing was kept. A photo that cannot be saved does not stop the add.
  Future<(String, int)?> _save(
    String mugId,
    Uint8List png, {
    bool Function()? allowed,
  }) async {
    final at = DateTime.now().millisecondsSinceEpoch;
    try {
      final path = await photos.keep(
        mugId,
        png,
        current: () => (allowed?.call() ?? true) && _canAttach(mugId),
        record: (path) =>
            _canAttach(mugId) &&
            store.setPhoto(mugId, path, at: at, cutout: true),
        flush: store.flushChecked,
      );
      return path == null ? null : (path, at);
    } catch (_) {
      // The mug is added; only its own picture is missing.
      return null;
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
  /// stays, unless the entry still has exactly the one this add wrote (path
  /// and save time), which is then removed. A photo the mug had before the
  /// add, or got from another add, is never touched, whatever the saved
  /// snapshot says (the migrator may have converted it since). The collection
  /// is saved first, and only when that worked are files deleted, and only
  /// those no entry points at. A failed save leaves the files to the photo
  /// janitor.
  Future<void> undo(ScanAdded added) {
    final m = migrator;
    return m == null ? _undo(added) : m.exclusive(() => _undo(added));
  }

  Future<void> _undo(ScanAdded added) async {
    final id = added.mugId;
    final now = store.value.entryOf(id);
    final before = added.before;
    var removePhoto = false;
    if (now != null) {
      removePhoto = _isOurs(now, added);
      if (before == null) {
        // A mug the add marked. A photo of another origin (never seen: the
        // scan screen is the only writer) keeps the mark rather than lose it.
        if (now.photo == null || removePhoto) store.unmark(id);
      } else {
        var back = now.copyWith(
          mark: before.mark,
          added: before.added,
          duplicates: before.duplicates,
          everOwned: before.everOwned,
        );
        if (removePhoto) back = back.withoutPhoto();
        store.unmark(id);
        store.restore(id, back);
      }
    }
    // Files to clear: the photo this add wrote, or what a bake that was still
    // being saved left behind (only for an add that began without a photo).
    if (!removePhoto && before?.photo != null) return;
    try {
      if (!await store.flushChecked()) return;
      for (final webp in [false, true]) {
        final path = PhotoStore.relativePath(id, webp: webp);
        await photos.deleteAtIf(
          path,
          () => store.value.entryOf(id)?.photo?.toLowerCase() != path,
        );
      }
    } catch (_) {
      // An orphan file costs a little space, nothing else.
    }
  }
}
