import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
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

/// Opens the system's "save as" screen with the name of [file] and writes it
/// where the user says, on the phone itself for one (Android only,
/// `FolderCopy.kt`). False when the user left it without saving. Throws when
/// the file could not be written.
Future<bool> saveBackupFile(File file) async =>
    await const MethodChannel(
      'dev.example.mukihylly/folder_copy',
    ).invokeMethod<bool>('saveFile', {
      'name': file.uri.pathSegments.last,
      'path': file.path,
    }) ??
    false;

/// Opens the system file picker (any file, because the backup has its own
/// extension that Android does not know) and returns the chosen file, or null
/// if the user cancels.
Future<File?> pickBackupFile() async {
  final picked = await openFile();
  return picked == null ? null : File(picked.path);
}
