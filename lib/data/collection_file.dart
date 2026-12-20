import 'dart:convert';
import 'dart:io';

/// The user's data on disk: one JSON file, `<documents>/user_data.json`.
class CollectionFile {
  /// [documents] gives the app documents folder.
  const CollectionFile(this.documents);

  final Future<Directory> Function() documents;

  Future<File> _file() async =>
      File('${(await documents()).path}/user_data.json');

  /// The stored text, or null if there is no file. Throws when a file is
  /// there but cannot be read as text (bad UTF-8, an I/O error), so the store
  /// keeps it aside instead of writing an empty collection over it.
  Future<String?> read() async {
    final file = await _file();
    try {
      return utf8.decode(await file.readAsBytes());
    } on PathNotFoundException {
      return null;
    }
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

  /// Moves a file the app could not read to `user_data.json.bad` (or `.bad.2`,
  /// `.bad.3` and so on when an earlier one is there), so the next write does
  /// not destroy it and an earlier kept file stays too. Best effort: never
  /// throws.
  Future<void> keepBad() async {
    try {
      final file = await _file();
      var target = '${file.path}.bad';
      for (var n = 2; await File(target).exists(); n++) {
        target = '${file.path}.bad.$n';
      }
      await file.rename(target);
    } catch (_) {
      // Nothing to keep, or it cannot be moved. The next write replaces it.
    }
  }
}
