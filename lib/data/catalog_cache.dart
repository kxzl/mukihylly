import 'dart:io';
import 'dart:typed_data';

/// The last good catalog, kept as the downloaded bytes in
/// `<documents>/catalog/catalog.json` (`docs/SPEC.md`, section 6).
class CatalogCache {
  /// [documents] gives the app documents folder.
  const CatalogCache(this.documents);

  final Future<Directory> Function() documents;

  Future<File> _file() async =>
      File('${(await documents()).path}/catalog/catalog.json');

  /// The stored bytes, or null if there are none or they cannot be read.
  Future<Uint8List?> read() async {
    try {
      return await (await _file()).readAsBytes();
    } catch (_) {
      return null;
    }
  }

  /// Replaces the stored bytes. They go to a second file first, which is then
  /// renamed, so an interrupted write never leaves half a catalog.
  Future<void> write(Uint8List bytes) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final part = File('${file.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(file.path);
  }
}
