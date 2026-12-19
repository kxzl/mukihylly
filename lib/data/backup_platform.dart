import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:share_plus/share_plus.dart';

/// Opens the system share sheet for [file]. The user picks where it goes
/// (Drive, mail, another phone); the app uploads nothing itself. Returns false
/// when the user closed the sheet without choosing; where the phone cannot
/// tell, the answer is true.
Future<bool> shareBackupFile(File file) async {
  final result = await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/octet-stream')],
    ),
  );
  return result.status != ShareResultStatus.dismissed;
}

/// Opens the system file picker (any file, because the backup has its own
/// extension that Android does not know) and returns the chosen file, or null
/// if the user cancels.
Future<File?> pickBackupFile() async {
  final picked = await openFile();
  return picked == null ? null : File(picked.path);
}
