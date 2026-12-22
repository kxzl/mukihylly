import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'personal_refs.dart';

/// The user's data on disk: one JSON file, `<documents>/user_data.json`.
///
/// A file the app could not use is moved, never deleted, to the folder
/// `<documents>/set_aside/` as `user_data.json.bad` (then `.bad.2`, `.bad.3`).
/// The backup rules include that folder, and Settings offers to restore it.
///
/// Each set-aside collection owns its photos: `user_data.json.bad.2` has the
/// folder `photos.bad.2` next to it, so nothing done to `photos/` can touch
/// them. The two steps that move photos are safe to kill anywhere, because the
/// next start ([finishRestore], then [settlePhotos]) goes on from what it
/// finds:
///
/// - **Set aside:** (1) the collection file is renamed into the folder. (2) Its
///   photos go to `photos.bad.N.part`, one rename each; a photo the current
///   collection uses too is copied. (3) `.part` is renamed to `photos.bad.N`.
///   A collection with no `photos.bad.N` is one where step 3 never happened
///   (or one set aside by an older app version): steps 2 and 3 run again.
/// - **Restore** N, the current one becomes M: (1) `restore.json` names both.
///   (2) `user_data.json` to `user_data.json.bad.M`. (3) `photos/` to
///   `photos.bad.M`. (4) `photos.bad.N` to `photos/`. (5)
///   `user_data.json.bad.N` to `user_data.json`. (6) `restore.json` is
///   deleted. While it exists the restore is finished, never undone; each step
///   is one rename and is skipped when its source has already moved.
/// - **Bring a copy back** is the same swap. The copy is first unpacked as
///   `user_data.json.new` with `photos.new` ([stage]): not a set-aside
///   collection, and deleted at the next start if the swap never began.
/// - **Undo** of that is the same swap again, the other way. So that the space
///   comes back, the replaced collection is then not kept for ever: in step 6
///   `restore.json` becomes `undo.bad.M.json` ("undo mark"), and [tidy] deletes
///   the collection [undoKept] later. An older app version does not know the
///   mark: to it this is a set-aside collection like any other. The mark holds
///   the hash of its collection file, so it never speaks for another one.
///
/// The user's own scan references (`personal_refs.bin`) move along when the
/// copy brings its own: `personal_refs.bin.bad.M` next to the photos folder.
///
/// When a step fails without a kill, the session writes nothing
/// (`CollectionStore.readOnly`) and the next start tries again.
class CollectionFile {
  /// [documents] gives the app documents folder.
  const CollectionFile(this.documents, {this.beforeStep});

  final Future<Directory> Function() documents;

  /// Called before each change on disk of a set-aside or a restore. A test
  /// throws from it to stop there, as a killed app would.
  final void Function()? beforeStep;

  /// The folder inside the documents folder that holds set-aside files.
  static const String setAsideFolder = 'set_aside';

  /// How long the collection that a copy replaced is kept for Undo.
  static const Duration undoKept = Duration(days: 30);

  static final RegExp _setAsideName = RegExp(r'^user_data\.json\.bad(\.\d+)?$');

  /// The collection of a copy that waits to be swapped in.
  static const String _stagedName = 'user_data.json.new';

  static final RegExp _undoName = RegExp(r'^undo\.bad(\.\d+)?\.json$');

  Future<File> _file() async =>
      File('${(await documents()).path}/user_data.json');

  Future<Directory> _setAsideDir() async =>
      Directory('${(await documents()).path}/$setAsideFolder');

  /// The stored text, or null if there is no file. Throws a [FormatException]
  /// when the bytes are not UTF-8 (the file is damaged) and a
  /// [FileSystemException] when it cannot be read at all (an I/O error, which
  /// may pass).
  Future<String?> read() async {
    final file = await _file();
    final List<int> bytes;
    try {
      bytes = await file.readAsBytes();
    } on PathNotFoundException {
      return null;
    }
    return utf8.decode(bytes);
  }

