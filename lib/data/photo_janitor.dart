import 'dart:async';

import 'package:flutter/foundation.dart';

import 'collection_store.dart';
import 'photo_store.dart';

/// Deletes the photo file of a mug whose mark was removed, so no orphan stays
/// in `<documents>/photos/`.
///
/// The delete waits [grace], so the Undo on the "removed" note can still put
/// the entry back with its photo. When the grace ends, the file is deleted only
/// if its mug has not come back and no entry points to it. A mug is scheduled
/// once. The wait is keyed by mug id, because a photo path is always
/// `photos/<mug id>.png` or `.webp`: a mug that is marked again (undo, import,
/// or a new mark with a retake) owns that path again, so its wait is cancelled even
/// before an entry holds the path. Removing only the photo of a mug that keeps
/// its mark is not handled here: that action deletes its own file.
class PhotoJanitor {
  PhotoJanitor({
    required this.collection,
    required this.photos,
    this.grace = defaultGrace,
  });

  /// The Undo note stays `MotionSpecs.noteHoldUndo` (4 s) after its flip-in,
  /// which needs frames. If the app is in the background, the note may not
  /// have started its hold when this wall-clock wait ends, so the default is
  /// far longer than the note.
  static const Duration defaultGrace = Duration(seconds: 30);

  final CollectionStore collection;
  final PhotoStore photos;

  /// How long after the removal the file is deleted. Longer than the Undo note.
  final Duration grace;

  /// Mug id to its waiting delete.
  final Map<String, _Waiting> _waiting = {};
  CollectionState _last = const CollectionState();
  bool _started = false;

  /// The mug ids with a delete waiting.
  @visibleForTesting
  Set<String> get pendingMugs => _waiting.keys.toSet();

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
    for (final w in _waiting.values) {
      w.timer.cancel();
    }
    _waiting.clear();
  }

  void _changed() {
    final now = collection.value;
    final before = _last;
    _last = now;
    if (identical(before.entries, now.entries)) return;
    // A restored collection: the mugs that leave are kept aside with their
    // photos, which must stay.
    if (collection.keepingFiles) return;
    final kept = _paths(now);
    // The mug is back (undo, import, a new mark), or an entry holds its path.
    _waiting.removeWhere((mugId, w) {
      final back = now.entries.containsKey(mugId) || kept.contains(w.key);
      if (back) w.timer.cancel();
      return back;
    });
    for (final e in before.entries.entries) {
      final path = e.value.photo;
      final mugId = e.key;
      if (path == null || now.entries.containsKey(mugId)) continue;
      if (!PhotoStore.isCanonicalPath(path) || _waiting.containsKey(mugId)) {
        continue;
      }
      if (kept.contains(path.toLowerCase())) continue;
      _waiting[mugId] = _Waiting(
        path.toLowerCase(),
        Timer(grace, () => _delete(mugId, path)),
      );
    }
  }

  /// The lowercased photo paths in use: a file system that ignores case treats
  /// `photos/Alpha.png` and `photos/alpha.png` as one file.
  Set<String> _paths(CollectionState state) => {
    for (final e in state.entries.values)
      if (e.photo != null) e.photo!.toLowerCase(),
  };

  Future<void> _delete(String mugId, String path) async {
    _waiting.remove(mugId);
    final now = collection.value;
    if (now.entries.containsKey(mugId)) return;
    if (_paths(now).contains(path.toLowerCase())) return;
    try {
      // Both formats: a leftover of the other one would stay for ever. Each
      // delete asks again, inside the lock of the mug, whether the mug is
      // still absent: an import may have brought it back with either format.
      bool absent(String p) =>
          !collection.value.entries.containsKey(mugId) &&
          !_paths(collection.value).contains(p.toLowerCase());
      await photos.deleteAtIf(path, () => absent(path));
      final other = PhotoStore.otherFormat(path);
      if (other != null) await photos.deleteAtIf(other, () => absent(other));
    } catch (_) {
      // Best effort: an orphan file costs a little space, nothing else.
    }
  }
}

class _Waiting {
  const _Waiting(this.key, this.timer);

  /// The lowercased path, for the "still in use" check.
  final String key;
  final Timer timer;
}
