import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import 'photo_encoder.dart';

/// The user's own photos of their mugs: one file per mug, at
/// `<documents>/photos/<mug id>.webp` (lossy WebP with alpha, about 20 KB), or
/// `.png` (about 215 KB) for photos saved before WebP and where the phone
/// cannot encode it. The collection entry holds that relative path
/// (`CollectionEntry.photo`); the backup copies the folder.
///
/// These photos cannot be taken again, so no code path may lose one: a file is
/// deleted only after the collection that no longer needs it is on disk, and
/// all work on the files of one mug goes through [locked], one at a time.
class PhotoStore {
  /// [documents] is the app documents folder. With an [encoder], new photos
  /// are saved as WebP; without one, or when it declines or its result fails
  /// [verify], as PNG.
  const PhotoStore(
    this.documents, {
    this.encoder,
    this.verify = decodesAsImage,
  });

  final Directory documents;
  final PhotoEncoder? encoder;

  /// Whether a WebP made from a PNG is a faithful copy of it.
  final WebpCheck verify;

  /// The folder name inside the documents folder.
  static const String folder = 'photos';

  static final RegExp _safeId = RegExp(r'^[a-z0-9-]+$');
  static final RegExp _canonicalPath = RegExp(
    r'^photos/([a-z0-9-]+)\.(png|webp)$',
  );

  /// The tail of the lock queue of each mug (the key is the documents folder
  /// and the mug id), so every [PhotoStore] of one folder shares the locks.
  static final Map<String, Future<void>> _locks = {};

  /// The tail of the queue of [alone], by documents folder.
  static final Map<String, Future<void>> _alone = {};

  /// The relative path of the PNG photo of [mugId], as stored in the entry
  /// (`webp: true` for the WebP one). Throws [ArgumentError] for an id that is
  /// not lowercase letters, digits and hyphens, so an id can never point
  /// outside the folder.
  static String relativePath(String mugId, {bool webp = false}) {
    if (!_safeId.hasMatch(mugId)) {
      throw ArgumentError.value(mugId, 'mugId', 'not a valid mug id');
    }
    return '$folder/$mugId.${webp ? 'webp' : 'png'}';
  }

  /// Whether [path] has exactly the form [relativePath] produces: lowercase
  /// letters, digits and hyphens. A file system that ignores case (iOS) maps
  /// `photos/Alpha.png` to the same file as `photos/alpha.png`, so only this
  /// form is ever deleted.
  static bool isCanonicalPath(String path) => _canonicalPath.hasMatch(path);

  /// The mug id of a canonical photo [path], or null.
  static String? mugIdOf(String path) =>
      _canonicalPath.firstMatch(path)?.group(1);

  /// [path] with the other format: `photos/a.webp` gives `photos/a.png` and
  /// the reverse. Null if [path] is not canonical.
  static String? otherFormat(String path) {
    if (!isCanonicalPath(path)) return null;
    final dot = path.lastIndexOf('.');
    return '${path.substring(0, dot)}.${path.endsWith('.webp') ? 'png' : 'webp'}';
  }

  /// The file a stored relative [path] stands for.
  File file(String path) => File('${documents.path}/$path');

  /// Runs [action] when no other action holds the lock of [mugId], and holds
  /// the lock until it ends. [save], [keep], [delete], [deleteAt],
  /// [deleteOtherFormat] and [convertToWebp] take it themselves, so [action]
  /// must not call them (it would wait for itself).
  Future<T> locked<T>(String mugId, Future<T> Function() action) async {
    final key = '${documents.path}|$mugId';
    final previous = _locks[key];
    final swap = _alone[documents.path];
    final gate = Completer<void>();
    final tail = gate.future;
    _locks[key] = tail;
    if (previous != null) await previous;
    if (swap != null) await swap;
    try {
      return await action();
    } finally {
      gate.complete();
      if (identical(_locks[key], tail)) _locks.remove(key);
    }
  }

