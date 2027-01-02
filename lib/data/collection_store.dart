import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/app_settings.dart';
import '../models/collection_entry.dart';
import '../models/owned_since.dart';
import 'collection_file.dart';
import 'photo_store.dart';
import 'undo_holds.dart';

/// What the user owns and has chosen, right now.
@immutable
class CollectionState {
  const CollectionState({
    this.entries = const {},
    this.settings = const AppSettings(),
    this.loaded = false,
    this.unknown = const {},
  });

  /// Entries this app cannot read (an unknown mark from a newer version, or
  /// not an object), by mug id, exactly as they were in the file. They are not
  /// shown and are written back unchanged, so a newer version finds them again.
  /// A new mark on the same id replaces one.
  final Map<String, Object?> unknown;

  /// One entry per marked mug id. No entry means no mark. Ids that are not in
  /// the catalog are kept, because the catalog may change.
  final Map<String, CollectionEntry> entries;
  final AppSettings settings;

  /// False until the file has been read (or found missing or bad).
  final bool loaded;

  CollectionEntry? entryOf(String mugId) => entries[mugId];

  /// The mark on [mugId], or null.
  Mark? markOf(String mugId) => entries[mugId]?.mark;

  bool isOwned(String mugId) => markOf(mugId) == Mark.owned;

  bool isWishlisted(String mugId) => markOf(mugId) == Mark.wishlist;

  /// Ids of the owned mugs.
  Iterable<String> get ownedIds => _idsWith(Mark.owned);

  Iterable<String> get wishlistIds => _idsWith(Mark.wishlist);

  /// Number of owned mugs (not copies).
  int get ownedCount => ownedIds.length;

  Iterable<String> _idsWith(Mark mark) => [
    for (final e in entries.entries)
      if (e.value.mark == mark) e.key,
  ];
}

