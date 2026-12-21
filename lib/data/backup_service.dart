import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';

import '../models/collection_entry.dart';
import 'backup_platform.dart';
import 'backup_status.dart';
import 'collection_store.dart';
import 'pack_file.dart';
import 'personal_refs.dart';
import 'photo_migrator.dart';

/// Why a backup file could not be used. The screen turns each into a message.
enum BackupProblem {
  /// Not a pack file at all, or cut off.
  notAPack,

  /// A pack with no `collection.json`.
  noCollection,

  /// `collection.json` is not a collection this app can read.
  badCollection,

  /// `collection.json` comes from a newer version of the app.
  newerVersion,

  /// The file could not be read or written.
  unreadable,
}

/// A backup file that cannot be used. Nothing was changed when this is thrown.
class BackupException implements Exception {
  const BackupException(this.problem);

  final BackupProblem problem;

  @override
  String toString() => 'BackupException($problem)';
}

/// What a backup file holds, shown before anything is replaced.
class BackupPreview {
  const BackupPreview({
    required this.path,
    required this.mugs,
    required this.owned,
    this.wanted = 0,
    required this.photos,
  });

  /// The pack file the preview was read from.
  final String path;

  /// Marked mugs in the file (owned and wishlist).
  final int mugs;

  /// Owned mugs in the file.
  final int owned;

  /// Mugs on the wishlist in the file.
  final int wanted;

  /// Photos in the file that the app will restore.
  final int photos;
}

/// Runs [job] off the UI thread.
typedef OffThread = Future<T> Function<T>(FutureOr<T> Function() job);

Future<T> _isolateRun<T>(FutureOr<T> Function() job) => Isolate.run(job);

/// Writes and reads the backup file: one pack with `collection.json` (the
/// stored collection document, unchanged) and `photos/<mug id>.webp` or `.png`.
/// Nothing leaves the phone: the user moves the file.
class BackupService {
  BackupService({
    required this.store,
    required this.documents,
    required this.temp,
    DateTime Function()? now,
    OffThread? run,
    this.shareFile = shareBackupFile,
    this.pickFile = pickBackupFile,
    this.migrator,
    this.status,
  }) : _now = now ?? DateTime.now,
       _run = run ?? _isolateRun;

  /// The name of the collection document inside a backup.
  static const String collectionEntry = 'collection.json';

  /// The folder prefix of photos inside a backup.
  static const String photoPrefix = 'photos/';

  /// The user's own scan references ([PersonalRefs]) inside a backup. Older
  /// app versions skip the entry; a backup without it restores as before.
  static const String refsEntry = 'refs.bin';

  static const String _photosFolder = 'photos';

  /// The file an import writes before it swaps the photos folder: the
  /// collection text it is about to save. [recoverImport] reads it at the next
  /// start when the phone died half way.
  static const String importJournal = 'backup_import.json';

  /// Finishes or undoes an import that was cut off (the app was killed while
  /// the photos folder was being swapped). Call at start, before the
  /// collection is loaded ([atStart] also clears a staged import folder).
  ///
  /// The journal holds the collection text before and after the import. If
  /// the file on disk is the "after" one, the import stands; if it is the
  /// "before" one, the old photos folder is put back; if it is neither (the
  /// journal is stale: an I/O error kept it after the import, and the user went
  /// on), the two folders are merged. No photo file is ever deleted here: a
  /// file that would be replaced goes to `photos.kept/`. Never throws.
  static Future<void> recoverImport(
    Directory documents, {
    bool atStart = true,
  }) async {
    final root = documents.path;
    final journal = File('$root/$importJournal');
    final photos = Directory('$root/$_photosFolder');
    final old = Directory('$root/$_photosFolder.old');
    final kept = Directory('$root/$_photosFolder.kept');
    try {
      if (atStart) await _delete('$root/$_photosFolder.import');
      String? before, after;
      final hasJournal = await journal.exists();
      if (hasJournal) {
        try {
          final json = jsonDecode(await journal.readAsString());
          if (json is Map) {
            before = json['before'] as String?;
            after = json['after'] as String?;
          }
        } catch (_) {
          // A journal cut off while it was written: the swap never began.
        }
      }
      String? current;
      // Without a journal the collection file says nothing: not read.
      if (hasJournal) {
        try {
          current = await File('$root/user_data.json').readAsString();
        } catch (_) {
          current = null;
        }
      }
      if (await old.exists()) {
        if (!await photos.exists()) {
          // Killed between the two renames: the old folder is the only one.
          await old.rename(photos.path);
        } else if (hasJournal && after != null && current == after) {
          // The import is on disk: the old photos are waste, but an old
          // file the new folder lacks is kept (an orphan costs a little).
          await _merge(from: old, into: photos, kept: kept, preferInto: true);
        } else if (hasJournal && current != null && current == before) {
          // The old collection is on disk: its photos come back. The
          // imported ones (nothing else wrote there) are kept aside.
          await kept.create(recursive: true);
          await _merge(from: photos, into: kept, kept: kept, preferInto: true);
          await old.rename(photos.path);
        } else {
          // No journal (the import finished) or a stale one: the folder in
          // use wins, and nothing is lost.
          await _merge(from: old, into: photos, kept: kept, preferInto: true);
        }
      }
      if (hasJournal) await journal.delete();
      await _tidyKept(photos, kept);
    } catch (_) {
      // Best effort: the side folders stay and nothing is deleted.
    }
  }

