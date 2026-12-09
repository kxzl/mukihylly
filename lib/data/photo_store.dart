import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

/// The user's own photos of their mugs: one PNG per mug, at
/// `<documents>/photos/<mug id>.png`. The collection entry holds that relative
/// path (`CollectionEntry.photo`); the backup copies the folder.
class PhotoStore {
  /// [documents] is the app documents folder.
  const PhotoStore(this.documents);

  final Directory documents;

  /// The folder name inside the documents folder.
  static const String folder = 'photos';

  static final RegExp _safeId = RegExp(r'^[a-z0-9-]+$');
  static final RegExp _canonicalPath = RegExp(r'^photos/[a-z0-9-]+\.png$');

  /// The relative path of the photo of [mugId], as stored in the entry.
  /// Throws [ArgumentError] for an id that is not lowercase letters, digits and
  /// hyphens, so an id can never point outside the folder.
  static String relativePath(String mugId) {
    if (!_safeId.hasMatch(mugId)) {
      throw ArgumentError.value(mugId, 'mugId', 'not a valid mug id');
    }
    return '$folder/$mugId.png';
  }

  /// Whether [path] has exactly the form [relativePath] produces: lowercase
  /// letters, digits and hyphens. A file system that ignores case (iOS) maps
  /// `photos/Alpha.png` to the same file as `photos/alpha.png`, so only this
  /// form is ever deleted.
  static bool isCanonicalPath(String path) => _canonicalPath.hasMatch(path);

  /// The file a stored relative [path] stands for.
  File file(String path) => File('${documents.path}/$path');

  /// Writes [png] as the photo of [mugId] and returns its relative path. The
  /// bytes go to a temporary file in the same folder, which is then renamed, so
  /// a crash never leaves half a photo. A second photo replaces the first.
  Future<String> save(String mugId, Uint8List png) async {
    final path = relativePath(mugId);
    final target = file(path);
    await target.parent.create(recursive: true);
    final part = File('${target.path}.part');
    await part.writeAsBytes(png, flush: true);
    await part.rename(target.path);
    return path;
  }

  /// Deletes the photo file of [mugId]. Nothing happens if there is none.
  Future<void> delete(String mugId) async {
    try {
      await file(relativePath(mugId)).delete();
    } on PathNotFoundException {
      // Already gone.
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