/// Keeps the collection and the settings, and saves them on the phone a moment
/// after each change. Screens read [value] (through `CollectionScope`) and call
/// the methods below.
class CollectionStore extends ValueNotifier<CollectionState> {
  CollectionStore({
    required this.file,
    this.saveDelay = const Duration(milliseconds: 500),
    this.retryDelay = const Duration(seconds: 30),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(const CollectionState());

  /// The store the app uses.
  factory CollectionStore.fromConfig() => CollectionStore(
    file: const CollectionFile(getApplicationDocumentsDirectory),
  );

  /// The number written in the file. A file with a higher number is from a
  /// newer app: it is kept aside and not read. 1 is read too: it has no
  /// `ownedSince` on its entries, which then read as "the day added in the
  /// app". 2 (2026-12) adds `ownedSince`.
  static const int schema = 2;

  final CollectionFile file;

  /// How long after the last change the file is written.
  final Duration saveDelay;

  /// How long after a failed save it is tried again.
  final Duration retryDelay;
  final DateTime Function() _now;

  Timer? _timer;
  bool _dirty = false;
  bool _disposed = false;
  int _dataRevision = 0;
  int _replaced = 0;
  bool _keptBadFile = false;

  /// The set-aside files that hold the collection as it was while
  /// [keptBadFile] was true: putting one back makes it true again.
  final Set<String> _unsolved = {};
  bool _readOnly = false;
  bool _moveFailed = false;
  bool _swapping = false;
  Future<void> _writing = Future.value();

  /// Counts the changes a person made to the collection (marks, copies,
  /// values, notes, photos, an import). Settings and the quiet PNG to WebP
  /// move of a photo do not count. The backup reminder reads it.
  int get dataRevision => _dataRevision;

  /// Counts how often another collection took the place of the whole one (a
  /// copy, an Undo). Work that began before it changed was about the other one.
  int get swapCount => _replaced;

  /// True when the session is [readOnly] because collections or photos could
  /// not be moved or copied (most likely a full phone), not because the
  /// collection could not be read.
  bool get moveFailed => _moveFailed;

  /// True while the last save failed (the phone is full, or similar): what is
  /// on screen is not on disk. The app tells the user.
  ValueListenable<bool> get saveFailed => _saveFailed;
  final ValueNotifier<bool> _saveFailed = ValueNotifier(false);

  /// True when [load] found a file it could not read and moved it aside
  /// (`user_data.json.bad`), so the collection started empty. False again once
  /// a copy or a set-aside collection takes its place; an Undo of that makes it
  /// true again.
  bool get keptBadFile => _keptBadFile;

  /// True when the file was there but could not be read or set aside (an I/O
  /// error), or when the photos of a set-aside collection could not be moved
  /// out of the way: nothing is written this session, so no collection and no
  /// photo is replaced. The next start tries again.
  bool get readOnly => _readOnly;

  /// True for the moment another collection takes the place of this one. The
  /// session is [readOnly] then, but nothing is wrong: wait.
  bool get swapping => _swapping;

  /// True when the session stays [readOnly] until the next start. What a page
  /// says about that it asks here, so a swap is never called a failure.
  bool get staysReadOnly => readOnly && !swapping;

  /// True when the saved mugs could not be read this session, so which mugs
  /// the user has is not known: no page may say that one is missing.
  bool get marksUnknown => staysReadOnly && !moveFailed;

  /// The mugs with an Undo on offer: their photo files stay.
  final UndoHolds undoHolds = UndoHolds();

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    _saveFailed.dispose();
    super.dispose();
  }

  /// Reads the file and publishes it. Never throws: a missing, unreadable or
  /// bad file gives the defaults (a bad one is first moved to `set_aside/`
  /// with its photos). A restore that was cut off is finished first.
  /// Await it before the first frame; a change made
  /// before it completes is replaced by what the file holds.
  Future<void> load() async {
    if (!await file.finishRestore()) _readOnly = _moveFailed = true;
    String? text;
    Object? failure;
    // A passing I/O error gets one more try; damaged bytes do not.
    for (var tries = 0; tries < 2; tries++) {
      try {
        text = await file.read();
        failure = null;
        break;
      } on FormatException catch (e) {
        failure = e;
        break;
      } catch (e) {
        failure = e;
      }
    }
    var state = const CollectionState(loaded: true);
    var bad = failure is FormatException;
    if (failure != null && !bad) {
      // The file is there but cannot be read now: leave it exactly as it is
      // and write nothing this session.
      _readOnly = true;
      _moveFailed = false;
    } else if (text != null) {
      final parsed = decode(text);
      if (parsed != null) {
        state = parsed;
      } else {
        bad = true;
      }
    }
    if (bad && !_readOnly) {
      // A file is there but cannot be used: keep it aside, never write over it.
      if (await file.keepBad(at: _now())) {
        _keptBadFile = true;
      } else {
        _readOnly = true;
      }
    }
    if (!_readOnly) {
      await file.tidy(now: _now(), measure: _measure);
      if (!await file.settlePhotos()) _readOnly = _moveFailed = true;
    }
    if (!_disposed) value = state;
  }

  /// How much of each thing a person can miss is in the document [text]: mugs,
  /// mugs they own, notes and prices. Null when it cannot be read.
  List<int>? _measure(String text) {
    final state = decode(text);
    if (state == null) return null;
    final entries = state.entries.values;
    return [
      entries.length + state.unknown.length,
      state.ownedCount,
      entries.where((e) => e.note != null).length,
      entries.where((e) => e.value != null).length,
    ];
  }

  /// Null if [text] is not a readable file of a schema this app knows. The
  /// backup uses it to check a file before anything is replaced.
  CollectionState? decode(String text) {
    try {
      final json = jsonDecode(text);
      if (json is! Map) return null;
      final version = json['schema'];
      if (version is! int || version < 1 || version > schema) return null;
      final today = _today();
      final entries = <String, CollectionEntry>{};
      final unknown = <String, Object?>{};
      final raw = json['entries'];
      if (raw is Map) {
        for (final e in raw.entries) {
          final key = e.key;
          if (key is! String) continue;
          final entry = CollectionEntry.tryFromJson(e.value, today: today);
          if (entry != null) {
            entries[key] = entry;
          } else {
            unknown[key] = e.value;
          }
        }
      }
      return CollectionState(
        entries: Map.unmodifiable(entries),
        settings: AppSettings.fromJson(json['settings']),
        loaded: true,
        unknown: Map.unmodifiable(unknown),
      );
    } catch (_) {
      return null;
    }
  }

  DateTime _today() {
    final now = _now();
    return DateTime(now.year, now.month, now.day);
  }

  /// The year it is by the store's clock.
  int get currentYear => _now().year;

  // Collection.

  /// Gives [mugId] the [mark]. A new mark sets the date to today. Marking a
  /// mug with the mark it already has changes nothing. Moving between owned
  /// and wishlist keeps the value and the extra copies, and the date stays the
  /// first time the mug was owned.
  void mark(String mugId, Mark mark) {
    final old = value.entries[mugId];
    if (old != null && old.mark == mark) return;
    final wasOwned = old != null && (old.everOwned || old.mark == Mark.owned);
    _setEntry(
      mugId,
      old == null
          ? CollectionEntry(
              mark: mark,
              added: _today(),
              everOwned: mark == Mark.owned,
            )
          : old.copyWith(
              mark: mark,
              added: wasOwned ? old.added : _today(),
              everOwned: wasOwned || mark == Mark.owned,
            ),
    );
  }

  /// Removes any mark from [mugId], with its value, copies and note.
  void unmark(String mugId) => _setEntry(mugId, null);

  /// Puts [entry] back on [mugId] exactly as it was (value, currency, copies,
  /// date added, note, extra fields): the undo of [unmark]. Does nothing if the
  /// mug has been marked again since, so an undo never overwrites newer data.
  void restore(String mugId, CollectionEntry entry) {
    if (value.entries.containsKey(mugId)) return;
    _setEntry(mugId, entry);
  }

  /// Sets [mark] on [mugId], or removes it if the mug already has that mark.
  /// This is what the owned and wishlist buttons do.
  void toggle(String mugId, Mark mark) =>
      value.markOf(mugId) == mark ? unmark(mugId) : this.mark(mugId, mark);

  /// Sets what one copy is worth, in [currency] (an ISO code, EUR by default),
  /// or clears it with null. The amount keeps the currency it was typed in;
  /// only the Overview totals convert it. Does nothing for a mug with no mark.
  /// The value stays on a wishlist mug, unseen, until it is owned again.
  void setValue(
    String mugId,
    num? amount, {
    String currency = CollectionEntry.defaultCurrency,
  }) {
    final old = value.entries[mugId];
    if (old == null) return;
    if (amount != null && (!amount.isFinite || amount < 0)) return;
    if (currency.isEmpty) return;
    _setEntry(
      mugId,
      amount == null
          ? old.withoutValue()
          : old.copyWith(value: amount, currency: currency),
    );
  }

  /// Sets when the user got [mugId] (see [OwnedSince]). Does nothing for a
  /// mug that is not owned, or when it is the same. A future day is cut to
  /// today, and a year outside [OwnedSince.firstYear] to this year is ignored.
  /// [CollectionEntry.added] never changes.
  void setOwnedSince(String mugId, OwnedSince since) {
    final old = value.entries[mugId];
    if (old == null || old.mark != Mark.owned) return;
    final today = _today();
    var next = since;
    if (since.kind == OwnedSinceKind.exact && since.date!.isAfter(today)) {
      next = OwnedSince.exact(today);
    } else if (since.kind == OwnedSinceKind.year &&
        (since.year! < OwnedSince.firstYear || since.year! > today.year)) {
      return;
    }
    if (next == old.since) return;
    _setEntry(mugId, old.copyWith(since: next));
  }

  /// Sets the note on [mugId], or clears it with null, an empty text or only
  /// spaces. Long text is cut to [CollectionEntry.maxNoteLength]. Does nothing
  /// for a mug with no mark. The note stays when the mug moves between owned
  /// and wishlist.
  void setNote(String mugId, String? text) {
    final old = value.entries[mugId];
    if (old == null) return;
    final note = text == null ? null : CollectionEntry.clipNote(text);
    if (note == old.note) return;
    _setEntry(
      mugId,
      note == null ? old.withoutNote() : old.copyWith(note: note),
    );
  }

  /// Records that the photo file of [mugId] was saved at [path] (relative to
  /// the documents folder, see [CollectionEntry.photo]) at time [at]. Does
  /// nothing for a mug that is not owned, or for a path that is not a photo
  /// path. A second photo replaces the first. [cutout] says the file is a
  /// baked paper cut-out (see [CollectionEntry.photoCutout]).
  ///
  /// Returns whether the entry now points at [path]. A caller that deletes a
  /// file because of this change must delete only after a true answer and a
  /// [flushChecked] that said true.
  bool setPhoto(
    String mugId,
    String path, {
    required int at,
    bool cutout = false,
  }) {
    if (!canSetPhoto(mugId, path)) return false;
    _setEntry(mugId, value.entries[mugId]!.withPhoto(path, at, cutout: cutout));
    return true;
  }

  /// Whether [setPhoto] would accept [path] for [mugId] (an owned mug and a
  /// photo path).
  bool canSetPhoto(String mugId, String path) {
    final old = value.entries[mugId];
    return !_readOnly &&
        old != null &&
        old.mark == Mark.owned &&
        CollectionEntry.isPhotoPath(path);
  }

  /// Points the photo of [mugId] at [to] when it still points at [from] (the
  /// file was converted to another format). The save time and the cut-out flag
  /// stay. Returns false, changing nothing, when the photo is not at [from]
  /// any more (the user took a new one meanwhile) or [to] is not a photo path.
  /// With [checkAt], the photo must also still have the save time [at]: a new
  /// photo of the same mug (or an imported one) has the same path but another
  /// time, and is not the file the caller looked at.
  bool movePhoto(
    String mugId,
    String from,
    String to, {
    bool checkAt = false,
    int? at,
  }) {
    final old = value.entries[mugId];
    if (old == null || old.photo != from) return false;
    if (checkAt && old.photoAt != at) return false;
    if (!CollectionEntry.isPhotoPath(to)) return false;
    _setEntry(mugId, old.withPhotoPath(to), counts: false);
    return true;
  }

  /// Forgets the photo of [mugId]. The file is the caller's to delete.
  void clearPhoto(String mugId) {
    final old = value.entries[mugId];
    if (old == null || old.photo == null) return;
    _setEntry(mugId, old.withoutPhoto());
  }

  /// Sets the extra copies of an owned mug, between 0 and
  /// [CollectionEntry.maxDuplicates]. Does nothing for a mug that is not owned.
  void setDuplicates(String mugId, int count) {
    final old = value.entries[mugId];
    if (old == null || old.mark != Mark.owned) return;
    _setEntry(
      mugId,
      old.copyWith(duplicates: count.clamp(0, CollectionEntry.maxDuplicates)),
    );
  }

  void _setEntry(String mugId, CollectionEntry? entry, {bool counts = true}) {
    // Nothing is saved in a read-only session: a change would only look kept.
    if (_readOnly) return;
    final entries = Map<String, CollectionEntry>.of(value.entries);
    var unknown = value.unknown;
    if (entry == null) {
      if (entries.remove(mugId) == null) return;
    } else {
      entries[mugId] = entry;
      // A new mark replaces an entry this app could not read.
      if (unknown.containsKey(mugId)) {
        unknown = Map.unmodifiable(Map.of(unknown)..remove(mugId));
      }
    }
    if (counts) _dataRevision++;
    _publish(
      CollectionState(
        entries: Map.unmodifiable(entries),
        settings: value.settings,
        loaded: value.loaded,
        unknown: unknown,
      ),
    );
  }

  // Settings.

  /// Changes the settings: `store.updateSettings((s) => s.copyWith(sort: ...))`.
  /// Like a mark, it changes nothing in a [readOnly] session.
  void updateSettings(AppSettings Function(AppSettings current) change) {
    if (_readOnly) return;
    final next = change(value.settings);
    if (next == value.settings) return;
    _publish(
      CollectionState(
        entries: value.entries,
        settings: next,
        loaded: value.loaded,
        unknown: value.unknown,
      ),
    );
  }

  // Saving.

  /// The stored document for [state]: the text `user_data.json` holds, and the
  /// `collection.json` of a backup.
  static String encode(CollectionState state) => jsonEncode({
    'schema': schema,
    'entries': {
      ...state.unknown,
      for (final e in state.entries.entries) e.key: e.value.toJson(),
    },
    'settings': state.settings.toJson(),
  });

  /// The document as it is now, with any unsaved change included. Used by the
  /// backup export.
  Future<String> document() async {
    await flush();
    return encode(value);
  }

  /// Replaces the whole collection, the settings and the photos with [state]
  /// and the photos in the [CollectionFile.staged] folder. The replaced ones
  /// are set aside for Undo ([undoable]) and returned. Throws like
  /// [restoreSetAside].
  Future<SetAsideCollection> replaceAll(CollectionState state) async {
    final replaced = await _swap(
      () => file.stage(encode(state)),
      keepForUndo: true,
      byUndo: false,
    );
    _swapped(replaced);
    return replaced;
  }

  /// The newest set-aside collection (see [CollectionFile.setAside]) that this
  /// app can read and that has at least one mug, or null. Those kept for Undo
  /// are in [undoable].
  Future<SetAsideCollection?> newestSetAside() async =>
      (await _setAside()).where((a) => a.until == null).firstOrNull;

  /// [newestSetAside], but only when nothing was set aside after it, not even
  /// a file this app cannot read; else null.
  Future<SetAsideCollection?> lastSetAside() async {
    final aside = await newestSetAside();
    if (aside == null) return null;
    final all = await file.setAside();
    return all.isEmpty || all.first.path == aside.file.path ? aside : null;
  }

  /// The collections that a copy, or an Undo, replaced: each can be put back
  /// with [restoreSetAside] until [SetAsideCollection.until]. Newest first.
  Future<List<SetAsideCollection>> undoable() async => [
    for (final a in await _setAside())
      if (a.until != null) a,
  ]..sort((a, b) => b.until!.compareTo(a.until!));

  Future<List<SetAsideCollection>> _setAside() async {
    final found = <SetAsideCollection>[];
    for (final f in await file.setAside()) {
      try {
        final state = decode(await f.readAsString());
        if (state == null) continue;
        if (state.entries.isEmpty && state.unknown.isEmpty) continue;
        final mark = await file.undoMark(f);
        found.add(
          SetAsideCollection(
            f,
            state,
            mark?.at ?? await f.lastModified(),
            until: mark?.at.add(CollectionFile.undoKept),
            byUndo: mark?.byUndo ?? false,
            deletable:
                mark != null &&
                !_now().isBefore(CollectionFile.promiseEnd(mark.at)),
          ),
        );
      } catch (_) {
        // Not readable: try the next one.
      }
    }
    return found;
  }

  /// Puts [aside] back as the collection, with its photos. The current
  /// collection and its photos, with every change made to them, are set aside
  /// instead, so the swap loses nothing (see [CollectionFile]). They are kept
  /// the same way as [aside] was: for Undo, or for good. Throws when it cannot
  /// be done: nothing changed, or, when it broke off half way, the session is
  /// [readOnly] and the next start finishes it.
  Future<void> restoreSetAside(SetAsideCollection aside) async {
    final undo = aside.until != null;
    // The button of a row is "Undo", or "Get them back" when an Undo made it.
    final replaced = await _swap(
      () async => aside.file,
      keepForUndo: undo,
      byUndo: !aside.byUndo,
    );
    _swapped(replaced, from: aside.file);
  }

  /// Moves [keptBadFile] along with the collections of a swap: [from] came
  /// back (null: a copy did), [replaced] went out.
  void _swapped(SetAsideCollection replaced, {File? from}) {
    final had = _keptBadFile;
    _keptBadFile = from != null && _unsolved.remove(from.path);
    if (had) _unsolved.add(replaced.file.path);
  }

  /// Deletes the kept collection [aside] for good, with its photos and scan
  /// references, and nothing else. In the queue of saves and swaps, so none of
  /// them is half way. Throws, changing nothing, when it is not (any more) the
  /// collection the user saw, or may not go yet (see
  /// [CollectionFile.deleteKept]).
  Future<void> deleteKept(SetAsideCollection aside) {
    final done = _writing.then((_) {
      if (_readOnly) {
        throw const FileSystemException('A restore is not finished');
      }
      return file.deleteKept(
        aside.file,
        at: aside.at,
        now: _now(),
        isSame: (document) {
          final state = decode(document);
          return state != null && encode(state) == encode(aside.state);
        },
      );
    });
    _writing = done.then<void>((_) {}, onError: (_) {});
    return done;
  }

  /// Makes the collection in the file [incoming] gives the current one, and
  /// returns the one it replaced.
  Future<SetAsideCollection> _swap(
    Future<File> Function() incoming, {
    required bool keepForUndo,
    required bool byUndo,
  }) async {
    if (_readOnly) {
      throw const FileSystemException('The collection file cannot be read');
    }
    // A photo that is being saved ends up in the collection it was made for,
    // and none is written while the folders move. Outside the queue of saves,
    // because a photo save ends with one.
    return PhotoStore.alone((await file.documents()).path, () {
      // In the same queue as every save: two writes at once would share the
      // side file. While the files swap, the session is read-only: no save,
      // mark or photo delete may work on a collection that is on its way out.
      final done = _writing.then((_) async {
        // A swap before this one broke off: its files must stay as they are.
        if (_readOnly) {
          throw const FileSystemException('A restore is not finished');
        }
        _readOnly = _swapping = true;
        final old = value;
        final at = _now();
        final CollectionState next;
        final File to;
        final bool finished;
        try {
          await file.write(encode(old));
          final from = await incoming();
          // What the file holds, not what it held when it was listed: the next
          // save writes this over it.
          final read = decode(await from.readAsString());
          if (read == null) {
            throw FileSystemException('Not a collection', from.path);
          }
          next = read;
          to = await file.freeSetAside();
          finished = await file.restore(
            from,
            to: to,
            undoAt: keepForUndo ? at : null,
            byUndo: byUndo,
          );
        } catch (_) {
          // Nothing changed: the session goes on, with any change not saved
          // yet.
          _readOnly = _swapping = false;
          if (_dirty) unawaited(flush());
          // A page drawn meanwhile may have taken the session for locked.
          if (!_disposed) notifyListeners();
          rethrow;
        }
        if (!finished) {
          _moveFailed = true;
          _swapping = false;
          if (!_disposed) notifyListeners();
          throw const FileSystemException('The restore is not finished');
        }
        _readOnly = _swapping = false;
        _published(next);
        return SetAsideCollection(
          to,
          old,
          at,
          until: keepForUndo ? at.add(CollectionFile.undoKept) : null,
          byUndo: byUndo,
        );
      });
      _writing = done.then<void>((_) {}, onError: (_) {});
      return done;
    });
  }

  /// [state] took the place of the whole collection on disk: saves of the old
  /// one that still wait are dropped.
  void _published(CollectionState state) {
    _replaced++;
    _timer?.cancel();
    _timer = null;
    _dirty = false;
    _dataRevision++;
    if (_disposed) return;
    _saveFailed.value = false;
    value = state;
  }

  /// Publishes [state] and saves it soon. Every change waits [saveDelay] after
  /// the last one, so a burst of taps is one write.
  void _publish(CollectionState state) {
    if (_disposed) return;
    value = state;
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(saveDelay, () => unawaited(flush()));
  }

  /// Writes any unsaved change now and completes when the file is written.
  /// Never throws. The app calls it when it goes to the background.
  Future<void> flush() => _flush();

  /// Like [flush], but says whether everything is on disk: true when the file
  /// holds the collection as it was when this was called, false when a write
  /// failed (disk full or similar; the change stays and is tried again after
  /// [retryDelay], at the next change or at the next flush). Code that deletes a file because of a change in the collection
  /// (the old format of a photo) deletes only after a true answer.
  Future<bool> flushChecked() => _flush();

  Future<bool> _flush() {
    _timer?.cancel();
    _timer = null;
    // Never "it is saved": photos are deleted on that answer.
    if (_readOnly) return Future.value(false);
    if (_dirty) {
      _dirty = false;
      final text = encode(value);
      final replaced = _replaced;
      final done = _writing.then((_) async {
        // An import replaced the file after this text was made: it is stale.
        // So it is when a restore broke off half way.
        if (replaced != _replaced || _readOnly) return false;
        try {
          await file.write(text);
          if (!_disposed) _saveFailed.value = false;
          return true;
        } catch (_) {
          // Disk full or similar: keep the change and try again.
          _dirty = true;
          if (!_disposed) {
            _timer ??= Timer(retryDelay, () => unawaited(flush()));
            _saveFailed.value = true;
          }
          return false;
        }
      });
      _writing = done;
      return done;
    }
    // Nothing new to write: the answer is whether the writes in flight worked.
    return _writing.then((_) => !_dirty);
  }
}

/// A collection file that was set aside (it could not be read at a start, or
/// a restore replaced it), ready to be put back.
@immutable
class SetAsideCollection {
  const SetAsideCollection(
    this.file,
    this.state,
    this.at, {
    this.until,
    this.byUndo = false,
    this.deletable = false,
  });

  final File file;
  final CollectionState state;

  /// When it was set aside.
  final DateTime at;

  /// The first day it may go, when it is kept for Undo; it is often kept
  /// longer ([CollectionFile.tidy]). Null: kept for good.
  final DateTime? until;

  /// True when the button "Undo" replaced it (see [UndoMark]).
  final bool byUndo;

  /// True when [until] is over, so the user may delete it
  /// ([CollectionStore.deleteKept], which looks again).
  final bool deletable;
}