  /// Replaces the stored text. It goes to a second file first, which is then
  /// renamed, so an interrupted write never leaves half a file.
  Future<void> write(String text) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final part = File('${file.path}.part');
    await part.writeAsString(text, flush: true);
    await part.rename(file.path);
  }

  /// The photos folder of the set-aside collection file [aside].
  static Directory photosOf(File aside) =>
      Directory('${aside.parent.path}/photos${_suffixOf(aside)}');

  /// The scan references that belong to [aside], if any.
  static File refsOf(File aside) =>
      File('${aside.parent.path}/${PersonalRefs.fileName}${_suffixOf(aside)}');

  static File _undoMarkOf(File aside) =>
      File('${aside.parent.path}/undo${_suffixOf(aside)}.json');

  /// `.bad.2` of `user_data.json.bad.2`.
  static String _suffixOf(File aside) =>
      _nameOf(aside).substring('user_data.json'.length);

  static String _nameOf(FileSystemEntity e) =>
      e.uri.pathSegments.lastWhere((s) => s.isNotEmpty);

  static Future<bool> _isThere(String path) async =>
      await FileSystemEntity.type(path) != FileSystemEntityType.notFound;

  /// A name in the set-aside folder that no collection uses.
  Future<File> freeSetAside() async {
    final dir = await _setAsideDir();
    await dir.create(recursive: true);
    var target = File('${dir.path}/user_data.json.bad');
    for (
      var n = 2;
      await _isThere(target.path) ||
          await _isThere(photosOf(target).path) ||
          await _isThere(refsOf(target).path);
      n++
    ) {
      target = File('${dir.path}/user_data.json.bad.$n');
    }
    return target;
  }

  /// Moves a file the app could not read into the set-aside folder, next to
  /// any earlier one, so the next write does not destroy it. Returns false when
  /// it could not be moved: the caller must then not write over it. Its photos
  /// follow with [settlePhotos]. Never throws.
  Future<bool> keepBad({DateTime? at}) async {
    try {
      final file = await _file();
      final target = (await freeSetAside()).path;
      beforeStep?.call();
      final moved = await file.rename(target);
      try {
        // The time it was set aside, which the automatic copy reads.
        await moved.setLastModified(at ?? DateTime.now());
      } catch (_) {
        // The time it was last written is close enough.
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Gives every set-aside collection that has no photos folder yet its own:
  /// the photos it names, and for the newest one also those no collection
  /// names (the names in a damaged file may be lost). Photos the current
  /// collection names stay in `photos/`. Returns false when that could not be
  /// finished: a new photo could then replace one of theirs. Never throws.
  Future<bool> settlePhotos() async {
    try {
      final waiting = [
        for (final f in (await _listSetAside()).reversed)
          if (!await photosOf(f).exists()) f,
      ];
      if (waiting.isEmpty) return true;
      final current = await _file();
      final photos = Directory('${current.parent.path}/photos');
      final used = await _photoIdsOf(current);
      final named = [for (final f in waiting) await _photoIdsOf(f)];
      final files = await photos.exists()
          ? await photos.list().toList()
          : <FileSystemEntity>[];
      for (var i = 0; i < waiting.length; i++) {
        final folder = photosOf(waiting[i]);
        final part = Directory('${folder.path}.part');
        beforeStep?.call();
        await part.create(recursive: true);
        for (final f in files.toList()) {
          final name = _nameOf(f);
          final id = photoIdOf(name);
          final newest = i == waiting.length - 1;
          if (!named[i].contains(id) && (!newest || used.contains(id))) {
            continue;
          }
          final shared =
              used.contains(id) ||
              named.skip(i + 1).any((ids) => ids.contains(id));
          if (!shared) {
            beforeStep?.call();
            await f.rename('${part.path}/$name');
            files.remove(f);
          } else if (f is File) {
            beforeStep?.call();
            await f.copy('${part.path}/$name');
          }
        }
        beforeStep?.call();
        await part.rename(folder.path);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<Set<String>> _photoIdsOf(File file) async {
    try {
      return photoIdsIn(
        utf8.decode(await file.readAsBytes(), allowMalformed: true),
      );
    } on PathNotFoundException {
      return const {};
    }
  }

  Future<File> _restoreJournal() async =>
      File('${(await _setAsideDir()).path}/restore.json');

  /// The file that a copy's collection is unpacked to; its photos go to
  /// [photosOf] it and its scan references to [refsOf] it. [restore] swaps it
  /// in like a set-aside one.
  Future<File> staged() async =>
      File('${(await _setAsideDir()).path}/$_stagedName');

  /// Writes [text] as the [staged] collection.
  Future<File> stage(String text) async {
    final file = await staged();
    // Without a photos folder the swap would leave `photos/` where it is.
    beforeStep?.call();
    await photosOf(file).create(recursive: true);
    beforeStep?.call();
    return file.writeAsString(text, flush: true);
  }

  /// Deletes what [stage] left, unless a swap that needs it is open. Never
  /// throws.
  Future<void> clearStaged() async {
    try {
      if (await (await _restoreJournal()).exists()) return;
      final file = await staged();
      await _delete(file);
      await _delete(File('${refsOf(file).path}.tmp'));
      await _delete(refsOf(file));
      await _delete(photosOf(file));
    } catch (_) {
      // The next start tries again.
    }
  }

  Future<void> _delete(FileSystemEntity e) async {
    if (!await e.exists()) return;
    beforeStep?.call();
    await e.delete(recursive: true);
  }

  /// Swaps the set-aside (or [staged]) collection [aside] and its photos with
  /// the current ones, which are set aside instead, as [to]. `user_data.json`
  /// must be up to date. With [undoAt], the replaced collection is kept for
  /// [undoKept] from then, else for good.
  /// Throws, changing nothing, when the swap cannot begin. Returns false when
  /// it began but could not be finished ([finishRestore] does it at the next
  /// start).
  Future<bool> restore(File aside, {required File to, DateTime? undoAt}) async {
    // Swapped or deleted since it was listed: there is nothing to put back.
    if (!await aside.exists()) {
      throw FileSystemException('Not set aside any more', aside.path);
    }
    final journal = await _restoreJournal();
    final part = File('${journal.path}.part');
    await part.writeAsString(
      jsonEncode({
        'from': _nameOf(aside),
        'to': _nameOf(to),
        if (undoAt != null) ...{
          'undoAt': undoAt.toIso8601String(),
          'sha256': await _hashOf(await _file()),
        },
      }),
      flush: true,
    );
    beforeStep?.call();
    await part.rename(journal.path);
    return finishRestore();
  }

  static Future<String> _hashOf(File file) async =>
      '${sha256.convert(await file.readAsBytes())}';

  static _Journal? _parseJournal(List<int> bytes) {
    try {
      final json = jsonDecode(utf8.decode(bytes));
      if (json case {'from': final String from, 'to': final String to}
          when (from == _stagedName || _setAsideName.hasMatch(from)) &&
              _setAsideName.hasMatch(to)) {
        final at = json['undoAt'];
        final hash = json['sha256'];
        return (
          from: from,
          to: to,
          undoAt: at is String ? DateTime.tryParse(at) : null,
          hash: hash is String ? hash : null,
        );
      }
    } on FormatException {
      // Not a journal.
    }
    return null;
  }

  /// Until when the set-aside collection [aside] is kept for Undo, or null
  /// when it is kept for good (no undo mark, or a mark of another file).
  Future<DateTime?> keptUntil(File aside) async {
    try {
      final mark = _undoMarkOf(aside);
      if (!await mark.exists()) return null;
      final parsed = _parseJournal(await mark.readAsBytes());
      final at = parsed?.undoAt;
      if (at == null || parsed!.hash != await _hashOf(aside)) return null;
      return at.add(undoKept);
    } catch (_) {
      return null;
    }
  }

  /// Gives space back at a start, when no swap is open: a copy that was
  /// unpacked and never swapped in, and, with [endUndo], the collections whose
  /// time for Undo is over (the day after [keptUntil]). Never throws; what is
  /// left is deleted at a later start.
  Future<void> tidy({required DateTime now, required bool endUndo}) async {
    await clearStaged();
    if (!endUndo) return;
    try {
      final dir = await _setAsideDir();
      if (!await dir.exists()) return;
      final files = {
        await for (final f in dir.list())
          if (f is File) _nameOf(f): f,
      };
      for (final MapEntry(key: name, value: mark) in files.entries) {
        if (!_undoName.hasMatch(name)) continue;
        final suffix = name.substring(
          'undo'.length,
          name.length - '.json'.length,
        );
        final aside = File('${dir.path}/user_data.json$suffix');
        // Asked of the list: `exists` says no when the disk cannot answer.
        if (files.containsKey(_nameOf(aside))) {
          final until = await keptUntil(aside);
          // Not known: kept for good.
          if (until == null) continue;
          final end = DateTime(until.year, until.month, until.day + 1);
          if (now.isBefore(end)) continue;
          await _delete(aside);
        }
        // The collection file goes first: without it these are waste.
        await _delete(photosOf(aside));
        await _delete(refsOf(aside));
        await _delete(mark);
      }
    } catch (_) {
      // Best effort.
    }
  }

  /// Finishes a [restore] that was cut off. True when none is open (any more).
  /// Never throws. Call it before the collection is read.
  Future<bool> finishRestore() async {
    try {
      final journal = await _restoreJournal();
      if (!await journal.exists()) return true;
      final dir = journal.parent.path;
      final current = await _file();
      final names = _parseJournal(await journal.readAsBytes());
      if (names == null) {
        // Damaged. With a collection in place the swap had not begun, or only
        // the journal was left to delete: the start goes on without it.
        if (!await current.exists()) return false;
        await journal.rename('$dir/restore.json.bad');
        return true;
      }
      final from = File('$dir/${names.from}');
      final to = File('$dir/${names.to}');
      if (await from.exists() && await current.exists()) {
        beforeStep?.call();
        await current.rename(to.path);
      }
      final fromPhotos = photosOf(from);
      if (await fromPhotos.exists()) {
        // Until this folder has moved, `photos/` is the other collection's.
        final photos = Directory('${current.parent.path}/photos');
        final toPhotos = photosOf(to);
        if (!await photos.exists()) {
          beforeStep?.call();
          await toPhotos.create();
        } else if (!await toPhotos.exists()) {
          beforeStep?.call();
          await photos.rename(toPhotos.path);
        } else {
          // A photo was saved between the two renames: kept with the others.
          var more = '${toPhotos.path}/more';
          while (await _isThere(more)) {
            more = '$more+';
          }
          await photos.rename(more);
        }
        beforeStep?.call();
        await fromPhotos.rename(photos.path);
      }
      final fromRefs = refsOf(from);
      if (await fromRefs.exists()) {
        final refs = PersonalRefs.fileIn(current.parent.path);
        final toRefs = refsOf(to);
        if (await refs.exists() && !await toRefs.exists()) {
          beforeStep?.call();
          await refs.rename(toRefs.path);
        }
        beforeStep?.call();
        await fromRefs.rename(refs.path);
      }
      if (await from.exists()) {
        beforeStep?.call();
        await from.rename(current.path);
      }
      // The name [from] is free again: its undo mark must not outlive it.
      await _delete(_undoMarkOf(from));
      beforeStep?.call();
      if (names.undoAt == null) {
        await journal.delete();
      } else {
        await journal.rename(_undoMarkOf(to).path);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The set-aside files, newest first. Empty when there are none or the
  /// folder cannot be read.
  Future<List<File>> setAside() async {
    try {
      return await _listSetAside();
    } catch (_) {
      return const [];
    }
  }

  Future<List<File>> _listSetAside() async {
    final dir = await _setAsideDir();
    if (!await dir.exists()) return const [];
    final files = [
      await for (final f in dir.list())
        if (f is File && _setAsideName.hasMatch(_nameOf(f))) f,
    ];
    final times = {for (final f in files) f.path: await f.lastModified()};
    files.sort((a, b) => times[b.path]!.compareTo(times[a.path]!));
    return files;
  }

  /// When each set-aside file was set aside. The automatic copy keeps a
  /// copy made on or before each of these days.
  Future<List<DateTime>> setAsideTimes() async {
    final times = <DateTime>[];
    for (final f in await setAside()) {
      try {
        times.add(await f.lastModified());
      } catch (_) {
        // Gone meanwhile.
      }
    }
    return times;
  }
}

typedef _Journal = ({String from, String to, DateTime? undoAt, String? hash});

/// The mug id of a photo file [name]: everything before the first dot, so any
/// format and any side file of the photo counts. Lowercase, because a file
/// system may ignore case.
String photoIdOf(String name) => name.split('.').first.toLowerCase();

final RegExp _photoLink = RegExp(r'photos\\?/([^"\\/.]+)\.');

/// The mug ids of all photo paths in the collection document [text]. Works on
/// the text, so a damaged file or one from a newer app still tells.
Set<String> photoIdsIn(String text) => {
  for (final m in _photoLink.allMatches(text)) m.group(1)!.toLowerCase(),
};
