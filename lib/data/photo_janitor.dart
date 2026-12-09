import 'dart:async';

import 'collection_store.dart';
import 'photo_store.dart';

/// Deletes the photo file of a mug whose mark was removed, so no orphan stays
/// in `<documents>/photos/`.
///
/// The delete waits [grace], so the Undo on the "removed" note can still put
/// the entry back with its photo. When the grace ends, the file is deleted only
/// if no entry points to it any more. A path is scheduled once, and a new photo
/// at the same path (or an undo) cancels the wait. Removing only the photo of a
/// mug that keeps its mark is not handled here: that action deletes its own
/// file.
class PhotoJanitor {
  PhotoJanitor({
    required this.collection,
    required this.photos,
    this.grace = const Duration(seconds: 6),
  });

  final CollectionStore collection;
  final PhotoStore photos;

  /// How long after the removal the file is deleted. Longer than the Undo note.
  final Duration grace;

  final Map<String, Timer> _waiting = {};
  CollectionState _last = const CollectionState();
  bool _started = false;

  /// Starts watching the collection. Call once, after the collection is loaded.
  void start() {
    if (_started) return;
    _started = true;
    _last = collection.value;
    collection.addListener(_changed);
  }

  /// Stops watching and cancels the waiting deletes.
  void dispose() {
    if (!_started) return;
    _started = false;
    collection.removeListener(_changed);
    for (final timer in _waiting.values) {
      timer.cancel();
    }
    _waiting.clear();
  }

  void _changed() {
    final now = collection.value;
    final before = _last;
    _last = now;
    final kept = _paths(now);
    // A path that is in use again (undo, or a new photo) must not be deleted.
    for (final path in kept) {
      _waiting.remove(path)?.cancel();
    }
    for (final e in before.entries.entries) {
      final path = e.value.photo;
      if (path == null || now.entries.containsKey(e.key)) continue;
      if (kept.contains(path) || _waiting.containsKey(path)) continue;
      _waiting[path] = Timer(grace, () => _delete(path));
    }
  }

  Set<String> _paths(CollectionState state) => {
    for (final e in state.entries.values)
      if (e.photo != null) e.photo!,
  };

  Future<void> _delete(String path) async {
    _waiting.remove(path);
    if (_paths(collection.value).contains(path)) return;
    try {
      await photos.deleteAt(path);
    } catch (_) {
      // Best effort: an orphan file costs a little space, nothing else.
    }
  }
}
