import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../models/day.dart';
import 'backup_platform.dart';
import 'backup_status.dart';
import 'collection_file.dart';
import 'collection_store.dart';
import 'pack_file.dart';
import 'personal_refs.dart';
import 'photo_migrator.dart';
import 'photo_store.dart';
import 'picked_files.dart';

/// Why a backup file could not be used. The screen turns each into a message.
enum BackupProblem {
  /// Not a pack file at all.
  notAPack,

  /// A pack file that is cut off or damaged.
  damaged,

  /// A pack with no `collection.json`.
  noCollection,

  /// `collection.json` is not a collection this app can read.
  badCollection,

  /// `collection.json` comes from a newer version of the app.
  newerVersion,

  /// The file could not be read or written.
  unreadable,

  /// The file is fine, but the phone could not put it in place.
  notReplaced,

  /// The phone has no space left.
  phoneFull,
}

/// A backup file that cannot be used. Nothing was changed when this is thrown.
class BackupException implements Exception {
  const BackupException(this.problem);

  final BackupProblem problem;

  @override
  String toString() => 'BackupException($problem)';
}

/// True when [error] says that the phone has no space left (`ENOSPC`, the same
/// number on Android and iPhone), also when that error is inside another one.
bool isPhoneFull(Object error) => switch (error) {
  FileSystemException() => error.osError?.errorCode == 28,
  BackupException() => error.problem == BackupProblem.phoneFull,
  AsyncError() => isPhoneFull(error.error),
  _ => false,
};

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
    this.saveFile = saveBackupFile,
    this.pickFile = pickBackupFile,
    this.discardPicked = deletePickedCopy,
    this.takeLate = takeLatePick,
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

  /// The file an import of an earlier app version wrote before it swapped the
  /// photos folder. [recoverImport] reads it at the next start when the phone
  /// died half way. An import now swaps as [CollectionFile] says.
  static const String importJournal = 'backup_import.json';

  /// Finishes or undoes an import of an earlier app version that was cut off
  /// (the app was killed while the photos folder was being swapped). Call at
  /// start, before the collection is loaded ([atStart] also clears a staged
  /// import folder).
  ///
  /// The journal holds the collection text before and after the import. If
  /// the file on disk is the "after" one, the import stands; if it is the
  /// "before" one, the old photos folder is put back; if it is neither (the
  /// journal is stale: an I/O error kept it after the import, and the user went
  /// on), the two folders are merged. No photo file is ever deleted here: a
  /// file that would be replaced goes to `photos.kept/`. When something cannot
  /// be read, nothing moves and a later start tries again. Never throws.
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
      final here = await namesIn(documents);
      final hasJournal = here.contains(importJournal);
      if (hasJournal) {
        final bytes = await journal.readAsBytes();
        try {
          if (jsonDecode(utf8.decode(bytes)) case {
            'before': final String? was,
            'after': final String? will,
          }) {
            before = was;
            after = will;
          }
        } on FormatException {
          // A journal cut off while it was written: the swap never began.
        }
      }
      String? current;
      // Without a journal the collection file says nothing: not read.
      if (hasJournal) {
        try {
          current = utf8.decode(
            await File('$root/user_data.json').readAsBytes(),
          );
        } on PathNotFoundException {
          current = null;
        } on FormatException {
          current = null;
        }
      }
      if (here.contains('$_photosFolder.old')) {
        if (!here.contains(_photosFolder)) {
          // Killed between the two renames: the old folder is the only one.
          await old.rename(photos.path);
        } else if (hasJournal && after != null && current == after) {
          // The import is on disk: the old photos are waste, but an old
          // file the new folder lacks is kept (an orphan costs a little).
          await _merge(from: old, into: photos, kept: kept);
        } else if (hasJournal && current != null && current == before) {
          // The old collection is on disk: its photos come back. The
          // imported ones (nothing else wrote there) are kept aside.
          await kept.create(recursive: true);
          await _merge(from: photos, into: kept, kept: kept);
          await old.rename(photos.path);
        } else {
          // No journal (the import finished) or a stale one: the folder in
          // use wins, and nothing is lost.
          await _merge(from: old, into: photos, kept: kept);
        }
      }
      if (hasJournal) await journal.delete();
      await _tidyKept(photos, kept);
    } catch (_) {
      // Best effort: the side folders stay and nothing is deleted.
    }
  }

  /// Moves every file of [from] into [into] and removes [from]. A file whose
  /// name [into] already has goes to [kept] instead.
  static Future<void> _merge({
    required Directory from,
    required Directory into,
    required Directory kept,
  }) async {
    final names = await namesIn(into);
    await for (final f in from.list()) {
      final name = nameOf(f);
      // What is not a photo file is not ours to delete either: kept aside.
      if (f is File && names.add(name)) {
        await f.rename('${into.path}/$name');
      } else {
        await _keepAside(f, name, kept);
      }
    }
    await from.delete();
  }

  /// Moves [e] to a free name in [kept].
  static Future<void> _keepAside(
    FileSystemEntity e,
    String name,
    Directory kept,
  ) async {
    await kept.create(recursive: true);
    final used = await namesIn(kept);
    var target = name;
    for (var n = 2; used.contains(target); n++) {
      target = '$n-$name';
    }
    await e.rename('${kept.path}/$target');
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

  /// Saves a file where the user says ([saveBackupFile]).
  final Future<bool> Function(File file) saveFile;

  /// Lets the user pick a backup file, or returns null if they cancel. Tests
  /// pass a fake.
  final Future<File?> Function() pickFile;

  /// Called when the app is done with a picked file: the picker's copy goes.
  final Future<void> Function(File file) discardPicked;

  /// What was chosen on a system screen before this start of the app
  /// ([takeLatePick]).
  final Future<LatePick?> Function() takeLate;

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
      'mukihylly-backup-${formatDay(day)}.mkh';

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
  /// built off the UI thread. Throws a [BackupException] when the collection
  /// cannot be read or the phone is full, and the [FileSystemException] for
  /// any other file error: that one is not about a file the user knows of.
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
    } on FileSystemException catch (e) {
      if (isPhoneFull(e)) {
        throw const BackupException(BackupProblem.phoneFull);
      }
      rethrow;
    }
  }

  /// Writes a backup with [export] and hands it to the share sheet. Throws as
  /// [export] does if the file cannot be written. The date is kept only
  /// when the file was sent somewhere. Returns that: false when the share
  /// sheet was closed without a choice.
  Future<bool> exportAndShare() => _exportTo(shareFile);

  /// The same, to a place the user picks on the "save as" screen.
  Future<bool> exportAndSave() => _exportTo(saveFile);

  Future<bool> _exportTo(Future<bool> Function(File file) send) async {
    // Read before the document is taken: what is marked while the file is
    // built or written is not in it.
    final covered = status?.unsaved;
    final sent = await send(await export());
    if (sent) status?.noteFileMade(covered: covered);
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
  /// of the file in [preview]. The file is checked again first. It is unpacked
  /// next to the set-aside collections and then swapped in, so an error changes
  /// nothing. Returns what was replaced: [restoreSetAside] of it is the Undo.
  /// Throws a [BackupException].
  Future<SetAsideCollection> apply(BackupPreview preview) async {
    final replaced = await _exclusive(() => _apply(preview));
    // The imported collection may point at a file of the other format (a pack
    // made while a photo was being converted): repair that, then convert what
    // is left. Neither throws.
    final m = migrator;
    if (m != null) {
      await m.heal();
      unawaited(m.run());
    }
    return replaced;
  }

  /// Puts the set-aside collection [aside] back (see
  /// [CollectionStore.restoreSetAside]), one job at a time with an import or
  /// an export, then repairs photo links as an import does. Throws if it
  /// cannot be done; then nothing changed.
  Future<void> restoreSetAside(SetAsideCollection aside) async {
    if (busy) throw const BackupException(BackupProblem.unreadable);
    busy = true;
    try {
      await _exclusive(() async {
        // A side folder of an import that was cut off belongs to the current
        // collection: it goes back before that one is set aside.
        await _recoverNow(await documents());
        final phone = store.value.settings;
        await store.restoreSetAside(aside);
        store.updateSettings((s) => s.keepingEarned(phone));
        await store.flush();
      });
      // Still busy, as an import is: a file picked late asks its question only
      // when this is done.
      final m = migrator;
      if (m != null) {
        await m.heal();
        unawaited(m.run());
      }
    } finally {
      busy = false;
    }
  }

  /// Deletes the kept collection [aside] for good (see
  /// [CollectionStore.deleteKept]), one job at a time with an import or an
  /// export. Throws if it cannot be done; then nothing changed.
  Future<void> deleteKept(SetAsideCollection aside) async {
    if (busy) throw const BackupException(BackupProblem.unreadable);
    busy = true;
    try {
      await _exclusive(() => store.deleteKept(aside));
    } finally {
      busy = false;
    }
  }

  /// [recoverImport] while the app runs: no photo is saved meanwhile. Throws
  /// when the side folder is still there: after a swap its photos would go to
  /// the wrong collection.
  static Future<void> _recoverNow(Directory documents) =>
      PhotoStore.alone(documents.path, () async {
        await recoverImport(documents, atStart: false);
        if ((await namesIn(documents)).contains('$_photosFolder.old')) {
          throw const FileSystemException('An old import is not finished');
        }
      });

  Future<SetAsideCollection> _apply(BackupPreview preview) async {
    // Nothing can be written: the photos are not touched either.
    if (store.readOnly) throw const BackupException(BackupProblem.unreadable);
    final documents = await this.documents();
    final path = preview.path;
    final staged = await store.file.staged();
    final photosPath = CollectionFile.photosOf(staged).path;
    final newRefsPath = CollectionFile.refsOf(staged).path;
    final refsPath = PersonalRefs.fileIn(documents.path).path;
    // Only while the copy is read can an error be about its file.
    var reading = false;
    try {
      // What is left of another copy would end up in this one.
      if (!await store.file.clearStaged()) {
        throw const FileSystemException('An unpacked copy cannot be removed');
      }
      reading = true;
      final document = await _run(() => _stagePhotos(path, photosPath));
      final state = _keepingPhone(_decodeChecked(document), document);
      await _run(() => _stageRefs(path, refsPath, newRefsPath));
      reading = false;
      // A side folder left by an import of an earlier version that was cut off
      // belongs to the current collection: it goes back first.
      await _recoverNow(documents);
      return await store.replaceAll(state);
    } on BackupException {
      await store.file.clearStaged();
      rethrow;
    } catch (e) {
      // When the swap began and broke off, the next start needs the copy.
      if (!store.readOnly) await store.file.clearStaged();
      throw BackupException(
        isPhoneFull(e)
            ? BackupProblem.phoneFull
            : reading
            ? BackupProblem.unreadable
            : BackupProblem.notReplaced,
      );
    }
  }

  CollectionState _decodeChecked(String document) {
    final state = store.decode(document);
    if (state == null) throw const BackupException(BackupProblem.badCollection);
    return state;
  }

  /// [state], read from [document], with what stays from this phone. "Lines
  /// and letters", when the copy was made before there was such a setting: who
  /// needs the Clear look keeps it. And "no" to the mug pictures, so who said
  /// it on this phone is not asked again, and what [AppSettings.keepingEarned]
  /// keeps.
  CollectionState _keepingPhone(CollectionState state, String document) {
    final phone = store.value.settings;
    final settings = (jsonDecode(document) as Map)['settings'];
    final hasLook = settings is Map && settings.containsKey('clear');
    return CollectionState(
      entries: state.entries,
      settings: state.settings
          .keepingEarned(phone)
          .copyWith(
            clear: hasLook ? null : phone.clear,
            picturesOfferDismissed:
                state.settings.picturesOfferDismissed ||
                phone.picturesOfferDismissed,
          ),
      loaded: state.loaded,
      unknown: state.unknown,
    );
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
  // Only photos of mugs in the document: a file that stayed behind when its mug
  // was removed is not shared. By mug id, so the other format and side files of
  // a photo come along.
  final ids = photoIdsIn(document);
  final photos = Directory(photosPath);
  if (await photos.exists()) {
    final files = [
      await for (final f in photos.list())
        if (f is File &&
            ids.contains(photoIdOf(f.uri.pathSegments.last)) &&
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

/// Runs in an isolate: writes the scan references that go with the pack at
/// [packPath] to [newPath]: its own when it has them and they may replace the
/// phone's at [refsPath], else a copy of the phone's. The phone's own then
/// always leave with their collection, and come back with it.
Future<void> _stageRefs(
  String packPath,
  String refsPath,
  String newPath,
) async {
  final current = File(refsPath);
  var bytes = await _refsOf(packPath);
  if (bytes == null || !await PersonalRefs.mayReplace(current, bytes)) {
    try {
      bytes = await current.readAsBytes();
    } on PathNotFoundException {
      return;
    }
  }
  final tmp = File('$newPath.tmp');
  await tmp.writeAsBytes(bytes, flush: true);
  await tmp.rename(newPath);
}

/// The scan references in the pack at [packPath], or null when it has none
/// that can be read: a help for the scan, not part of the mugs. The most bytes
/// read is the size 500 mugs with 3 references each would take, twice over.
Future<Uint8List?> _refsOf(String packPath) async {
  try {
    final reader = await PackReader.open(File(packPath));
    final length = reader.lengthOf(BackupService.refsEntry);
    if (length == null || length > 8 * 1024 * 1024) return null;
    return await reader.readBytes(BackupService.refsEntry);
  } on FormatException {
    return null;
  }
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
    throw BackupException(
      await PackReader.startsLikeOne(File(path))
          ? BackupProblem.damaged
          : BackupProblem.notAPack,
    );
  } on FileSystemException {
    throw const BackupException(BackupProblem.unreadable);
  }
  // Entries of a pack made by the app never share bytes: a file whose entries
  // add up to more than it holds would write far more than it is (a full disk).
  final total = await File(path).length();
  final claimed = reader.entries.fold<int>(0, (sum, e) => sum + e.length);
  if (claimed > total) throw const BackupException(BackupProblem.damaged);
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
  try {
    await stage.delete(recursive: true);
  } on PathNotFoundException {
    // As it should be.
  }
  await stage.create(recursive: true);
  try {
    for (final name in reader.names.where(BackupService.isPhotoEntry)) {
      final file = File(
        '$stagePath/${name.substring(BackupService.photoPrefix.length)}',
      );
      final sink = file.openWrite();
      try {
        await sink.addStream(reader.openRead(name));
      } catch (_) {
        try {
          await sink.close();
        } catch (_) {
          // Says only "closed": the first error says why (a full phone).
        }
        rethrow;
      }
      await sink.close();
      // On the disk itself before the phone's own photos move away.
      final written = await file.open(mode: FileMode.append);
      try {
        await written.flush();
      } finally {
        await written.close();
      }
    }
  } on FormatException {
    await stage.delete(recursive: true);
    throw const BackupException(BackupProblem.damaged);
  }
  return read.document;
}
