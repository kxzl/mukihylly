import 'package:flutter/services.dart';

/// The folder of the notes, bundled as it is (`pubspec.yaml`).
const String releaseNotesFolder = 'tools/release/notes/';

/// The bundled notes files: their text by version. A file that cannot be read
/// is left out.
Future<Map<String, String>> loadReleaseNoteFiles([AssetBundle? bundle]) async {
  final assets = bundle ?? rootBundle;
  final manifest = await AssetManifest.loadFromAssetBundle(assets);
  final files = <String, String>{};
  for (final path in manifest.listAssets()) {
    if (!path.startsWith(releaseNotesFolder) || !path.endsWith('.txt')) {
      continue;
    }
    final version = path.substring(releaseNotesFolder.length, path.length - 4);
    try {
      files[version] = await assets.loadString(path, cache: false);
    } catch (_) {
      // A damaged file must not take the other versions with it.
    }
  }
  return files;
}
