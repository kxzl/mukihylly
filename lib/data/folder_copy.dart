import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'backup_service.dart';
import 'backup_status.dart';

/// A folder the user picked in the system file picker.
class PickedFolder {
  const PickedFolder(this.uri, this.name);

  /// The persisted address of the folder (a content address on Android).
  final String uri;

  /// The name the picker showed, or null.
  final String? name;
}

/// Why a folder could not be used. [lost] means the permission is gone and the
/// user should pick the folder again.
class FolderCopyException implements Exception {
  const FolderCopyException(this.problem);

  final CopyProblem problem;

  @override
  String toString() => 'FolderCopyException($problem)';
}

/// What the phone lets the app do with a folder the user picked. Android does
/// it through the system file picker (SAF); iPhone has a stub until its own
/// version is built. Nothing here knows about an account: the phone's own
/// Drive, Dropbox or Nextcloud app does the upload.
abstract class FolderCopyPlatform {
  const FolderCopyPlatform();

  /// False where the app cannot do an automatic copy (the row is then hidden).
  bool get supported;

  /// Opens the system folder picker and keeps the permission across restarts.
  /// Returns null if the user cancels.
  Future<PickedFolder?> pickFolder();

  /// True while the app may still write to [uri].
  Future<bool> stillAllowed(String uri);

  /// The names of the files in [uri].
  Future<List<String>> list(String uri);

  /// Copies the file at [path] into [uri] as [name]. A file of that name is
  /// replaced only with [replace]; without it, no existing file is touched.
  /// Returns the name the new file got (a provider may change it), or null if
  /// that is not known. Throws [FolderCopyException].
  Future<String?> write(
    String uri,
    String name,
    String path, {
    required bool replace,
  });

  /// Deletes [name] in [uri]. Throws [FolderCopyException].
  Future<void> delete(String uri, String name);

  /// Gives the permission back.
  Future<void> release(String uri);
}

/// The stub for a phone with no folder picker support (iPhone for now, and
/// the tests that do not care).
class NoFolderCopy extends FolderCopyPlatform {
  const NoFolderCopy();

  @override
  bool get supported => false;

  @override
  Future<PickedFolder?> pickFolder() async => null;

  @override
  Future<bool> stillAllowed(String uri) async => false;

  @override
  Future<List<String>> list(String uri) async => const [];

  @override
  Future<String?> write(
    String uri,
    String name,
    String path, {
    required bool replace,
  }) async => throw const FolderCopyException(CopyProblem.failed);

  @override
  Future<void> delete(String uri, String name) async =>
      throw const FolderCopyException(CopyProblem.failed);

  @override
  Future<void> release(String uri) async {}
}

/// The Android version, through the `folder_copy` channel of `MainActivity`.
class ChannelFolderCopy extends FolderCopyPlatform {
  const ChannelFolderCopy({this.channel = defaultChannel});

  static const MethodChannel defaultChannel = MethodChannel(
    'dev.example.mukihylly/folder_copy',
  );

  final MethodChannel channel;

  @override
  bool get supported => true;

  Future<T?> _call<T>(String method, Map<String, Object?> args) async {
    try {
      return await channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw FolderCopyException(
        e.code == 'lost' ? CopyProblem.lost : CopyProblem.failed,
      );
    } on MissingPluginException {
      throw const FolderCopyException(CopyProblem.failed);
    }
  }

  @override
  Future<PickedFolder?> pickFolder() async {
    final raw = await _call<Map<Object?, Object?>>('pickFolder', const {});
    final uri = raw?['uri'];
    if (uri is! String || uri.isEmpty) return null;
    final name = raw?['name'];
    return PickedFolder(uri, name is String && name.isNotEmpty ? name : null);
  }

  @override
  Future<bool> stillAllowed(String uri) async {
    try {
      return await _call<bool>('stillAllowed', {'uri': uri}) ?? false;
    } on FolderCopyException {
      return false;
    }
  }

  @override
  Future<List<String>> list(String uri) async {
    final raw = await _call<List<Object?>>('list', {'uri': uri});
    return [
      for (final n in raw ?? const <Object?>[])
        if (n is String) n,
    ];
  }

  @override
  Future<String?> write(
    String uri,
    String name,
    String path, {
    required bool replace,
  }) => _call<String>('write', {
    'uri': uri,
    'name': name,
    'path': path,
    'replace': replace,
  });

