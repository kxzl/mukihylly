import 'dart:io';

/// The folder of `pubspec.yaml`, found by walking up from the current folder,
/// so a test that reads a repo file also runs from a subfolder or an IDE.
Directory repoRoot() {
  var dir = Directory.current.absolute;
  while (!File('${dir.path}/pubspec.yaml').existsSync()) {
    final up = dir.parent;
    if (up.path == dir.path) {
      throw StateError('no pubspec.yaml above ${Directory.current.path}');
    }
    dir = up;
  }
  return dir;
}

/// The repo file at [relative] (for example `tools/photos/cutout.py`).
File repoFile(String relative) => File('${repoRoot().path}/$relative');