  /// Moves every file of [from] into [into] and removes [from]. A file whose
  /// name [into] already has goes to [kept] instead (with [preferInto]).
  static Future<void> _merge({
    required Directory from,
    required Directory into,
    required Directory kept,
    required bool preferInto,
  }) async {
    await for (final f in from.list()) {
      if (f is! File) {
        // Not a photo file, but not ours to delete either: kept aside.
        await kept.create(recursive: true);
        final name = f.uri.pathSegments.where((p) => p.isNotEmpty).last;
        var target = '${kept.path}/$name';
        for (
          var n = 2;
          await FileSystemEntity.type(target) != FileSystemEntityType.notFound;
          n++
        ) {
          target = '${kept.path}/$n-$name';
        }
        await f.rename(target);
        continue;
      }
      final name = f.uri.pathSegments.last;
      final to = File('${into.path}/$name');
      if (!await to.exists()) {
        await f.rename(to.path);
        continue;
      }
      await kept.create(recursive: true);
      var target = '${kept.path}/$name';
      for (var n = 2; await File(target).exists(); n++) {
        target = '${kept.path}/$n-$name';
      }
      await f.rename(target);
    }
    await from.delete();
  }

  /// Removes from [kept] every file that is the same, byte for byte, as the
  /// one of that name in [photos], and the folder once it is empty. A file
  /// that differs stays: it may be the only copy of a photo.
  static Future<void> _tidyKept(Directory photos, Directory kept) async {
    if (!await kept.exists()) return;
    await for (final f in kept.list()) {
      if (f is! File) continue;
      final twin = File('${photos.path}/${f.uri.pathSegments.last}');
      if (await twin.exists() &&
          _sameBytes(await f.readAsBytes(), await twin.readAsBytes())) {
        await f.delete();
      }
    }
    if (await kept.list().isEmpty) await kept.delete();
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// The service the app uses: the real documents and temp folders, the system
  /// share sheet and the system file picker.
  factory BackupService.fromConfig(
    CollectionStore store, {
    PhotoMigrator? migrator,
    BackupStatus? status,
  }) => BackupService(
    store: store,
    documents: getApplicationDocumentsDirectory,
    temp: getTemporaryDirectory,
    migrator: migrator,
    status: status,
  );

  /// True while an export or import is running, so a second tap on a row does
  /// nothing.
  bool busy = false;

  final CollectionStore store;

  /// The app documents folder (`<documents>/photos/` holds the photos).
  final Future<Directory> Function() documents;

  /// The temp folder the backup file is written to before it is shared.
  final Future<Directory> Function() temp;

  /// Opens the share sheet for a file and says whether it was sent (false
  /// when the user closed the sheet without choosing). Tests pass a fake.
  final Future<bool> Function(File file) shareFile;

  /// Lets the user pick a backup file, or returns null if they cancel. Tests
  /// pass a fake.
  final Future<File?> Function() pickFile;

  /// The photo migrator, if one runs. An export and an import happen while it
  /// waits ([PhotoMigrator.exclusive]): a pack must not see a photo half way
  /// between PNG and WebP, and an import must not meet a conversion that was
  /// planned for the old folder.
  final PhotoMigrator? migrator;

  /// Remembers when a backup file was made, for the reminder and the Settings
  /// line. Null means nothing is remembered.
  final BackupStatus? status;

  final DateTime Function() _now;
  final OffThread _run;

  Future<T> _exclusive<T>(Future<T> Function() job) {
    final m = migrator;
    return m == null ? job() : m.exclusive(job);
  }

  /// The file name of a backup made on [day]: `mukihylly-backup-2026-12-08.mkh`.
  static String fileName(DateTime day) =>
      'mukihylly-backup-'
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}.mkh';

