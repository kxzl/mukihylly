import 'dart:io';

/// The user's data on disk: one JSON file, `<documents>/user_data.json`.
class CollectionFile {
  /// [documents] gives the app documents folder.
  const CollectionFile(this.documents);

  final Future<Directory> Function() documents;

  Future<File> _file() async =>
      File('${(await documents()).path}/user_data.json');

  /// The stored text, or null if there is none or it cannot be read.
  Future<String?> read() async {
    try {
      return await (await _file()).readAsString();
    } catch (_) {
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

  /// Moves a file the app could not read to `user_data.json.bad`, so the next
  /// write does not destroy it. Best effort: never throws.
  Future<void> keepBad() async {
    try {
      final file = await _file();
      await file.rename('${file.path}.bad');
    } catch (_) {
      // Nothing to keep, or it cannot be moved. The next write replaces it.
    }
  }
}
