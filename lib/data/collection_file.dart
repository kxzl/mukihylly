import 'dart:convert';
import 'dart:io';

/// The user's data on disk: one JSON file, `<documents>/user_data.json`.
///
/// A file the app could not use is moved, never deleted, to the folder
/// `<documents>/set_aside/` as `user_data.json.bad` (then `.bad.2`, `.bad.3`).
/// The backup rules include that folder, and Settings offers to restore it.
class CollectionFile {
  /// [documents] gives the app documents folder.
  const CollectionFile(this.documents);

  final Future<Directory> Function() documents;

  /// The folder inside the documents folder that holds set-aside files.
  static const String setAsideFolder = 'set_aside';

  static final RegExp _setAsideName = RegExp(r'^user_data\.json\.bad(\.\d+)?$');

  Future<File> _file() async =>
      File('${(await documents()).path}/user_data.json');

  Future<Directory> _setAsideDir() async =>
      Directory('${(await documents()).path}/$setAsideFolder');

  /// The stored text, or null if there is no file. Throws a [FormatException]
  /// when the bytes are not UTF-8 (the file is damaged) and a
  /// [FileSystemException] when it cannot be read at all (an I/O error, which
  /// may pass).
  Future<String?> read() async {
    final file = await _file();
    final List<int> bytes;
    try {
      bytes = await file.readAsBytes();
    } on PathNotFoundException {
      return null;
    }
    return utf8.decode(bytes);
  }

  /// Replaces the stored text. It goes to a second file first, which is then
  /// renamed, so an interrupted write never leaves half a file.
  Future<void> write(String text) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final part = File('${file.path}.part');
    await part.writeAsString(text, flush: true);
    await part.rename(file.path);
  }

  Future<String> _freeSetAsideName() async {
    final dir = await _setAsideDir();
    await dir.create(recursive: true);
    var target = '${dir.path}/user_data.json.bad';
    for (var n = 2; await File(target).exists(); n++) {
      target = '${dir.path}/user_data.json.bad.$n';
    }
    return target;
  }

  /// Moves a file the app could not read into the set-aside folder, next to
  /// any earlier one, so the next write does not destroy it. Returns false when
  /// it could not be moved: the caller must then not write over it. Never
  /// throws.
  Future<bool> keepBad({DateTime? at}) async {
    try {
      final file = await _file();
      final moved = await file.rename(await _freeSetAsideName());
      try {
        // The time it was set aside, which the automatic copy reads.
        await moved.setLastModified(at ?? DateTime.now());
      } catch (_) {
        // The time it was last written is close enough.
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Writes [text] as a new file in the set-aside folder (the collection that
  /// a restore replaces). Throws if it cannot be written.
  Future<void> keepText(String text) async {
    final target = File(await _freeSetAsideName());
    final part = File('${target.path}.part');
    await part.writeAsString(text, flush: true);
    await part.rename(target.path);
  }

  /// The set-aside files, newest first. Empty when there are none or the
  /// folder cannot be read.
  Future<List<File>> setAside() async {
    try {
      final dir = await _setAsideDir();
      if (!await dir.exists()) return const [];
      final files = [
        await for (final f in dir.list())
          if (f is File && _setAsideName.hasMatch(f.uri.pathSegments.last)) f,
      ];
      final times = {for (final f in files) f.path: await f.lastModified()};
      files.sort((a, b) => times[b.path]!.compareTo(times[a.path]!));
      return files;
    } catch (_) {
      return const [];
    }
  }

  /// When each set-aside file was set aside. The automatic copy keeps a
  /// copy made on or before each of these days.
  Future<List<DateTime>> setAsideTimes() async {
    final times = <DateTime>[];
    for (final f in await setAside()) {
      try {
        times.add(await f.lastModified());
      } catch (_) {
        // Gone meanwhile.
      }
    }
    return times;
  }

  /// The mug ids that have a photo file in `<documents>/photos/` (either
  /// format). Empty when the folder is missing or cannot be read.
  Future<Set<String>> photoIds() async {
    try {
      final dir = Directory('${(await documents()).path}/photos');
      if (!await dir.exists()) return const {};
      final ids = <String>{};
      await for (final f in dir.list()) {
        final m = RegExp(r'^([a-z0-9-]+)\.(png|webp)$')
            .firstMatch(f.uri.pathSegments.last);
        if (f is File && m != null) ids.add(m.group(1)!);
      }
      return ids;
    } catch (_) {
      return const {};
    }
  }
}
