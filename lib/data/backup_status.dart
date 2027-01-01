import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'collection_store.dart';

/// Why the last automatic copy did not work. The Settings row says it calmly.
enum CopyProblem {
  /// The phone no longer lets the app use the folder (the user cleared it, the
  /// provider app is gone, the card was removed): pick the folder again.
  lost,

  /// The folder could not be written this time (full, offline provider).
  failed,
}

/// What the app remembers about backups: when the last backup file and the
/// last automatic copy were made, how many changes came since, the folder of
/// the automatic copy, and the tag in this install's file names.
///
/// It lives in `<documents>/backup_state.json`, which no backup rule includes.
/// That is on purpose: a phone that was restored starts at "never", a folder
/// permission does not move to another phone, and a second phone must not get
/// the first one's tag.
class BackupStatus extends ChangeNotifier {
  /// [file] is the state file, or null for a status that is not saved (tests,
  /// preview).
  BackupStatus({
    this.file,
    DateTime Function()? now,
    this.saveDelay = const Duration(milliseconds: 500),
  })
    : _now = now ?? DateTime.now;

  /// The file name, next to `user_data.json`.
  static const String fileName = 'backup_state.json';

  /// The state file, or null when the status is not saved.
  final File? file;
  final DateTime Function() _now;

  /// How long a counted change waits to be written, so typing is not a write
  /// per key. The wait is not started anew by later changes.
  final Duration saveDelay;
  Timer? _timer;

  DateTime? _lastFileAt;
  DateTime? _lastCopyAt;
  DateTime? _lastTryAt;
  String? _folder;
  String? _folderName;
  CopyProblem? _problem;
  int _unsaved = 0;
  int _uncopied = 0;
  DateTime? _remindAfter;
  bool _remindersOff = false;
  String? _tag;
  String? _savedTag;
  DateTime? _failingSince;
  DateTime? _copyWarnedAt;
  bool _unreadNotice = false;
  bool _loaded = false;
  bool _dirty = false;
  Future<void> _writing = Future.value();

  CollectionStore? _store;
  int _seenRevision = 0;

  /// When a backup file was last shared, or null if never.
  DateTime? get lastFileAt => _lastFileAt;

  /// When the last automatic copy worked, or null if never.
  DateTime? get lastCopyAt => _lastCopyAt;

  /// When an automatic copy was last tried, worked or not.
  DateTime? get lastTryAt => _lastTryAt;

  /// The persisted folder (a content address from the system picker), or null
  /// when the automatic copy is off.
  String? get folder => _folder;

  /// The folder's name as the picker showed it, or null.
  String? get folderName => _folderName;

  /// Why the last automatic copy failed, or null when it worked.
  CopyProblem? get problem => _problem;

  /// Changes since the last backup file or automatic copy.
  int get unsaved => _unsaved;

  /// Changes since the last automatic copy.
  int get uncopied => _uncopied;

  /// No reminder before this time (set when a reminder was shown).
  DateTime? get remindAfter => _remindAfter;

  /// True when the user turned the reminders off.
  bool get remindersOff => _remindersOff;

  /// Since when every automatic copy has failed, or null when the last one
  /// worked.
  DateTime? get failingSince => _failingSince;

  /// When the user was last told that the automatic copy stopped working.
  DateTime? get copyWarnedAt => _copyWarnedAt;

  /// True from a start that found the saved mugs unreadable and set them
  /// aside, until they are brought back or the card about it is put away.
  bool get unreadNotice => _unreadNotice;

  /// True when the automatic copy has a folder.
  bool get copyOn => _folder != null;

