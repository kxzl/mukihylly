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
///   the collection when [undoKept] is over and the phone has something as
///   good. An older app version does not know the mark: to it this is a
///   set-aside collection like any other. The mark holds the hash of its
///   collection file, so it never speaks for another one.
/// - **Delete these** ([deleteKept]) deletes one such collection because the
///   user said so, as [tidy] does: its collection file is renamed to
///   `gone.bad.M.json`, and is no collection from there on. The next start
///   deletes what a stop after that leaves. Without that file nothing goes: a
///   collection that is not there may have been put back by an older app
///   version, which left its photos here.
///
/// The user's own scan references (`personal_refs.bin`) move along with a
/// collection that is kept for Undo: `personal_refs.bin.bad.M` next to the
/// photos folder.
///
/// When a step fails without a kill, the session writes nothing
/// (`CollectionStore.readOnly`) and the next start tries again.
///
/// Whether a file is there is always read from a listing of its folder, which
/// throws when the disk cannot answer. `exists` says no then, and a step that
/// believes it writes over a collection.
class CollectionFile {
  /// [documents] gives the app documents folder.
  const CollectionFile(this.documents, {this.beforeStep});

  final Future<Directory> Function() documents;

  /// Called before each change on disk of a set-aside or a restore. A test
  /// throws from it to stop there, as a killed app would.
  final void Function()? beforeStep;

  /// The folder inside the documents folder that holds set-aside files.
  static const String setAsideFolder = 'set_aside';

  /// How long the collection that a copy replaced is kept for Undo, at least
  /// (see [tidy]).
  static const Duration undoKept = Duration(days: 30);

  /// The most days one start adds to the time a collection was kept: a clock
  /// that is a little ahead counts for no more than this.
  static const Duration _mostPerStart = Duration(days: 7);

  /// How long the app itself must have counted. One wrong start more than
  /// [undoKept], so that time is never shorter for it.
  static const Duration _mustCount = Duration(days: 37);

  static const String _fileName = 'user_data.json';
  static const String _photosName = 'photos';
  static const String _journalName = 'restore.json';

  static final RegExp _setAsideName = RegExp(r'^user_data\.json\.bad(\.\d+)?$');

  /// The collection of a copy that waits to be swapped in.
  static const String _stagedName = 'user_data.json.new';

  static final RegExp _undoName = RegExp(r'^undo\.bad(\.\d+)?\.json$');

  static final RegExp _goneName = RegExp(r'^gone(\.bad(\.\d+)?)\.json$');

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

  static File _goneOf(File aside) =>
      File('${aside.parent.path}/gone${_suffixOf(aside)}.json');

  /// `.bad.2` of `user_data.json.bad.2`.
  static String _suffixOf(File aside) =>
      _nameOf(aside).substring('user_data.json'.length);

  static String _nameOf(FileSystemEntity e) =>
      e.uri.pathSegments.lastWhere((s) => s.isNotEmpty);

  /// The names in [dir], none when it is not there. Throws when that cannot be
  /// read.
  static Future<Set<String>> _namesIn(Directory dir) async {
    try {
      return {await for (final e in dir.list()) _nameOf(e)};
    } on PathNotFoundException {
      return {};
    }
  }

