import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// When the manifest was last checked, and the ETag it came with.
class RefreshStamp {
  const RefreshStamp({this.checked, this.etag});

  /// The time of the last check that got an answer, or null.
  final DateTime? checked;

  /// The `ETag` of the manifest the catalog on the phone matches, or null.
  final String? etag;
}

/// What is kept of the catalog under `<documents>/catalog/`
/// (`docs/SPEC.md`, section 6): the last good catalog as the downloaded bytes
/// (`catalog.json`), the last manifest (`manifest.json`, with its
/// `images_enabled` flag), the sponsors list (`sponsors.json`) and the time of
/// the last check (`refresh.json`).
class CatalogCache {
  /// [documents] gives the app documents folder.
  const CatalogCache(this.documents);

  final Future<Directory> Function() documents;

  Future<File> _file(String name) async =>
      File('${(await documents()).path}/catalog/$name');

  Future<Uint8List?> _read(String name) async {
    try {
      return await (await _file(name)).readAsBytes();
    } catch (_) {
      return null;
    }
  }

  /// The bytes go to a second file first, which is then renamed, so an
  /// interrupted write never leaves half a file.
  Future<void> _write(String name, List<int> bytes) async {
    final file = await _file(name);
    await file.parent.create(recursive: true);
    final part = File('${file.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(file.path);
  }

  /// The stored catalog bytes, or null if there are none or they cannot be
  /// read.
  Future<Uint8List?> read() => _read('catalog.json');

  /// Replaces the stored catalog bytes.
  Future<void> write(Uint8List bytes) => _write('catalog.json', bytes);

  /// The stored manifest bytes, or null.
  Future<Uint8List?> readManifest() => _read('manifest.json');

  /// Replaces the stored manifest bytes.
  Future<void> writeManifest(Uint8List bytes) => _write('manifest.json', bytes);

  /// The stored sponsors list bytes (`sponsors.json`), or null.
  Future<Uint8List?> readSponsors() => _read('sponsors.json');

  /// Replaces the stored sponsors list bytes.
  Future<void> writeSponsors(Uint8List bytes) => _write('sponsors.json', bytes);

  /// The last check, or an empty stamp if there is none or it is unreadable.
  Future<RefreshStamp> readStamp() async {
    try {
      final bytes = await _read('refresh.json');
      if (bytes == null) return const RefreshStamp();
      final json = jsonDecode(utf8.decode(bytes));
      if (json is! Map<String, dynamic>) return const RefreshStamp();
      final checked = json['checked'];
      final etag = json['etag'];
      return RefreshStamp(
        checked: checked is int
            ? DateTime.fromMillisecondsSinceEpoch(checked, isUtc: true)
            : null,
        etag: etag is String ? etag : null,
      );
    } catch (_) {
      return const RefreshStamp();
    }
  }

  /// Replaces the stored check time and ETag.
  Future<void> writeStamp(RefreshStamp stamp) => _write(
    'refresh.json',
    utf8.encode(
      jsonEncode({
        'checked': ?stamp.checked?.millisecondsSinceEpoch,
        'etag': ?stamp.etag,
      }),
    ),
  );
}