  /// Runs [action] while no [locked] action works on a photo in the documents
  /// folder at [documents]: it waits for those that began, and later ones wait
  /// for it. Whatever moves the whole photos folder runs in here. [action]
  /// must not take a lock.
  static Future<T> alone<T>(
    String documents,
    Future<T> Function() action,
  ) async {
    final before = [
      ?_alone[documents],
      for (final e in _locks.entries)
        if (e.key.startsWith('$documents|')) e.value,
    ];
    final gate = Completer<void>();
    final tail = gate.future;
    _alone[documents] = tail;
    await Future.wait(before);
    try {
      return await action();
    } finally {
      gate.complete();
      if (identical(_alone[documents], tail)) _alone.remove(documents);
    }
  }

  /// Writes [png] as the photo of [mugId] and returns its relative path: as a
  /// lossy WebP when the [encoder] makes one that passes [verify], else the
  /// PNG itself. The bytes go to a temporary file in the same folder, which is
  /// then renamed, so a crash never leaves half a photo. A second photo of the
  /// same format replaces the first; the file of the other format is left for
  /// the caller (see [keep]).
  Future<String> save(String mugId, Uint8List png) =>
      locked(mugId, () => _save(mugId, png));

  /// Saves [png] as the photo of [mugId] and makes it the entry's photo, all
  /// under the lock of the mug, so no conversion can slip in between the file
  /// and the entry. [record] points the entry at the new path and says whether
  /// it did; [flush] writes the collection and says whether that worked. The
  /// file of the other format (the old photo) is deleted only when both said
  /// yes. Returns the new path, or null when [record] refused. [current] is
  /// asked inside the lock before anything is written: false (the add was
  /// undone, the mug was taken away) means nothing is written and the answer
  /// is null. So it is while another collection is taking the place of this
  /// one ([alone]): the photo is not of a mug in that one.
  Future<String?> keep(
    String mugId,
    Uint8List png, {
    required bool Function(String path) record,
    required Future<bool> Function() flush,
    bool Function()? current,
  }) {
    if (_alone.containsKey(documents.path)) return Future.value();
    return locked(mugId, () async {
      if (current != null && !current()) return null;
      final path = await _save(mugId, png);
      if (!record(path)) return null;
      if (await flush()) await _deleteOtherFormat(path);
      return path;
    });
  }

  Future<String> _save(String mugId, Uint8List png) async {
    var webp = await encoder?.encodeWebp(png);
    if (webp != null && !await _verified(webp, png)) webp = null;
    final path = relativePath(mugId, webp: webp != null);
    await _write(path, webp ?? png, '.part');
    return path;
  }

  Future<bool> _verified(Uint8List webp, Uint8List png) async {
    try {
      return await verify(webp, png);
    } catch (_) {
      return false;
    }
  }

  /// Writes [bytes] to a [temp]-named file next to [path] and renames it. A
  /// failed write leaves no temporary file.
  Future<void> _write(String path, Uint8List bytes, String temp) async {
    final target = file(path);
    await target.parent.create(recursive: true);
    final part = File('${target.path}$temp');
    try {
      await part.writeAsBytes(bytes, flush: true);
      await part.rename(target.path);
    } catch (_) {
      try {
        await part.delete();
      } catch (_) {
        // Nothing to clean up, or it cannot be removed.
      }
      rethrow;
    }
  }

  /// Converts the PNG photo at [pngPath] to a WebP next to it and returns the
  /// new relative path, or null when nothing was done: no encoder, a file that
  /// is not a PNG photo path or is missing, [current] said no, the encoder
  /// declined, the result is not a faithful copy ([verify]) or is not smaller.
  /// The PNG stays; the caller deletes it ([deleteAtIf]) once the entry points
  /// at the WebP and the collection is saved.
  ///
  /// All of it happens under the lock of the mug. [current] is asked inside
  /// the lock, before the PNG is read and again before the WebP takes its
  /// place: false means the photo is not the one the caller looked at (a
  /// retake, an import), and nothing is written to the final name. [adopt] is
  /// called right after the WebP is in place, to point the entry at it; when
  /// it says false the new file is removed again (unless a file of that name
  /// was there before).
  Future<String?> convertToWebp(
    String pngPath, {
    bool Function()? current,
    bool Function(String webpPath)? adopt,
  }) async {
    final enc = encoder;
    final id = mugIdOf(pngPath);
    if (enc == null || id == null || !pngPath.endsWith('.png')) return null;
    return locked(id, () async {
      if (current != null && !current()) return null;
      final Uint8List png;
      try {
        png = await file(pngPath).readAsBytes();
      } on PathNotFoundException {
        return null;
      }
      final webp = await enc.encodeWebp(png);
      if (webp == null || webp.length >= png.length) return null;
      final path = otherFormat(pngPath)!;
      final target = file(path);
      final existed = await target.exists();
      // Written to a name of its own and checked as it lies on disk; only then
      // does it take the final name.
      final temp = File('${target.path}.migrating');
      try {
        await temp.parent.create(recursive: true);
        await temp.writeAsBytes(webp, flush: true);
        final ok =
            await _verified(await temp.readAsBytes(), png) &&
            (current == null || current());
        if (!ok) {
          await temp.delete();
          return null;
        }
        await temp.rename(target.path);
      } catch (_) {
        try {
          await temp.delete();
        } catch (_) {
          // Gone already.
        }
        rethrow;
      }
      if (adopt != null && !adopt(path)) {
        if (!existed) await _deleteAt(path);
        return null;
      }
      return path;
    });
  }