  /// True for `photos/<id>.webp` or `photos/<id>.png`: one plain name, no
  /// folder. Both formats are read, so an old backup restores and a new one
  /// does too.
  static bool isPhotoEntry(String name) {
    if (!name.startsWith(photoPrefix)) return false;
    final ext = name.endsWith('.webp')
        ? 5
        : name.endsWith('.png')
        ? 4
        : 0;
    if (ext == 0) return false;
    final id = name.substring(photoPrefix.length, name.length - ext);
    return id.isNotEmpty && !id.contains('/');
  }

  // Export.

  /// Writes a backup of the collection and the photos to the temp folder and
  /// returns the file. Older backup files there are removed first. The pack is
  /// built off the UI thread. Throws a [BackupException] if it cannot be
  /// written.
  Future<File> export() => _exclusive(_export);

  Future<File> _export() async {
    // The collection could not be read: a file of it would be empty.
    if (store.readOnly) throw const BackupException(BackupProblem.unreadable);
    try {
      final document = await store.document();
      final tempDir = await temp();
      final root = (await documents()).path;
      final photos = Directory('$root/$_photosFolder');
      final out = File('${tempDir.path}/${fileName(_now())}');
      final outPath = out.path;
      final photosPath = photos.path;
      final refsPath = PersonalRefs.fileIn(root).path;
      await tempDir.create(recursive: true);
      await _run(() => _buildPack(document, photosPath, outPath, refsPath));
      return out;
    } on FileSystemException {
      throw const BackupException(BackupProblem.unreadable);
    }
  }

  /// Writes a backup with [export] and hands it to the share sheet. Throws a
  /// [BackupException] if the file cannot be written. The date is kept only
  /// when the file was sent somewhere. Returns that: false when the share
  /// sheet was closed without a choice.
  Future<bool> exportAndShare() async {
    final sent = await shareFile(await export());
    if (sent) status?.noteFileMade();
    return sent;
  }

  // Import.

  /// Reads [file] far enough to say what is in it, and changes nothing. Throws
  /// a [BackupException] for a file that is not a pack, has no collection, has
  /// a bad one or one from a newer app.
  Future<BackupPreview> inspect(File file) async {
    final path = file.path;
    final read = await _run(() => _readCollection(path));
    final state = _decodeChecked(read.document);
    return BackupPreview(
      path: path,
      mugs: state.entries.length,
      owned: state.ownedCount,
      wanted: state.wishlistIds.length,
      photos: read.photos,
    );
  }

  /// Replaces the collection, the settings and the photos with the contents
  /// of the file in [preview]. The file is checked again first. Photos are
  /// copied to a side folder and swapped in only when the collection can be
  /// written, and the old photos are put back if anything fails, so an error
  /// changes nothing. Throws a [BackupException].
  Future<void> apply(BackupPreview preview) async {
    await _exclusive(() => _apply(preview));
    // The imported collection may point at a file of the other format (a pack
    // made while a photo was being converted): repair that, then convert what
    // is left. Neither throws.
    final m = migrator;
    if (m != null) {
      await m.heal();
      unawaited(m.run());
    }
  }

  /// Puts the set-aside collection [aside] back (see
  /// [CollectionStore.restoreSetAside]), one job at a time with an import or
  /// an export, then repairs photo links as an import does. Throws if it
  /// cannot be done; then nothing changed.
  Future<void> restoreSetAside(SetAsideCollection aside) async {
    if (busy) throw const BackupException(BackupProblem.unreadable);
    busy = true;
    try {
      await _exclusive(() => store.restoreSetAside(aside));
    } finally {
      busy = false;
    }
    final m = migrator;
    if (m != null) {
      await m.heal();
      unawaited(m.run());
    }
  }

