import 'dart:io';

/// Remembers, on this phone only, that Google Play did not bring the mug
/// cut-out in time, so the next visit to the camera does not wait as long
/// again. A small file beside the collection: in no backup, since a new phone
/// may have the cut-out. Never throws; without the note the wait is only
/// longer.
class CutoutNote {
  CutoutNote(Directory documents) : _file = File('${documents.path}/no_cutout');

  final File _file;

  Future<bool> isSet() async {
    try {
      return await _file.exists();
    } catch (_) {
      return false;
    }
  }

  Future<void> set() async {
    try {
      await _file.writeAsString('');
    } catch (_) {
      // The next visit waits the whole time.
    }
  }

  Future<void> clear() async {
    try {
      await _file.delete();
    } catch (_) {
      // There was none.
    }
  }
}