  @override
  Future<void> delete(String uri, String name) async {
    await _call<bool>('delete', {'uri': uri, 'name': name});
  }

  @override
  Future<void> release(String uri) async {
    try {
      await _call<bool>('release', {'uri': uri});
    } on FolderCopyException {
      // Nothing to give back.
    }
  }
}

/// The automatic copy: when the app goes to the background after changes, at
/// most once a day, it writes a fresh backup file into the folder the user
/// picked and keeps the newest [keep] copies there. It does not need a
/// background worker: data only changes while the app is open.
///
/// It replaces and deletes only the files this install wrote there (their
/// names are kept in [BackupStatus], per folder). The folder may hold the
/// copies of another phone, of an earlier install or of the user.
class AutoCopyService {
  AutoCopyService({
    required this.backup,
    required this.status,
    this.platform = const NoFolderCopy(),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// How many copies stay in the folder.
  static const int keep = 3;

  final BackupService backup;
  final BackupStatus status;
  final FolderCopyPlatform platform;
  final DateTime Function() _now;

  bool _running = false;

  /// True while a copy is being written.
  bool get running => _running;

  /// True when this phone can do an automatic copy at all.
  bool get supported => platform.supported;

  /// True when a copy is due: a folder is set, something changed since the
  /// last copy, and no copy was tried today.
  bool get due {
    if (!status.copyOn || status.uncopied <= 0) return false;
    final tried = status.lastTryAt;
    if (tried == null) return true;
    final now = _now();
    return tried.year != now.year ||
        tried.month != now.month ||
        tried.day != now.day;
  }

  /// Opens the folder picker and, if the user picks one, turns the automatic
  /// copy on and writes the first copy at once. Returns null if the user
  /// cancelled, else whether a copy was written. A picker that fails is shown
  /// as the "lost" problem.
  Future<bool?> choose() async {
    final PickedFolder? picked;
    try {
      picked = await platform.pickFolder();
    } on FolderCopyException catch (e) {
      status.noteCopyTried(problem: e.problem);
      return false;
    }
    if (picked == null) return null;
    final old = status.folder;
    status.setFolder(picked.uri, picked.name);
    if (old != null && old != picked.uri) unawaited(platform.release(old));
    return copyNow();
  }

  /// Turns the automatic copy off and gives the folder permission back. The
  /// copies already in the folder stay: they are the user's.
  Future<void> turnOff() async {
    final old = status.folder;
    status.clearFolder();
    if (old != null) await platform.release(old);
  }

  /// Writes a copy when one is [due]. Never throws.
  Future<void> copyIfDue() async {
    if (!due) return;
    await copyNow();
  }

  /// Writes a copy now and says whether one was written. Never throws: a
  /// problem is kept in [status]. Does nothing without a folder, or while a
  /// copy or a file export runs.
  Future<bool> copyNow() async {
    final uri = status.folder;
    if (uri == null || _running || backup.busy) return false;
    // The collection could not be read this session: a copy would hold
    // nothing true.
    if (backup.store.readOnly) return false;
    _running = true;
    backup.busy = true;
    var written = false;
    try {
      if (!await platform.stillAllowed(uri)) {
        throw const FolderCopyException(CopyProblem.lost);
      }
      // Changes made while the copy is written are not in it: only the ones
      // counted now are covered.
      final covered = status.uncopied;
      final file = await backup.export();
      final setAside = [
        for (final t in await backup.store.file.setAsideTimes()) _date(t),
      ];
      var name = file.uri.pathSegments.last;
      // On a day a collection was set aside, the copy of that day made before
      // it may hold the real collection: never write over it.
      if (setAside.contains(_date(_now()))) {
        name = name.replaceFirst(RegExp(r'\.mkh$'), '$resetSuffix.mkh');
      }
      await _write(uri, name, file.path);
      written = true;
      await _prune(uri, setAside);
      status.noteCopyTried(covered: covered);
    } on FolderCopyException catch (e) {
      status.noteCopyTried(problem: e.problem);
    } on BackupException {
      status.noteCopyTried(problem: CopyProblem.failed);
    } on FileSystemException {
      status.noteCopyTried(problem: CopyProblem.failed);
    } catch (_) {
      status.noteCopyTried(problem: CopyProblem.failed);
    } finally {
      backup.busy = false;
      _running = false;
    }
    unawaited(status.save());
    return written;
  }

  /// Writes the file at [path] as [wanted], or under a free name when [wanted]
  /// is taken by a file that is not ours. Our own file of that day is
  /// replaced. A folder that cannot be listed throws: nothing is written
  /// blindly. The new name is recorded after the file is in place, so a crash
  /// in between leaves a file that is never deleted, nothing worse.
  Future<void> _write(String uri, String wanted, String path) async {
    final names = await platform.list(uri);
    // A recorded file that is gone is forgotten: a later file of that name is
    // someone else's.
    final owned = status.writtenIn(uri).intersection(names.toSet());
    final single = _single(names);
    final stem = wanted.substring(0, wanted.length - '.mkh'.length);
    final sameDay = RegExp(
      '^${RegExp.escape(stem)}(-\\d+| \\(\\d+\\))?\\.mkh\$',
    );
    final mine = [
      for (final n in owned)
        if (single.contains(n) && sameDay.hasMatch(n)) n,
    ]..sort();
    var name = wanted;
    if (mine.isEmpty) {
      for (var i = 2; names.contains(name); i++) {
        name = '$stem-$i.mkh';
      }
    } else if (!mine.contains(wanted)) {
      name = mine.first;
    }
    final replace = mine.isNotEmpty;
    final stored = await platform.write(uri, name, path, replace: replace);
    if (replace && stored != name) owned.remove(name);
    if (stored != null) owned.add(stored);
    status.setWritten(uri, owned);
    await status.save();
  }

  /// The names that only one file has. Two files of one name cannot be told
  /// apart, so neither is replaced or deleted.
  static Set<String> _single(List<String> names) {
    final seen = <String>{};
    final twice = <String>{
      for (final n in names)
        if (!seen.add(n)) n,
    };
    return seen.difference(twice);
  }

  /// Added to the name of a copy made on a day a collection was set aside.
  static const String resetSuffix = '-reset';

  static String _date(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-'
      '${t.month.toString().padLeft(2, '0')}-'
      '${t.day.toString().padLeft(2, '0')}';

  static final RegExp _ours = RegExp(
    r'^mukihylly-backup-\d{4}-\d{2}-\d{2}.*\.mkh$',
  );

  /// Removes our copies of all but the newest [keep] days (a day may have two
  /// files, `name (1).mkh` or `name-2.mkh`: they count as one day). Files this
  /// install did not write are neither counted nor removed. For
  /// each day in [setAside] (a collection was set aside), the newest day on
  /// or before it with a normal copy is kept too: that copy holds the
  /// collection as it was. A failure here is not a failed copy: the new file
  /// is already in place.
  Future<void> _prune(String uri, List<String> setAside) async {
    try {
      final owned = status.writtenIn(uri);
      final names = [
        for (final n in _single(await platform.list(uri)))
          if (owned.contains(n) && _ours.hasMatch(n)) n,
      ];
      String dateOf(String n) =>
          n.substring(_prefix.length, _prefix.length + 10);
      final dates = {for (final n in names) dateOf(n)}.toList()
        ..sort((a, b) => b.compareTo(a));
      final kept = dates.take(keep).toSet();
      final normal = {
        for (final n in names)
          if (!n.contains(resetSuffix)) dateOf(n),
      };
      for (final day in setAside) {
        for (final d in dates) {
          if (d.compareTo(day) <= 0 && normal.contains(d)) {
            kept.add(d);
            break;
          }
        }
      }
      final doomed = [
        for (final n in names)
          if (!kept.contains(dateOf(n))) n,
      ];
      if (doomed.isEmpty) return;
      // Forgotten before it is deleted: a crash in between leaves an extra
      // file, never a record that would later fit someone else's file.
      status.setWritten(uri, owned.difference(doomed.toSet()));
      await status.save();
      var done = 0;
      try {
        for (final old in doomed) {
          await platform.delete(uri, old);
          done++;
        }
      } finally {
        if (done < doomed.length) {
          status.setWritten(uri, {
            ...status.writtenIn(uri),
            ...doomed.skip(done),
          });
        }
      }
    } on FolderCopyException {
      // Keep the extra copies; the next write tries again.
    }
  }

  static const String _prefix = 'mukihylly-backup-';
}