  /// The latest of the last file and the last automatic copy, or null.
  DateTime? get lastBackupAt {
    final a = _lastFileAt;
    final b = _lastCopyAt;
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  /// Reads the state file. Never throws: a missing or bad file is "never".
  /// Changes counted before it was read are kept.
  Future<void> load() async {
    final file = this.file;
    if (file != null) {
      try {
        final json = jsonDecode(await file.readAsString());
        if (json is Map) _apply(json);
      } catch (_) {
        // No file yet, or a bad one: start from "never".
      }
    }
    _loaded = true;
    notifyListeners();
  }

  void _apply(Map<dynamic, dynamic> json) {
    DateTime? time(String key) {
      final v = json[key];
      return v is String ? DateTime.tryParse(v) : null;
    }

    int count(String key) {
      final v = json[key];
      return v is int && v > 0 ? v : 0;
    }

    String? text(String key) {
      final v = json[key];
      return v is String && v.isNotEmpty ? v : null;
    }

    _lastFileAt = time('lastFileAt');
    _lastCopyAt = time('lastCopyAt');
    _lastTryAt = time('lastTryAt');
    _remindAfter = time('remindAfter');
    _folder = text('folder');
    _folderName = text('folderName');
    _problem = CopyProblem.values.asNameMap()[json['problem']];
    // Changes counted while the file was being read are added, not lost.
    _unsaved += count('unsaved');
    _uncopied += count('uncopied');
    _remindersOff = json['remindersOff'] == true;
    final tag = text('tag');
    if (tag != null && _tagShape.hasMatch(tag)) _tag = _savedTag = tag;
    _failingSince = time('failingSince');
    _copyWarnedAt = time('copyWarnedAt');
    _unreadNotice = _unreadNotice || json['unreadNotice'] == true;
    // Without a folder no try is pending: an error an earlier version saved for
    // a failed pick would stay for ever.
    if (_folder == null) {
      _problem = null;
      _failingSince = null;
      _lastTryAt = null;
    }
  }

  /// Starts counting the changes in [store]. Call once, after the store has
  /// loaded.
  void watch(CollectionStore store) {
    _store?.removeListener(_onStore);
    _store = store;
    _seenRevision = store.dataRevision;
    store.addListener(_onStore);
  }

  void _onStore() {
    final store = _store;
    if (store == null) return;
    final now = store.dataRevision;
    final delta = now - _seenRevision;
    _seenRevision = now;
    if (delta <= 0) return;
    _unsaved += delta;
    _uncopied += delta;
    _dirty = true;
    notifyListeners();
    // Written soon: the app may die in front, before it is ever paused.
    if (file != null) {
      _timer ??= Timer(saveDelay, () {
        _timer = null;
        unawaited(save());
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _store?.removeListener(_onStore);
    super.dispose();
  }

  // Events.

  /// A backup file was shared or saved. [covered] is the count when the file
  /// took its document: changes made after that stay counted. [since], for a
  /// file whose document is older than this start knows, is the number of
  /// changes made meanwhile: no more than those stay counted.
  void noteFileMade({int? covered, int? since}) {
    _lastFileAt = _now();
    _unsaved = since != null
        ? min(_unsaved, since)
        : max(0, _unsaved - (covered ?? _unsaved));
    _change();
  }

  /// An automatic copy was tried. [problem] is null when it worked.
  void noteCopyTried({CopyProblem? problem, int? covered}) {
    final now = _now();
    _lastTryAt = now;
    _problem = problem;
    _failingSince = problem == null ? null : _failingSince ?? now;
    if (problem == null) {
      _lastCopyAt = now;
      // [covered] is the count when the copy took its document: changes made
      // after that are not in the copy and stay counted.
      final done = covered ?? _uncopied;
      final late = _uncopied > done ? _uncopied - done : 0;
      _unsaved = late;
      _uncopied = late;
    }
    _change();
  }

  /// The user picked [folder] (named [name]) for the automatic copy.
  void setFolder(String folder, String? name) {
    _folder = folder;
    _folderName = name;
    _problem = null;
    _failingSince = null;
    _lastTryAt = null;
    _change();
  }

  /// The short random tag in the name of every automatic copy of this install,
  /// made on the first call and saved before it is returned. Null when it
  /// cannot be saved: then nothing may be written under it.
  Future<String?> installTag() async {
    if (_tag == null) {
      final random = Random.secure();
      _tag = [for (var i = 0; i < 6; i++) random.nextInt(36).toRadixString(36)]
          .join();
      _dirty = true;
    }
    if (file == null) return _tag;
    if (_savedTag != _tag) {
      _dirty = true;
      await save();
    }
    return _savedTag == _tag ? _tag : null;
  }

  /// The user was told that the automatic copy stopped working.
  void noteCopyWarned() {
    _copyWarnedAt = _now();
    _change();
  }

  /// The user turned the automatic copy off.
  void clearFolder() {
    _folder = null;
    _folderName = null;
    _problem = null;
    _failingSince = null;
    _lastTryAt = null;
    _change();
  }

  /// The saved mugs could not be read, or ([unread] false) that is dealt
  /// with.
  void setUnreadNotice(bool unread) {
    if (_unreadNotice == unread) return;
    _unreadNotice = unread;
    _change();
  }

  /// A reminder was shown: no other one for [wait].
  void remindLater(Duration wait) {
    _remindAfter = _now().add(wait);
    _change();
  }

  /// Turns the reminders off or on.
  void setRemindersOff(bool off) {
    if (_remindersOff == off) return;
    _remindersOff = off;
    _change();
  }

  void _change() {
    _dirty = true;
    notifyListeners();
    unawaited(save());
  }

  /// Writes the state when something changed. Never throws. The app also calls
  /// it when it goes to the background, so counted changes are kept.
  Future<void> save() {
    // One write at a time: two would share the same side file.
    final done = _writing.then((_) => _write());
    _writing = done;
    return done;
  }

  Future<void> _write() async {
    final file = this.file;
    if (file == null || !_loaded || !_dirty) return;
    _dirty = false;
    try {
      await file.parent.create(recursive: true);
      final part = File('${file.path}.part');
      final json = _toJson();
      await part.writeAsString(jsonEncode(json), flush: true);
      await part.rename(file.path);
      _savedTag = json['tag'] as String?;
    } catch (_) {
      _dirty = true;
    }
  }

  Map<String, Object?> _toJson() => {
    'lastFileAt': _lastFileAt?.toIso8601String(),
    'lastCopyAt': _lastCopyAt?.toIso8601String(),
    'lastTryAt': _lastTryAt?.toIso8601String(),
    'remindAfter': _remindAfter?.toIso8601String(),
    'folder': _folder,
    'folderName': _folderName,
    'problem': _problem?.name,
    'unsaved': _unsaved,
    'uncopied': _uncopied,
    'remindersOff': _remindersOff,
    'tag': _tag,
    'failingSince': _failingSince?.toIso8601String(),
    'copyWarnedAt': _copyWarnedAt?.toIso8601String(),
    'unreadNotice': _unreadNotice,
  };

  /// True once [load] has finished.
  bool get loaded => _loaded;

  static final RegExp _tagShape = RegExp(r'^[a-z0-9]{6}$');
}

/// Why a reminder is due. The screen picks the words.
enum ReminderKind {
  /// Ten or more changes since the last backup.
  changes,

  /// A month since the last backup, and at least one change.
  month,

  /// The collection has reached ten mugs and was never backed up.
  never,

  /// The automatic copy has not worked for a week.
  copyStopped,
}

/// The answer of [BackupReminder.evaluate].
class ReminderDue {
  const ReminderDue(this.kind, {this.count = 0, this.since});

  final ReminderKind kind;

  /// The changes since the last backup, for [ReminderKind.changes].
  final int count;

  /// The date of the last backup, for [ReminderKind.month].
  final DateTime? since;
}

/// When to remind the user to make a backup. It is a sticky note that goes
/// away by itself, never a dialog, and it waits [wait] after it was shown.
abstract final class BackupReminder {
  /// Changes that make a reminder.
  static const int changeLimit = 10;

  /// Days since the last backup that make a reminder.
  static const int monthDays = 30;

  /// Mugs in the collection that make the first reminder.
  static const int firstMugs = 10;

  /// How long after a reminder the next one may come.
  static const Duration wait = Duration(days: 14);

  /// An automatic copy that worked within this many days makes a reminder
  /// unnecessary.
  static const int copyFreshDays = 7;

  /// Days of a failing automatic copy before the user is told, and the least
  /// days between two such notes.
  static const int copyStoppedDays = 7;

  /// The reminder due now, or null. [mugs] is the number of marked mugs.
  static ReminderDue? evaluate({
    required BackupStatus status,
    required int mugs,
    required DateTime now,
  }) {
    if (!status.loaded || status.remindersOff) return null;
    // Not held back by [wait]: this one has its own, shorter pause.
    // Measured to the last try, not to now: one failure before a long break is
    // no week of failing.
    final failing = status.failingSince;
    final tried = status.lastTryAt;
    final warned = status.copyWarnedAt;
    if (status.copyOn &&
        failing != null &&
        tried != null &&
        tried.difference(failing).inDays >= copyStoppedDays &&
        (warned == null || now.difference(warned).inDays >= copyStoppedDays)) {
      return const ReminderDue(ReminderKind.copyStopped);
    }
    final after = status.remindAfter;
    if (after != null && now.isBefore(after)) return null;
    final copy = status.lastCopyAt;
    if (status.copyOn &&
        status.problem == null &&
        copy != null &&
        now.difference(copy).inDays < copyFreshDays) {
      return null;
    }
    final last = status.lastBackupAt;
    if (last == null) {
      return mugs >= firstMugs ? const ReminderDue(ReminderKind.never) : null;
    }
    if (status.unsaved >= changeLimit) {
      return ReminderDue(ReminderKind.changes, count: status.unsaved);
    }
    if (status.unsaved >= 1 && now.difference(last).inDays >= monthDays) {
      return ReminderDue(ReminderKind.month, since: last);
    }
    return null;
  }
}