  /// Moves back from `photos.old` the photo files that a set-aside collection
  /// uses and the imported folder lacks; one it has too goes to
  /// `photos.kept/`. Never throws.
  Future<void> _keepAsidePhotos(String root) async {
    try {
      final old = Directory('$root/$_photosFolder.old');
      if (!await old.exists()) return;
      final paths = <String>{};
      for (final f in await store.file.setAside()) {
        try {
          final state = store.decode(await f.readAsString());
          for (final e in state?.entries.values ?? const <CollectionEntry>[]) {
            final photo = e.photo;
            if (photo != null) paths.add(photo.substring('photos/'.length));
          }
        } catch (_) {
          // Not readable: nothing to keep for it.
        }
      }
      for (final name in paths) {
        final from = File('${old.path}/$name');
        if (!await from.exists()) continue;
        final to = File('$root/$_photosFolder/$name');
        if (!await to.exists()) {
          await from.rename(to.path);
          continue;
        }
        final kept = Directory('$root/$_photosFolder.kept');
        await kept.create(recursive: true);
        var target = '${kept.path}/$name';
        for (var n = 2; await File(target).exists(); n++) {
          target = '${kept.path}/$n-$name';
        }
        await from.rename(target);
      }
    } catch (_) {
      // Best effort: what was not moved goes with the old folder.
    }
  }

  Future<void> _apply(BackupPreview preview) async {
    final root = (await documents()).path;
    final photosPath = '$root/$_photosFolder';
    final stagePath = '$root/$_photosFolder.import';
    final oldPath = '$root/$_photosFolder.old';
    final path = preview.path;
    final String document;
    try {
      document = await _run(() => _stagePhotos(path, stagePath));
    } on FileSystemException {
      await _delete(stagePath);
      throw const BackupException(BackupProblem.unreadable);
    }
    try {
      final state = _decodeChecked(document);
      // A side folder left by an import that was cut off is put back first
      // (it may hold the only copy of the photos), then cleared.
      await recoverImport(Directory(root), atStart: false);
      final photos = Directory(photosPath);
      final hadPhotos = await photos.exists();
      // The collection file before and after the import: if the app dies
      // during the swap, the next start compares them with the file.
      await store.flush();
      String? before;
      try {
        before = await File('$root/user_data.json').readAsString();
      } catch (_) {
        before = null;
      }
      final journal = File('$root/$importJournal');
      await journal.writeAsString(
        jsonEncode({'before': before, 'after': CollectionStore.encode(state)}),
        flush: true,
      );
      if (hadPhotos) await photos.rename(oldPath);
      try {
        await Directory(stagePath).rename(photosPath);
        await store.replaceAll(state);
        await _restoreRefs(path, PersonalRefs.fileIn(root).path);
      } catch (_) {
        await _delete(photosPath);
        if (hadPhotos) await Directory(oldPath).rename(photosPath);
        await _deleteFile(journal);
        rethrow;
      }
      // The import is on disk: from here the old photos are waste, except
      // those a set-aside collection still uses.
      await _deleteFile(journal);
      await _keepAsidePhotos(root);
      await _delete(oldPath);
    } on BackupException {
      await _delete(stagePath);
      rethrow;
    } catch (_) {
      await _delete(stagePath);
      throw const BackupException(BackupProblem.unreadable);
    }
  }

  /// Puts the backup's own scan references in place, when it has them. A
  /// backup without them leaves the phone's as they are. Best effort: the
  /// collection is what matters, and a failure here changes nothing.
  Future<void> _restoreRefs(String packPath, String refsPath) async {
    try {
      await _run(() => _copyRefs(packPath, refsPath));
    } catch (_) {
      // The references are a help for the scan, not part of the collection.
    }
  }

  CollectionState _decodeChecked(String document) {
    final state = store.decode(document);
    if (state == null) throw const BackupException(BackupProblem.badCollection);
    return state;
  }

  static Future<void> _deleteFile(File file) async {
    try {
      await file.delete();
    } catch (_) {
      // Already gone, or left for the next start.
    }
  }

  static Future<void> _delete(String path) async {
    try {
      final dir = Directory(path);
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // Best effort: a left-over side folder is replaced next time.
    }
  }
}

/// Runs in an isolate: builds the backup pack at [outPath].
Future<void> _buildPack(
  String document,
  String photosPath,
  String outPath,
  String refsPath,
) async {
  final out = File(outPath);
  final folder = out.parent;
  if (await folder.exists()) {
    await for (final old in folder.list()) {
      final name = old.uri.pathSegments.last;
      if (old is File && name.startsWith('mukihylly-backup-')) {
        await old.delete();
      }
    }
  }
  final writer = PackWriter()
    ..addBytes(BackupService.collectionEntry, utf8.encode(document));
  final photos = Directory(photosPath);
  if (await photos.exists()) {
    final files = [
      await for (final f in photos.list())
        if (f is File &&
            BackupService.isPhotoEntry(
              '${BackupService.photoPrefix}${f.uri.pathSegments.last}',
            ))
          f,
    ]..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      writer.addFile(
        '${BackupService.photoPrefix}${f.uri.pathSegments.last}',
        f,
      );
    }
  }
  final refs = File(refsPath);
  if (await refs.exists()) writer.addFile(BackupService.refsEntry, refs);
  await writer.writeTo(out);
}

