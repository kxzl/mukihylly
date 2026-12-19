import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import 'photo_encoder.dart';

/// The user's own photos of their mugs: one file per mug, at
/// `<documents>/photos/<mug id>.webp` (lossy WebP with alpha, about 20 KB), or
/// `.png` (about 215 KB) for photos saved before WebP and where the phone
/// cannot encode it. The collection entry holds that relative path
/// (`CollectionEntry.photo`); the backup copies the folder.
class PhotoStore {
  /// [documents] is the app documents folder. With an [encoder], new photos
  /// are saved as WebP; without one, or when it declines, as PNG.
  const PhotoStore(this.documents, {this.encoder});

  final Directory documents;
  final PhotoEncoder? encoder;

  /// The folder name inside the documents folder.
  static const String folder = 'photos';

  static final RegExp _safeId = RegExp(r'^[a-z0-9-]+$');
  static final RegExp _canonicalPath = RegExp(
    r'^photos/[a-z0-9-]+\.(png|webp)$',
  );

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

  /// The file a stored relative [path] stands for.
  File file(String path) => File('${documents.path}/$path');

  /// Writes [png] as the photo of [mugId] and returns its relative path: as a
  /// lossy WebP when the [encoder] makes one, else the PNG itself. The bytes
  /// go to a temporary file in the same folder, which is then renamed, so a
  /// crash never leaves half a photo. A second photo of the same format
  /// replaces the first; the file of the other format is left for the caller
  /// to remove with [deleteOtherFormat] once the entry points at the new one.
  Future<String> save(String mugId, Uint8List png) async {
    final webp = await encoder?.encodeWebp(png);
    final path = relativePath(mugId, webp: webp != null);
    await _write(path, webp ?? png);
    return path;
  }

  Future<void> _write(String path, Uint8List bytes) async {
    final target = file(path);
    await target.parent.create(recursive: true);
    final part = File('${target.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(target.path);
  }

  /// Converts the PNG photo at [pngPath] to a WebP next to it and returns the
  /// new relative path, or null when nothing was done: no encoder, a file that
  /// is not a PNG photo path or is missing, the encoder declined, the result
  /// does not decode with [decodes], or it is not smaller. The PNG stays; the
  /// caller deletes it ([deleteAt]) once the entry points at the WebP.
  Future<String?> convertToWebp(
    String pngPath,
    Future<bool> Function(Uint8List bytes) decodes,
  ) async {
    final enc = encoder;
    if (enc == null || !pngPath.endsWith('.png') || !isCanonicalPath(pngPath)) {
      return null;
    }
    final source = file(pngPath);
    final Uint8List png;
    try {
      png = await source.readAsBytes();
    } on PathNotFoundException {
      return null;
    }
    final webp = await enc.encodeWebp(png);
    if (webp == null || webp.length >= png.length || !await decodes(webp)) {
      return null;
    }
    final path = '${pngPath.substring(0, pngPath.length - 4)}.webp';
    await _write(path, webp);
    // Read back what was written: the verified bytes are what is on disk.
    if (!await decodes(await file(path).readAsBytes())) {
      await deleteAt(path);
      return null;
    }
    return path;
  }

  /// Deletes the file of the other format for the photo at [keptPath]
  /// (`photos/a.webp` keeps, `photos/a.png` goes, and the reverse).
  Future<void> deleteOtherFormat(String keptPath) async {
    if (!isCanonicalPath(keptPath)) return;
    final dot = keptPath.lastIndexOf('.');
    final other = keptPath.endsWith('.webp') ? 'png' : 'webp';
    await deleteAt('${keptPath.substring(0, dot)}.$other');
  }

  /// Deletes the photo file of [mugId], in either format. Nothing happens if
  /// there is none.
  Future<void> delete(String mugId) async {
    for (final webp in [false, true]) {
      try {
        await file(relativePath(mugId, webp: webp)).delete();
      } on PathNotFoundException {
        // Already gone.
      }
    }
  }

  /// Deletes the file a stored relative [path] stands for. Nothing happens if
  /// there is none, or if [path] is not in the form [relativePath] produces
  /// (see [isCanonicalPath]).
  Future<void> deleteAt(String path) async {
    if (!isCanonicalPath(path)) return;
    try {
      await file(path).delete();
    } on PathNotFoundException {
      // Already gone.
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
