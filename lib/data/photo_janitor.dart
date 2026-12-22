import 'dart:async';

import 'package:flutter/foundation.dart';

import 'collection_store.dart';
import 'photo_store.dart';

/// Deletes the photo file of a mug whose mark was removed, so no orphan stays
/// in `<documents>/photos/`.
///
/// The delete waits [grace], and longer while an Undo for the mug is on offer
/// ([CollectionStore.undoHolds]), so Undo can still put the entry back with its
/// photo. When both are over, the file is deleted only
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

  /// The shortest wait. An Undo that lasts longer holds the file itself; this
  /// stays far longer than the Undo note (`MotionSpecs.noteHoldUndo`, 10 s) as
  /// a second safety.
  static const Duration defaultGrace = Duration(seconds: 45);

  final CollectionStore collection;
  final PhotoStore photos;

  /// The least time after the removal before the file is deleted.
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
    collection.undoHolds.addListener(_released);
  }

  /// Stops watching and cancels the waiting deletes.
  void dispose() {
    if (!_started) return;
    _started = false;
    collection.removeListener(_changed);
    collection.undoHolds.removeListener(_released);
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
    final kept = _paths(now);
    // The mug is back (undo, import, a new mark), or an entry holds its path.
    _waiting.removeWhere((mugId, w) {
      final back = _has(now, mugId) || kept.contains(w.key);
      if (back) w.timer.cancel();
      return back;
    });
    for (final e in before.entries.entries) {
      final path = e.value.photo;
      final mugId = e.key;
      if (path == null || _has(now, mugId)) continue;
      if (!PhotoStore.isCanonicalPath(path) || _waiting.containsKey(mugId)) {
        continue;
      }
      if (kept.contains(path.toLowerCase())) continue;
      _waiting[mugId] = _Waiting(
        path,
        Timer(grace, () => _delete(mugId, path)),
      );
    }
  }

  /// An Undo ended: deletes what had already waited its [grace].
  void _released() {
    for (final e in _waiting.entries.toList()) {
      if (!e.value.timer.isActive) _delete(e.key, e.value.path);
    }
  }

  /// Whether [mugId] is in the collection, also as an entry of a newer app that
  /// this one cannot read: its photo must be there when that app comes back.
  static bool _has(CollectionState state, String mugId) =>
      state.entries.containsKey(mugId) || state.unknown.containsKey(mugId);

  /// The lowercased photo paths in use: a file system that ignores case treats
  /// `photos/Alpha.png` and `photos/alpha.png` as one file.
  Set<String> _paths(CollectionState state) => {
    for (final e in state.entries.values)
      if (e.photo != null) e.photo!.toLowerCase(),
  };

  Future<void> _delete(String mugId, String path) async {
    // Still on offer: it stays in the list, and [_released] comes back to it.
    if (collection.undoHolds.holds(mugId)) return;
    _waiting.remove(mugId);
    // A restore is swapping the files, or broke off: `photos/` may be the other
    // collection's by now.
    if (collection.readOnly) return;
    final now = collection.value;
    if (_has(now, mugId)) return;
    // The collection on disk still has the mug: after a restart it is back,
    // and must find its photo.
    if (collection.saveFailed.value) return;
    if (_paths(now).contains(path.toLowerCase())) return;
    try {
      // Both formats: a leftover of the other one would stay for ever. Each
      // delete asks again, inside the lock of the mug, whether the mug is
      // still absent: an import may have brought it back with either format.
      bool absent(String p) =>
          !collection.undoHolds.holds(mugId) &&
          !collection.readOnly &&
          !_has(collection.value, mugId) &&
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
  _Waiting(this.path, this.timer) : key = path.toLowerCase();

  /// The path as the removed entry had it.
  final String path;

  /// The lowercased path, for the "still in use" check.
  final String key;
  final Timer timer;
}
