import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'collection_store.dart';
import 'photo_store.dart';

/// Converts the PNG photos of the collection to lossy WebP once, in the
/// background after start-up (about 215 KB down to about 20 KB each), and
/// repairs a photo link that points at a file that is not there.
///
/// The photos cannot be taken again, so the order never changes: the WebP is
/// written under its own name and must match the PNG; the entry moves to it;
/// the collection is saved and the save reported success
/// ([CollectionStore.flushChecked]); only then is the PNG deleted. A kill at any point leaves
/// the saved collection pointing at a file that exists. Each photo is handled
/// under the lock of its mug ([PhotoStore.locked]), and only while it is still
/// the photo that was looked at (same path and save time), so a retake or an
/// import is never overwritten. The saves are batched ([batch] photos each).
/// Without an encoder (iOS for now) nothing is converted and every PNG stays.
///
/// A backup export or import runs inside [exclusive], which holds the
/// migrator between two steps, so the pack never sees a half-done switch and
/// the migrator never works on a folder that was swapped under it.
class PhotoMigrator {
  PhotoMigrator({
    required this.collection,
    required this.photos,
    this.batch = 10,
    this.retryAfter = const Duration(days: 7),
    DateTime Function()? now,
    ConversionFailures? failures,
    void Function(String line)? log,
  }) : _log = log ?? _debugLog,
       _now = now ?? DateTime.now,
       _failures = failures ?? ConversionFailures.none;

  /// Changes when the conversion changes in a way that may make a photo pass
  /// that failed before (a new encoder setting): a photo marked as failed is
  /// tried again. Bump it with such a change.
  static const int attemptVersion = 1;

  final CollectionStore collection;
  final PhotoStore photos;

  /// How many converted photos share one save of the collection.
  final int batch;

  /// How long a photo that failed to convert is left alone.
  final Duration retryAfter;

  final DateTime Function() _now;
  final ConversionFailures _failures;
  final void Function(String line) _log;

  static void _debugLog(String line) {
    if (kDebugMode) debugPrint(line);
  }

  Future<int>? _current;
  int _epoch = 0;
  Future<void> _tail = Future.value();

  /// Runs [action] while the migrator does nothing: it waits for the step in
  /// flight (one photo, or one save with its deletes) and runs no other until
  /// [action] ends. The photo list a running migrator holds is dropped, as
  /// [action] may change the whole collection (an import).
  Future<T> exclusive<T>(Future<T> Function() action) => _step(() {
    _epoch++;
    return action();
  });

  Future<T> _step<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  /// Converts what is left, after repairing broken photo links. Returns how
  /// many photos moved to WebP. Never throws. A call while one runs waits for
  /// it and returns 0 (the running one starts over if [exclusive] ran
  /// meanwhile).
  Future<int> run() {
    final current = _current;
    if (current != null) return current.then((_) => 0);
    final started = _run().whenComplete(() => _current = null);
    return _current = started;
  }

  Future<int> _run() async {
    var moved = 0, skipped = 0, failedNow = 0, healed = 0;
    try {
      await _step(photos.removeLeftovers);
      var epoch = -1;
      while (epoch != _epoch) {
        epoch = _epoch;
        healed += await heal();
        if (photos.encoder == null) break;
        final todo = [
          for (final e in collection.value.entries.entries)
            if (e.value.photo != null &&
                e.value.photo!.endsWith('.png') &&
                PhotoStore.isCanonicalPath(e.value.photo!))
              (e.key, e.value.photo!, e.value.photoAt),
        ];
        final failed = await _failures.load(_now(), retryAfter);
        final fresh = [
          for (final t in todo)
            if (!failed.contains(ConversionFailures.keyOf(t.$2, t.$3))) t,
        ];
        skipped += todo.length - fresh.length;
        for (var i = 0; i < fresh.length && epoch == _epoch; i += batch) {
          final end = i + batch < fresh.length ? i + batch : fresh.length;
          final converted = <(String, String, String)>[];
          for (final (mugId, from, at) in fresh.sublist(i, end)) {
            if (epoch != _epoch) break;
            try {
              final to = await _step(() => _convert(epoch, mugId, from, at));
              if (to != null) {
                converted.add((mugId, from, to));
              } else if (epoch == _epoch &&
                  _isStill(mugId, from, at) &&
                  await photos.file(from).exists()) {
                // The photo is as it was and still does not convert: leave it
                // alone for a while.
                failedNow++;
                failed.add(ConversionFailures.keyOf(from, at));
                await _failures.save(failed, _now());
              }
            } catch (_) {
              // Best effort: the PNG is still there and the entry points at it.
            }
            // Let the UI have a frame between photos.
            await Future<void>.delayed(Duration.zero);
          }
          moved += converted.length;
          if (converted.isNotEmpty && !await _step(() => _save(converted))) {
            _report(moved, skipped, failedNow, healed, saveFailed: true);
            return moved; // the disk does not take writes: stop, try again next start
          }
        }
      }
    } catch (_) {
      // Never throws.
    }
    _report(moved, skipped, failedNow, healed);
    return moved;
  }

  void _report(
    int moved,
    int skipped,
    int failed,
    int healed, {
    bool saveFailed = false,
  }) {
    try {
      _log(
        'photo migrator: converted $moved, skipped $skipped (marked earlier), '
        'failed $failed, links repaired $healed'
        '${saveFailed ? ', STOPPED: the collection could not be saved' : ''}',
      );
    } catch (_) {
      // A log line never matters.
    }
  }

