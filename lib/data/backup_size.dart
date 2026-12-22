import 'dart:io';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';

/// How much the user's own data takes: `user_data.json` and the photos, the
/// two things Android's Auto Backup carries. Auto Backup silently skips an app
/// whose data is over 25 MB, so Settings shows this and warns above
/// [warnBytes].
class BackupSize {
  const BackupSize({
    required this.bytes,
    required this.photos,
    required this.legacyPhotos,
  });

  /// The size shown as zero before anything was measured.
  static const BackupSize empty = BackupSize(
    bytes: 0,
    photos: 0,
    legacyPhotos: 0,
  );

  /// Android's Auto Backup limit for one app.
  static const int autoBackupLimit = 25 * 1024 * 1024;

  /// The size from which Settings warns: a margin below the limit.
  static const int warnBytes = 20 * 1024 * 1024;

  /// The bytes of `user_data.json` and every photo file.
  final int bytes;

  /// The photo files.
  final int photos;

  /// Photos still in the older PNG format, about ten times larger than WebP.
  /// The start-up conversion turns them into WebP.
  final int legacyPhotos;

  /// True when Auto Backup may skip the app.
  bool get large => bytes > warnBytes;

  /// Measures the documents folder [documents] off the UI thread.
  static Future<BackupSize> measure(Directory documents) {
    final path = documents.path;
    return Isolate.run(() => _measure(path));
  }

  /// [measure] for the real documents folder. Never throws: any failure gives
  /// [empty].
  static Future<BackupSize> measureApp() async {
    try {
      return await measure(await getApplicationDocumentsDirectory());
    } catch (_) {
      return empty;
    }
  }
}

BackupSize _measure(String root) {
  var bytes = 0;
  var photos = 0;
  var legacy = 0;
  try {
    final data = File('$root/user_data.json');
    if (data.existsSync()) bytes += data.lengthSync();
    // Auto Backup takes the set-aside collections and their photos too.
    final aside = Directory('$root/set_aside');
    if (aside.existsSync()) {
      for (final f in aside.listSync(recursive: true, followLinks: false)) {
        if (f is File) bytes += f.lengthSync();
      }
    }
    final folder = Directory('$root/photos');
    if (folder.existsSync()) {
      for (final f in folder.listSync(followLinks: false)) {
        if (f is! File) continue;
        bytes += f.lengthSync();
        photos++;
        if (f.path.endsWith('.png')) legacy++;
      }
    }
  } on FileSystemException {
    // Report what was counted.
  }
  return BackupSize(bytes: bytes, photos: photos, legacyPhotos: legacy);
}
