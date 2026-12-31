import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'folder_copy.dart';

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
/// the file could not be written, with the code `damaged` when a replaced file
/// could not be given its old content back.
Future<bool> saveBackupFile(File file) async =>
    await ChannelFolderCopy.defaultChannel.invokeMethod<bool>('saveFile', {
      'name': file.uri.pathSegments.last,
      'path': file.path,
    }) ??
    false;

/// Opens the system file picker (any file, because the backup has its own
/// extension that Android does not know) and returns the chosen file, or null
/// if the user cancels. On Android through `FolderCopy.kt`: what the plugin's
/// picker chose is lost when Android closes the app behind it.
Future<File?> pickBackupFile() async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    final uri = await ChannelFolderCopy.defaultChannel.invokeMethod<String>(
      'openFile',
    );
    return uri == null ? null : _copyIn(uri);
  }
  final picked = await openFile();
  return picked == null ? null : File(picked.path);
}

/// True while a chosen file is fetched; from a cloud folder that can be slow.
final ValueNotifier<bool> fetchingCopy = ValueNotifier(false);

/// Copies the chosen file into the cache ([deletePickedCopy] removes it).
Future<File> _copyIn(String uri) async {
  fetchingCopy.value = true;
  try {
    return File(
      (await ChannelFolderCopy.defaultChannel.invokeMethod<String>('copyIn', {
        'uri': uri,
      }))!,
    );
  } finally {
    fetchingCopy.value = false;
  }
}

/// What the user chose on a system screen while Android, short of memory, had
/// closed the app behind it. The app has started anew since then.
sealed class LatePick {
  const LatePick();
}

/// A copy to bring back. [open] fetches it; nothing is brought back yet.
class LateOpen extends LatePick {
  const LateOpen(this.open);

  final Future<File> Function() open;
}

/// "Save on this phone": whether the whole copy was written. If not, no new
/// file is left behind, and a replaced one gets its old content back, unless
/// [damaged] says that this failed too.
class LateSave extends LatePick {
  const LateSave({required this.done, this.damaged = false});

  final bool done;
  final bool damaged;
}

/// The folder for the automatic copy, or null when it cannot be kept.
class LateFolder extends LatePick {
  const LateFolder(this.folder);

  final PickedFolder? folder;
}

/// The [LatePick] that waits, once; null for none. Never throws.
Future<LatePick?> takeLatePick() async {
  if (defaultTargetPlatform != TargetPlatform.android) return null;
  final Map<Object?, Object?>? raw;
  try {
    raw = await ChannelFolderCopy.defaultChannel.invokeMethod('takeLate');
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
  return switch (raw) {
    {'kind': 'open', 'uri': final String uri} => LateOpen(() => _copyIn(uri)),
    {'kind': 'save', 'done': final bool done} => LateSave(
      done: done,
      damaged: raw['damaged'] == true,
    ),
    {'kind': 'folder'} => LateFolder(PickedFolder.from(raw)),
    _ => null,
  };
}