  /// Deletes the file at [path] under the lock of its mug, but only when
  /// [safe] (asked inside the lock) says yes. Returns whether it asked for a
  /// delete. False for a path that is not canonical.
  Future<bool> deleteAtIf(String path, bool Function() safe) {
    final id = mugIdOf(path);
    if (id == null) return Future.value(false);
    return locked(id, () async {
      if (!safe()) return false;
      await _deleteAt(path);
      return true;
    });
  }

  /// Deletes the file of the other format for the photo at [keptPath]
  /// (`photos/a.webp` keeps, `photos/a.png` goes, and the reverse).
  Future<void> deleteOtherFormat(String keptPath) async {
    final id = mugIdOf(keptPath);
    if (id == null) return;
    await locked(id, () => _deleteOtherFormat(keptPath));
  }

  Future<void> _deleteOtherFormat(String keptPath) async {
    final other = otherFormat(keptPath);
    if (other != null) await _deleteAt(other);
  }

  /// Deletes the photo file of [mugId], in either format. Nothing happens if
  /// there is none, or when [safe] (asked inside the lock) says no: a new photo
  /// may have been saved while this waited.
  Future<void> delete(String mugId, {bool Function()? safe}) =>
      locked(mugId, () async {
        if (safe != null && !safe()) return;
        for (final webp in [false, true]) {
          await _deleteAt(relativePath(mugId, webp: webp));
        }
      });

  /// Deletes the file a stored relative [path] stands for. Nothing happens if
  /// there is none, or if [path] is not in the form [relativePath] produces
  /// (see [isCanonicalPath]).
  Future<void> deleteAt(String path) async {
    final id = mugIdOf(path);
    if (id == null) return;
    await locked(id, () => _deleteAt(path));
  }

  Future<void> _deleteAt(String path) async {
    if (!isCanonicalPath(path)) return;
    try {
      await file(path).delete();
    } on PathNotFoundException {
      // Already gone.
    }
  }

  /// Removes temporary files that a crash left in the photos folder
  /// (`<id>.webp.part`, `<id>.webp.migrating`). Best effort, never throws.
  Future<void> removeLeftovers() async {
    try {
      final dir = Directory('${documents.path}/$folder');
      if (!await dir.exists()) return;
      final names = [
        await for (final f in dir.list())
          if (f is File) f.uri.pathSegments.last,
      ];
      for (final name in names) {
        final m = RegExp(r'^([a-z0-9-]+)\.(png|webp)\.(part|migrating)$')
            .firstMatch(name);
        if (m == null) continue;
        await locked(m.group(1)!, () async {
          try {
            await File('${dir.path}/$name').delete();
          } on PathNotFoundException {
            // Gone already.
          }
        });
      }
    } catch (_) {
      // A leftover costs a little space, nothing else.
    }
  }
}

/// A photo file as an image. A [FileImage] is cached by its path, and a new
/// photo of the same mug has the same path; [revision] (the save time) makes
/// the new picture a different image, so the old one is not shown.
class PhotoFileImage extends FileImage {
  const PhotoFileImage(super.file, this.revision);

  final int revision;

  @override
  bool operator ==(Object other) =>
      super == other && other is PhotoFileImage && other.revision == revision;

  @override
  int get hashCode => Object.hash(super.hashCode, revision);
}