  /// A name in the set-aside folder that no collection uses.
  Future<File> freeSetAside() async {
    final dir = await _setAsideDir();
    await dir.create(recursive: true);
    final used = await _namesIn(dir);
    var suffix = '.bad';
    for (
      var n = 2;
      used.contains('gone$suffix.json') ||
          [
            _fileName,
            _photosName,
            PersonalRefs.fileName,
          ].any((name) => used.contains('$name$suffix'));
      n++
    ) {
      suffix = '.bad.$n';
    }
    return File('${dir.path}/$_fileName$suffix');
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
      final aside = await _namesIn(await _setAsideDir());
      final waiting = [
        for (final f in (await _listSetAside()).reversed)
          if (!aside.contains(_nameOf(photosOf(f)))) f,
      ];
      if (waiting.isEmpty) return true;
      final current = await _file();
      final photos = Directory('${current.parent.path}/photos');
      final used = await _photoIdsOf(current);
      final named = [for (final f in waiting) await _photoIdsOf(f)];
      final files = <FileSystemEntity>[];
      try {
        await photos.list().forEach(files.add);
      } on PathNotFoundException {
        // No photo was ever saved.
      }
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
      File('${(await _setAsideDir()).path}/$_journalName');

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

  /// Deletes what [stage] left, unless a swap that needs it is open. False when
  /// something may still be there: it must not end up in the next copy. Never
  /// throws.
  Future<bool> clearStaged() async {
    try {
      final file = await staged();
      final names = await _namesIn(file.parent);
      if (names.contains(_journalName)) return false;
      for (final e in [
        file,
        File('${refsOf(file).path}.tmp'),
        refsOf(file),
        photosOf(file),
      ]) {
        if (names.contains(_nameOf(e))) await _delete(e);
      }
      return true;
    } catch (_) {
      // The next start tries again.
      return false;
    }
  }

  Future<void> _delete(FileSystemEntity e) async {
    beforeStep?.call();
    try {
      await e.delete(recursive: true);
    } on PathNotFoundException {
      // Gone already.
    }
  }

  /// Swaps the set-aside (or [staged]) collection [aside] and its photos with
  /// the current ones, which are set aside instead, as [to]. `user_data.json`
  /// must be up to date. With [undoAt], the replaced collection is kept for
  /// [undoKept] from then, else for good; [byUndo] is kept with it (see
  /// [UndoMark]).
  /// Throws, changing nothing, when the swap cannot begin. Returns false when
  /// it began but could not be finished ([finishRestore] does it at the next
  /// start).
  Future<bool> restore(
    File aside, {
    required File to,
    DateTime? undoAt,
    bool byUndo = false,
  }) async {
    final names = await _namesIn(await _setAsideDir());
    // Swapped or deleted since it was listed: there is nothing to put back.
    if (!names.contains(_nameOf(aside))) {
      throw FileSystemException('Not set aside any more', aside.path);
    }
    if (names.contains(_nameOf(to))) {
      throw FileSystemException('The name is in use', to.path);
    }
    final root = await documents();
    final here = await _namesIn(root);
    // Everything that needs space comes before the journal: from there on the
    // swap has to be finished, also on a full phone.
    if (!here.contains(_photosName)) {
      beforeStep?.call();
      await Directory('${root.path}/$_photosName').create();
    }
    final journal = await _restoreJournal();
    final part = File('${journal.path}.part');
    await part.writeAsString(
      jsonEncode({
        'from': _nameOf(aside),
        'to': _nameOf(to),
        if (undoAt != null) ...{
          'undoAt': undoAt.toIso8601String(),
          'byUndo': byUndo,
          'sha256': await _hashOf(await _file()),
          'refs': here.contains(PersonalRefs.fileName),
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
        final refs = json['refs'];
        final byUndo = json['byUndo'];
        final seen = json['seen'];
        final counted = json['counted'];
        return (
          from: from,
          to: to,
          undoAt: at is String ? DateTime.tryParse(at) : null,
          hash: hash is String ? hash : null,
          refs: refs is bool ? refs : null,
          byUndo: byUndo is bool ? byUndo : from != _stagedName,
          seen: seen is String ? DateTime.tryParse(seen) : null,
          counted: Duration(minutes: counted is int ? counted : 0),
        );
      }
    } on FormatException {
      // Not a journal.
    }
    return null;
  }

  /// The undo mark of the set-aside collection [aside], or null when it is
  /// kept for good (no mark, or a mark of another file).
  Future<UndoMark?> undoMark(File aside) async {
    try {
      final parsed = await _readMark(aside);
      return parsed == null
          ? null
          : (at: parsed.undoAt!, byUndo: parsed.byUndo);
    } catch (_) {
      return null;
    }
  }

  static Future<_Journal?> _readMark(File aside) async {
    final List<int> bytes;
    try {
      bytes = await _undoMarkOf(aside).readAsBytes();
    } on PathNotFoundException {
      return null;
    }
    final parsed = _parseJournal(bytes);
    if (parsed?.undoAt == null || parsed!.hash != await _hashOf(aside)) {
      return null;
    }
    return parsed;
  }

  /// Gives space back at a start, when no swap is open: a copy that was
  /// unpacked and never swapped in, and the collections kept for Undo that
  /// nobody can need any more.
  ///
  /// Such a collection may be the best the user has left, so it goes only when
  /// for [_mustCount] in a row the collection in use held as much as it does:
  /// as many of everything [measure] counts, and as many photos. That time is
  /// counted from start to start, at most [_mostPerStart] each, and begins
  /// again when the clock went back or jumped more than [undoKept] ahead. While
  /// anything here is damaged or cannot be read, no collection goes.
  ///
  /// [measure] counts what is in a collection document, null when it is not
  /// one. Never throws; what is left is deleted at a later start.
  Future<void> tidy({
    required DateTime now,
    required List<int>? Function(String document) measure,
  }) async {
    await clearStaged();
    try {
      final dir = await _setAsideDir();
      final names = await _namesIn(dir);
      // Left of a delete that was cut off.
      for (final gone in names.map(_goneName.firstMatch).nonNulls) {
        final aside = File('${dir.path}/$_fileName${gone[1]}');
        try {
          // An older app version may have set another one aside as that name.
          if (names.contains(_nameOf(aside))) {
            await _delete(_goneOf(aside));
          } else {
            await _deleteWaste(aside, names);
          }
        } catch (_) {
          // A later start tries again.
        }
      }
      File asideOf(String mark) => File(
        '${dir.path}/$_fileName'
        '${mark.substring('undo'.length, mark.length - '.json'.length)}',
      );
      final marks = [
        for (final name in names.where(_undoName.hasMatch))
          if (names.contains(_nameOf(asideOf(name)))) name,
      ];
      if (marks.isEmpty) return;
      final current = await _file();
      final here = await _contents(
        current,
        Directory('${current.parent.path}/$_photosName'),
        measure,
      );
      if (here == null) return;
      final kept = <String, List<int>>{};
      for (final name in names.where(_setAsideName.hasMatch)) {
        final aside = File('${dir.path}/$name');
        final its = await _contents(aside, photosOf(aside), measure);
        if (its == null) return;
        kept[name] = its;
      }
      for (final name in marks) {
        final aside = asideOf(name);
        final its = kept[_nameOf(aside)]!;
        try {
          var enough = true;
          for (var i = 0; i < its.length; i++) {
            if (here[i] < its[i]) enough = false;
          }
          if (!await _over(aside, now, enough: enough)) continue;
          await _discard(aside);
          await _deleteWaste(aside, names);
        } catch (_) {
          // This one stays; a later start tries again.
        }
      }
    } catch (_) {
      // Not everything can be read: nothing goes.
    }
  }

  /// The first step of deleting the kept collection [aside]: from here on it
  /// is waste, and can never be brought back in part.
  Future<void> _discard(File aside) async {
    beforeStep?.call();
    await aside.rename(_goneOf(aside).path);
  }

  /// Deletes what belonged to [aside] after [_discard]. The file that says so
  /// goes last. [names] is what the set-aside folder held before.
  Future<void> _deleteWaste(File aside, Set<String> names) async {
    final mark = _undoMarkOf(aside);
    for (final e in [
      photosOf(aside),
      refsOf(aside),
      File('${mark.path}.part'),
      mark,
    ]) {
      if (names.contains(_nameOf(e))) await _delete(e);
    }
    await _delete(_goneOf(aside));
  }

  /// Deletes the kept collection [aside] with its photos and scan references,
  /// because the user said so. Call it in the queue of saves and swaps. Throws,
  /// changing nothing, when it is not the one that was kept at [at], when
  /// [isSame] says no to its document, when it is still promised at [now]
  /// ([promiseEnd]), or when its file cannot be deleted. After that it is gone;
  /// what cannot be deleted then is left to [tidy].
  Future<void> deleteKept(
    File aside, {
    required DateTime at,
    required DateTime now,
    required bool Function(String document) isSame,
  }) async {
    final names = await _namesIn(await _setAsideDir());
    final mark = await _readMark(aside);
    if (names.contains(_journalName) ||
        mark == null ||
        mark.undoAt != at ||
        now.isBefore(promiseEnd(at)) ||
        !isSame(utf8.decode(await aside.readAsBytes()))) {
      throw FileSystemException('Not one to delete', aside.path);
    }
    await _discard(aside);
    try {
      await _deleteWaste(aside, names);
    } catch (_) {
      // The next start deletes the rest.
    }
  }

  /// When the promise for a collection kept at [at] is over: the last day,
  /// which the user is shown, is a whole one.
  static DateTime promiseEnd(DateTime at) {
    final until = at.add(undoKept);
    return DateTime(until.year, until.month, until.day + 1);
  }

  /// What the collection [file] with the photos in [folder] holds: what
  /// [measure] counts, then the photos that are really there. Null when it is
  /// missing or damaged.
  static Future<List<int>?> _contents(
    File file,
    Directory folder,
    List<int>? Function(String document) measure,
  ) async {
    final String text;
    try {
      text = utf8.decode(await file.readAsBytes());
    } on PathNotFoundException {
      return null;
    } on FormatException {
      return null;
    }
    final counts = measure(text);
    if (counts == null) return null;
    final there = {for (final name in await _namesIn(folder)) photoIdOf(name)};
    return [...counts, photoIdsIn(text).intersection(there).length];
  }

  /// Whether the time for Undo of [aside] is over at the start [now]. Counts
  /// the days since the last start in its mark, or begins again when the
  /// collection in use does not hold [enough].
  Future<bool> _over(File aside, DateTime now, {required bool enough}) async {
    final mark = await _readMark(aside);
    // Kept for good.
    if (mark == null) return false;
    final seen = mark.seen ?? mark.undoAt!;
    final gap = now.difference(seen);
    // A clock that jumps was wrong before or is wrong now.
    final counted = !enough || gap.isNegative || gap > undoKept
        ? Duration.zero
        : mark.counted + (gap < _mostPerStart ? gap : _mostPerStart);
    if (counted >= _mustCount && !now.isBefore(promiseEnd(mark.undoAt!))) {
      return true;
    }
    // Once a day is often enough.
    final sameDay =
        seen.year == now.year && seen.month == now.month && seen.day == now.day;
    if (!sameDay || gap.isNegative || counted < mark.counted) {
      final file = _undoMarkOf(aside);
      final json = jsonDecode(await file.readAsString()) as Map;
      final part = File('${file.path}.part');
      beforeStep?.call();
      await part.writeAsString(
        jsonEncode({
          ...json,
          'seen': now.toIso8601String(),
          'counted': counted.inMinutes,
        }),
        flush: true,
      );
      await part.rename(file.path);
    }
    return false;
  }

  /// Finishes a [restore] that was cut off. True when none is open (any more).
  /// Never throws. Call it before the collection is read.
  Future<bool> finishRestore() async {
    try {
      final journal = await _restoreJournal();
      final dir = journal.parent.path;
      // What is where, kept up to date below. Nothing is ever renamed onto a
      // name that is taken.
      final aside = await _namesIn(journal.parent);
      if (!aside.contains(_journalName)) return true;
      final current = await _file();
      final root = current.parent.path;
      final here = await _namesIn(current.parent);
      final names = _parseJournal(await journal.readAsBytes());
      if (names == null) {
        // Damaged. With a collection in place the swap had not begun, or only
        // the journal was left to delete: the start goes on without it.
        if (!here.contains(_fileName)) return false;
        await journal.rename('$dir/$_journalName.bad');
        return true;
      }
      final from = File('$dir/${names.from}');
      final to = File('$dir/${names.to}');
      if (aside.contains(names.from) && here.contains(_fileName)) {
        if (aside.contains(names.to)) return false;
        beforeStep?.call();
        await current.rename(to.path);
        here.remove(_fileName);
        aside.add(names.to);
      }
      final fromPhotos = photosOf(from);
      if (aside.contains(_nameOf(fromPhotos))) {
        // Until this folder has moved, `photos/` is the other collection's.
        final photos = Directory('$root/$_photosName');
        final toPhotos = photosOf(to);
        final moved = aside.contains(_nameOf(toPhotos));
        if (!here.contains(_photosName)) {
          if (!moved) {
            beforeStep?.call();
            await toPhotos.create();
          }
        } else if (!moved) {
          beforeStep?.call();
          await photos.rename(toPhotos.path);
        } else {
          // A photo was saved between the two renames: kept with the others.
          final used = await _namesIn(toPhotos);
          var more = 'more';
          while (used.contains(more)) {
            more = '$more+';
          }
          await photos.rename('${toPhotos.path}/$more');
        }
        beforeStep?.call();
        await fromPhotos.rename(photos.path);
      }
      final fromRefs = refsOf(from);
      final brings = aside.contains(_nameOf(fromRefs));
      final refs = PersonalRefs.fileIn(root);
      final toRefs = refsOf(to);
      // While [fromRefs] waits, those in use are the other collection's. After
      // it has moved, only the journal tells whose they are: had the other one
      // any, they are out of the way already or still to move.
      if (here.contains(PersonalRefs.fileName) &&
          !aside.contains(_nameOf(toRefs)) &&
          (brings || (names.refs ?? false))) {
        beforeStep?.call();
        await refs.rename(toRefs.path);
      }
      if (brings) {
        beforeStep?.call();
        await fromRefs.rename(refs.path);
      }
      if (aside.contains(names.from)) {
        beforeStep?.call();
        await from.rename(current.path);
        here.add(_fileName);
      }
      if (!here.contains(_fileName)) {
        // Neither is there, which no step leaves: something else took it. The
        // replaced collection stays, for good, and Settings offers it.
        await journal.rename('$dir/$_journalName.bad');
        return true;
      }
      // The name [from] is free again: its undo mark must not outlive it.
      final oldMark = _undoMarkOf(from);
      for (final e in [File('${oldMark.path}.part'), oldMark]) {
        if (aside.contains(_nameOf(e))) await _delete(e);
      }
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
    final files = <File>[];
    try {
      await for (final f in dir.list()) {
        if (f is File && _setAsideName.hasMatch(_nameOf(f))) files.add(f);
      }
    } on PathNotFoundException {
      return const [];
    }
    final times = {for (final f in files) f.path: await f.lastModified()};
    files.sort((a, b) => times[b.path]!.compareTo(times[a.path]!));
    return files;
  }

  /// When each set-aside file was set aside. The automatic copy keeps a
  /// copy made on or before each of these days, so this throws when it cannot
  /// tell: "none" would delete them.
  Future<List<DateTime>> setAsideTimes() async {
    final times = <DateTime>[];
    for (final f in await _listSetAside()) {
      times.add(await f.lastModified());
    }
    return times;
  }
}

/// When a collection was replaced, and whether the button "Undo" did it (else
/// a copy, or "Get them back", which takes an Undo back).
typedef UndoMark = ({DateTime at, bool byUndo});

/// `restore.json` and the undo mark it becomes. [refs] says whether the
/// collection that moves out had scan references; [seen] is the last start
/// that added to [counted] (see [CollectionFile.tidy]).
typedef _Journal = ({
  String from,
  String to,
  DateTime? undoAt,
  String? hash,
  bool? refs,
  bool byUndo,
  DateTime? seen,
  Duration counted,
});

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
