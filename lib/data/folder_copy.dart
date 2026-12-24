import 'dart:async';

import 'package:flutter/services.dart';

import '../models/day.dart';
import 'backup_service.dart';
import 'backup_status.dart';

/// A folder the user picked in the system file picker.
class PickedFolder {
  const PickedFolder(this.uri, this.name);

  /// The answer of `FolderCopy.kt`, or null when it names no folder.
  static PickedFolder? from(Map<Object?, Object?>? raw) {
    final uri = raw?['uri'];
    if (uri is! String || uri.isEmpty) return null;
    final name = raw?['name'];
    return PickedFolder(uri, name is String && name.isNotEmpty ? name : null);
  }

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

  /// Copies the file at [path] into [uri] as [name], replacing a file of that
  /// name. Throws [FolderCopyException].
  Future<void> write(String uri, String name, String path);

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
  Future<void> write(String uri, String name, String path) async =>
      throw const FolderCopyException(CopyProblem.failed);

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
    'no.slob.mukihylly/folder_copy',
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
  Future<PickedFolder?> pickFolder() async => PickedFolder.from(
    await _call<Map<Object?, Object?>>('pickFolder', const {}),
  );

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
  Future<void> write(String uri, String name, String path) async {
    await _call<bool>('write', {'uri': uri, 'name': name, 'path': path});
  }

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
/// Every name carries the install's own tag ([BackupStatus.installTag]), and
/// only files with that tag are replaced or deleted. The folder may hold the
/// copies of another phone, of an earlier install or of the user, and two
/// phones never produce one name, however old the folder listing is.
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

  Future<bool>? _copying;

  /// True while a copy is being written.
  bool get running => _copying != null;

  /// True when this phone can do an automatic copy at all.
  bool get supported => platform.supported;

  /// True when a copy is due: a folder is set, and either it was never tried
  /// or, not today, something changed since the last copy or it failed.
  bool get due {
    if (!status.copyOn) return false;
    final tried = status.lastTryAt;
    if (tried == null) return true;
    if (status.uncopied <= 0 && status.problem == null) return false;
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
    return picked == null ? null : use(picked);
  }

  /// Waits until no copy is being written.
  Future<void> idle() async {
    while (_copying != null) {
      await _copying;
    }
  }

  /// Turns the automatic copy on for the folder [picked] and writes the first
  /// copy. Returns whether one was written.
  Future<bool> use(PickedFolder picked) async {
    final old = status.folder;
    status.setFolder(picked.uri, picked.name);
    // Opening the picker may have started a copy to the old folder.
    await idle();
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
  /// problem is kept in [status]. Does nothing, and counts no try, without a
  /// folder, while a copy or a file export runs, or when there is nothing
  /// true to copy: an empty collection, or one that could not be read.
  Future<bool> copyNow() {
    final uri = status.folder;
    if (uri == null ||
        _copying != null ||
        backup.busy ||
        backup.store.readOnly ||
        backup.store.value.entries.isEmpty) {
      return Future.value(false);
    }
    return _copying = _copy(uri).whenComplete(() => _copying = null);
  }

  Future<bool> _copy(String uri) async {
    backup.busy = true;
    var written = false;
    CopyProblem? problem;
    var covered = 0;
    try {
      if (!await platform.stillAllowed(uri)) {
        throw const FolderCopyException(CopyProblem.lost);
      }
      // Saved before the first write: a file of a forgotten tag stays for ever.
      final tag = await status.installTag();
      if (tag == null) throw const FolderCopyException(CopyProblem.failed);
      // Changes made while the copy is written are not in it: only the ones
      // counted now are covered.
      covered = status.uncopied;
      final file = await backup.export();
      final setAside = [
        for (final t in await backup.store.file.setAsideTimes()) formatDay(t),
      ];
      final stem = file.uri.pathSegments.last.replaceFirst(
        RegExp(r'\.mkh$'),
        '-$tag',
      );
      // On a day a collection was set aside, the copy of that day made before
      // it may hold the real collection: never write over it.
      final reset = setAside.contains(formatDay(_now())) ? resetSuffix : '';
      final name = '$stem$reset.mkh';
      await platform.write(uri, name, file.path);
      written = true;
      await _prune(uri, tag, name, setAside);
    } on FolderCopyException catch (e) {
      problem = e.problem;
    } catch (_) {
      problem = CopyProblem.failed;
    } finally {
      backup.busy = false;
    }
    // The folder may have been changed or turned off meanwhile: this try says
    // nothing about the one set now.
    if (status.folder == uri) {
      status.noteCopyTried(problem: problem, covered: covered);
    }
    unawaited(status.save());
    return written;
  }

  /// Added to the name of a copy made on a day a collection was set aside.
  static const String resetSuffix = '-reset';

  /// Removes our copies of all but the newest [keep] days (a provider may
  /// keep two files of one day, `name (1).mkh`: they count as one day). Only
  /// names with [tag] are counted or removed, and never the day of [written]
  /// (the clock may have been ahead before). For each day in [setAside] (a
  /// collection was set aside), the newest day on or before it with a normal
  /// copy is kept too: that copy holds the collection as it was. A failure
  /// here is not a failed copy: the new file is already in place.
  Future<void> _prune(
    String uri,
    String tag,
    String written,
    List<String> setAside,
  ) async {
    final ours = RegExp(
      '^$_prefix\\d{4}-\\d{2}-\\d{2}-$tag($resetSuffix)?'
      r'( \(\d+\))?\.mkh$',
    );
    try {
      final names = {
        for (final n in await platform.list(uri))
          if (ours.hasMatch(n)) n,
      };
      String dateOf(String n) =>
          n.substring(_prefix.length, _prefix.length + 10);
      final dates = {for (final n in names) dateOf(n)}.toList()
        ..sort((a, b) => b.compareTo(a));
      final kept = {...dates.take(keep), dateOf(written)};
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
      for (final old in names) {
        if (!kept.contains(dateOf(old))) await platform.delete(uri, old);
      }
    } on FolderCopyException {
      // Keep the extra copies; the next write tries again.
    }
  }

  static const String _prefix = 'mukihylly-backup-';
}
