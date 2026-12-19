import 'dart:async';
import 'dart:typed_data';

import 'collection_store.dart';
import 'photo_encoder.dart';
import 'photo_store.dart';

/// Converts the PNG photos of the collection to lossy WebP once, in the
/// background after start-up (about 215 KB down to about 20 KB each).
///
/// One photo at a time, and each step is safe to stop at: the WebP is written
/// next to the PNG (atomic rename) and must decode; only then does the entry
/// move to it, and only then is the PNG deleted. A photo the user retook
/// meanwhile is left alone. Without an encoder (iOS for now) nothing runs and every PNG stays. The next start tries again for what is
/// left.
class PhotoMigrator {
  PhotoMigrator({
    required this.collection,
    required this.photos,
    this.decodes = decodesAsImage,
  });

  final CollectionStore collection;
  final PhotoStore photos;

  /// Whether bytes are a picture the engine can decode.
  final Future<bool> Function(Uint8List bytes) decodes;

  bool _running = false;

  /// Converts what is left. Returns how many photos moved to WebP. Never
  /// throws; a second call while one runs returns 0.
  Future<int> run() async {
    if (_running || photos.encoder == null) return 0;
    _running = true;
    var moved = 0;
    try {
      final todo = [
        for (final e in collection.value.entries.entries)
          if (e.value.photo != null && e.value.photo!.endsWith('.png'))
            (e.key, e.value.photo!),
      ];
      for (final (mugId, from) in todo) {
        try {
          final to = await photos.convertToWebp(from, decodes);
          if (to == null) continue; // kept as PNG: tried again next start
          if (collection.movePhoto(mugId, from, to)) {
            moved++;
            await photos.deleteAt(from);
          } else if (collection.value.entries[mugId]?.photo != to) {
            // The photo changed under us (a retake, a removal): the WebP is
            // not wanted. A retake that saved the same path is kept.
            await photos.deleteAt(to);
          }
        } catch (_) {
          // Best effort: the PNG is still there and the entry still points at it.
        }
        // Let the UI have a frame between photos.
        await Future<void>.delayed(Duration.zero);
      }
    } finally {
      _running = false;
    }
    return moved;
  }
}
