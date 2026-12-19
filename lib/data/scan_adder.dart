import 'dart:typed_data';

import '../models/collection_entry.dart';
import 'collection_store.dart';
import 'photo_store.dart';

/// What [ScanAdder.add] changed, so [ScanAdder.undo] can put it back.
class ScanAdded {
  const ScanAdded({
    required this.mugId,
    required this.before,
    required this.photoSaved,
    required this.copy,
  });

  final String mugId;

  /// The entry before the add, or null when the mug had no mark.
  final CollectionEntry? before;

  /// True when the scan's cut-out was saved as the mug's photo.
  final bool photoSaved;

  /// True when the add was one more copy of a mug that was already owned.
  final bool copy;
}

/// Adds a scanned mug to the collection: the mark, and the scan's style C
/// cut-out as the user's own photo. All the catalog data (name, year, series,
/// value range) stays in the catalog entry the mug id points to, so nothing
/// else is copied.
class ScanAdder {
  ScanAdder({required this.store, required this.photos});

  final CollectionStore store;
  final PhotoStore photos;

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
    final saved =
        png != null && before?.photo == null && await _save(mugId, png);
    return ScanAdded(
      mugId: mugId,
      before: before,
      photoSaved: saved,
      copy: copy,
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
    if (!await _save(
      added.mugId,
      png,
      allowed: () => !(cancelled?.call() ?? false) && _canAttach(added.mugId),
    )) {
      return added;
    }
    return ScanAdded(
      mugId: added.mugId,
      before: added.before,
      photoSaved: true,
      copy: added.copy,
    );
  }

  bool _canAttach(String mugId) {
    final entry = store.value.entryOf(mugId);
    return entry != null && entry.mark == Mark.owned && entry.photo == null;
  }

  /// The file, the entry and the collection on disk, in that order, under the
  /// lock of the mug ([PhotoStore.keep]). A photo that cannot be saved does
  /// not stop the add.
  Future<bool> _save(
    String mugId,
    Uint8List png, {
    bool Function()? allowed,
  }) async {
    try {
      final path = await photos.keep(
        mugId,
        png,
        current: allowed ?? () => _canAttach(mugId),
        record: (path) => store.setPhoto(
          mugId,
          path,
          at: DateTime.now().millisecondsSinceEpoch,
          cutout: true,
        ),
        flush: store.flushChecked,
      );
      return path != null;
    } catch (_) {
      // The mug is added; only its own picture is missing.
      return false;
    }
  }

  /// Puts the collection back as it was before [added], saves it, and only
  /// then deletes the photo file the add made (and a file a bake that was still
  /// running may have left): never before the saved collection stops pointing
  /// at it, and never when an entry points at it again. A failed save leaves
  /// the file to the photo janitor.
  Future<void> undo(ScanAdded added) async {
    final id = added.mugId;
    store.unmark(id);
    final before = added.before;
    if (before != null) store.restore(id, before);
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