  bool _isStill(String mugId, String from, int? at) {
    final e = collection.value.entries[mugId];
    return e != null && e.photo == from && e.photoAt == at;
  }

  /// One photo: the WebP, and the entry on it. Null when nothing changed.
  Future<String?> _convert(int epoch, String mugId, String from, int? at) {
    if (epoch != _epoch) return Future.value();
    return photos.convertToWebp(
      from,
      current: () => _isStill(mugId, from, at),
      adopt: (to) =>
          collection.movePhoto(mugId, from, to, checkAt: true, at: at),
    );
  }

  /// Saves the collection and, only when that worked, deletes the PNGs of
  /// [converted] (mug id, PNG path, WebP path) that nothing needs any more.
  /// Returns whether the save worked.
  Future<bool> _save(List<(String, String, String)> converted) async {
    if (!await collection.flushChecked()) return false;
    for (final (mugId, from, to) in converted) {
      await _deleteIfReplaced(mugId, from, to);
    }
    return true;
  }

  /// Deletes the PNG at [png] when the entry of [mugId] points at [webp] and
  /// that file is there. A retake that went back to a PNG, or a removed photo,
  /// keeps the file.
  Future<void> _deleteIfReplaced(String mugId, String png, String webp) async {
    try {
      final onWebp = collection.value.entries[mugId]?.photo == webp;
      if (!onWebp || !await photos.file(webp).exists()) return;
      await photos.deleteAtIf(
        png,
        () => collection.value.entries[mugId]?.photo == webp,
      );
    } catch (_) {
      // The PNG stays and is removed at the next start.
    }
  }

  /// Repairs photo links, and removes the PNG next to a WebP the saved
  /// collection already uses. Returns how many links it moved.
  ///
  /// An entry whose file is missing but whose file of the other format exists
  /// is moved to that file: this is what a kill between the switch and the
  /// save, or a folder from a backup made mid-conversion, leaves behind. An
  /// entry on `.webp` with a PNG next to it gets the PNG removed, but only
  /// after a checked save. Never throws.
  Future<int> heal() => _step(_heal);

  Future<int> _heal() async {
    var healed = 0;
    try {
      final leftovers = <(String, String, String)>[];
      for (final MapEntry(key: mugId, value: e)
          in collection.value.entries.entries.toList()) {
        final path = e.photo;
        if (path == null || !PhotoStore.isCanonicalPath(path)) continue;
        final other = PhotoStore.otherFormat(path)!;
        if (await photos.file(path).exists()) {
          if (path.endsWith('.webp') && await photos.file(other).exists()) {
            leftovers.add((mugId, other, path));
          }
        } else if (await photos.file(other).exists()) {
          final at = e.photoAt;
          final moved = await photos.locked(mugId, () async {
            // Asked again inside the lock: a retake may have put the file back.
            if (await photos.file(path).exists()) return false;
            return collection.movePhoto(
              mugId,
              path,
              other,
              checkAt: true,
              at: at,
            );
          });
          if (moved) healed++;
        }
      }
      if (healed > 0 || leftovers.isNotEmpty) await _save(leftovers);
    } catch (_) {
      // Best effort: nothing is deleted on the way.
    }
    return healed;
  }
}

/// The photos the migrator could not convert, kept in a small file so each
/// start does not read and encode them again. A mark counts for the same
/// [PhotoMigrator.attemptVersion] and until it is older than the retry time.
class ConversionFailures {
  const ConversionFailures(this.file);

  /// Remembers nothing.
  static const ConversionFailures none = ConversionFailures(null);

  final File? file;

  /// The key of a photo: its path and save time, so a retake is tried afresh.
  static String keyOf(String path, int? at) => '$path@$at';

  /// The keys still marked at [now] (marks older than [retry], or made by
  /// another [PhotoMigrator.attemptVersion], are dropped).
  Future<Set<String>> load(DateTime now, Duration retry) async {
    final f = file;
    if (f == null) return <String>{};
    try {
      final json = jsonDecode(await f.readAsString());
      if (json is! Map || json['v'] != PhotoMigrator.attemptVersion) {
        return <String>{};
      }
      final marks = json['failed'];
      if (marks is! Map) return <String>{};
      return {
        for (final e in marks.entries)
          if (e.key is String &&
              e.value is int &&
              now.millisecondsSinceEpoch - (e.value as int) <
                  retry.inMilliseconds)
            e.key as String,
      };
    } catch (_) {
      return <String>{};
    }
  }

  /// Writes [keys], all stamped [now]. Best effort.
  Future<void> save(Set<String> keys, DateTime now) async {
    final f = file;
    if (f == null) return;
    try {
      // Marks already stored keep their own time.
      final old = <String, int>{};
      try {
        final json = jsonDecode(await f.readAsString());
        if (json is Map &&
            json['v'] == PhotoMigrator.attemptVersion &&
            json['failed'] is Map) {
          for (final e in (json['failed'] as Map).entries) {
            if (e.key is String && e.value is int) {
              old[e.key as String] = e.value as int;
            }
          }
        }
      } catch (_) {
        // None yet.
      }
      await f.writeAsString(
        jsonEncode({
          'v': PhotoMigrator.attemptVersion,
          'failed': {
            for (final k in keys) k: old[k] ?? now.millisecondsSinceEpoch,
          },
        }),
      );
    } catch (_) {
      // Without the file the photo is tried again next start: harmless.
    }
  }
}
