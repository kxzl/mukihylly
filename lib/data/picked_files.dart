import 'dart:io';

import 'package:path_provider/path_provider.dart';

// On Android the system picker hands the app a copy of what was picked, in a
// folder of its own in the app's cache: `<cache>/<uuid>/<name>`. A picture
// keeps its EXIF data there, the place included, so the copy goes when it has
// been used. Only such folders are ever touched.

final RegExp _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

String _name(FileSystemEntity e) =>
    e.path.split(Platform.pathSeparator).lastWhere((s) => s.isNotEmpty);

/// Deletes [file] and its folder when it is a picker's copy in the cache, and
/// does nothing for any other file. Never throws.
Future<void> deletePickedCopy(File file, {Directory? cache}) async {
  try {
    cache ??= await getTemporaryDirectory();
    final folder = file.parent;
    if (!_uuid.hasMatch(_name(folder))) return;
    // Real paths on both sides: no link leads out of the cache.
    final root = await cache.resolveSymbolicLinks();
    if (await folder.parent.resolveSymbolicLinks() != root) return;
    if (await FileSystemEntity.type(folder.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      return;
    }
    if (await FileSystemEntity.type(file.path, followLinks: false) ==
        FileSystemEntityType.file) {
      await file.delete();
    }
    if (await folder.list().isEmpty) await folder.delete();
  } catch (_) {
    // The next start sweeps it.
  }
}

/// Removes the picker's copies an earlier run or version left behind. Call it
/// at the start, before anything can be picked. Never throws.
Future<void> sweepPickedCopies({Directory? cache}) async {
  try {
    cache ??= await getTemporaryDirectory();
    final left = await cache.list(followLinks: false).toList();
    for (final folder in left) {
      if (folder is! Directory || !_uuid.hasMatch(_name(folder))) continue;
      try {
        await folder.delete(recursive: true);
      } catch (_) {
        // The next start tries again.
      }
    }
  } catch (_) {
    // No cache folder to sweep.
  }
}