/// Runs in an isolate: copies the pack's own scan references to [refsPath]
/// (a temp file renamed into place), when the pack has them. The most bytes
/// read is the size 500 mugs with 3 references each would take, twice over.
Future<void> _copyRefs(String packPath, String refsPath) async {
  final reader = await PackReader.open(File(packPath));
  if (!reader.contains(BackupService.refsEntry)) return;
  final length = reader.lengthOf(BackupService.refsEntry)!;
  if (length > 8 * 1024 * 1024) return;
  final bytes = await reader.readBytes(BackupService.refsEntry);
  final tmp = File('$refsPath.tmp');
  await tmp.writeAsBytes(bytes, flush: true);
  await tmp.rename(refsPath);
}

/// What [_readCollection] found.
class _CollectionRead {
  const _CollectionRead(this.document, this.photos);

  final String document;
  final int photos;
}

/// The most `collection.json` bytes the app reads. A real collection is a few
/// hundred kilobytes at most.
const int _maxDocumentBytes = 20 * 1024 * 1024;

/// Opens the pack at [path] and returns the text of `collection.json` and the
/// number of photos, or throws a [BackupException]. Changes nothing.
Future<_CollectionRead> _readCollection(String path) async {
  final PackReader reader;
  try {
    reader = await PackReader.open(File(path));
  } on FormatException {
    throw const BackupException(BackupProblem.notAPack);
  } on FileSystemException {
    throw const BackupException(BackupProblem.unreadable);
  }
  // Entries of a pack made by the app never share bytes: a file whose entries
  // add up to more than it holds would write far more than it is (a full disk).
  final total = await File(path).length();
  final claimed = reader.entries.fold<int>(0, (sum, e) => sum + e.length);
  if (claimed > total) throw const BackupException(BackupProblem.notAPack);
  if (!reader.contains(BackupService.collectionEntry)) {
    throw const BackupException(BackupProblem.noCollection);
  }
  final length = reader.lengthOf(BackupService.collectionEntry)!;
  if (length > _maxDocumentBytes) {
    throw const BackupException(BackupProblem.badCollection);
  }
  final String document;
  try {
    final bytes = await reader.readBytes(BackupService.collectionEntry);
    document = utf8.decode(bytes);
  } on FormatException {
    throw const BackupException(BackupProblem.badCollection);
  } on FileSystemException {
    throw const BackupException(BackupProblem.unreadable);
  }
  final Object? json;
  try {
    json = jsonDecode(document);
  } on FormatException {
    throw const BackupException(BackupProblem.badCollection);
  }
  if (json is! Map) throw const BackupException(BackupProblem.badCollection);
  final schema = json['schema'];
  if (schema is! int || schema < 1) {
    throw const BackupException(BackupProblem.badCollection);
  }
  if (schema > CollectionStore.schema) {
    throw const BackupException(BackupProblem.newerVersion);
  }
  return _CollectionRead(
    document,
    reader.names.where(BackupService.isPhotoEntry).length,
  );
}

/// Runs in an isolate: checks the pack at [path] again, copies its photos to
/// the empty folder [stagePath] and returns the text of `collection.json`.
/// Entries that are not `photos/<id>.png` or `.webp` are skipped.
Future<String> _stagePhotos(String path, String stagePath) async {
  final read = await _readCollection(path);
  final reader = await PackReader.open(File(path));
  final stage = Directory(stagePath);
  if (await stage.exists()) await stage.delete(recursive: true);
  await stage.create(recursive: true);
  try {
    for (final name in reader.names.where(BackupService.isPhotoEntry)) {
      final file = File(
        '$stagePath/${name.substring(BackupService.photoPrefix.length)}',
      );
      final sink = file.openWrite();
      try {
        await sink.addStream(reader.openRead(name));
      } finally {
        await sink.close();
      }
    }
  } on FormatException {
    await stage.delete(recursive: true);
    throw const BackupException(BackupProblem.notAPack);
  }
  return read.document;
}
