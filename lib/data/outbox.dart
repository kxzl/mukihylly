/// The unsent report and photo, and their sending.
///
/// They hold personal text. They are kept in `<app support>/outbox/`, which is
/// in no backup rule of Android and not in the user's own copy. A draft goes
/// when the relay says it has it, when the user deletes it, or [Outbox.keep]
/// after it was last changed. The code of a sent report stays as long, or until
/// it has been shown. Nothing here is logged.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart' as crypto;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../config.dart';
import '../logic/feedback.dart';
import '../logic/relay_code.dart';
import '../models/drafts.dart';
import 'relay_client.dart';

/// Keeps at most one report and one photo. Use one instance in the app: it
/// makes its writes wait for each other and never runs one send twice. A screen
/// takes an [Outbox] in its constructor, with [Outbox.app] as the default, so
/// that widget tests do not share its lock.
///
/// Every file goes to a `.tmp` name first and is renamed, and the photo is
/// written before the JSON that names it, so the app can be killed at any
/// point. Sending again after that is safe: the id is on the phone before the
/// first request, and the relay answers a known id with the code.
class Outbox {
  Outbox({required this.support, this.relay, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  /// The one outbox of the app. Without a relay address it only keeps drafts.
  static final Outbox app = Outbox._fromConfig();

  factory Outbox._fromConfig() {
    final url = AppConfig.relayUrl;
    return Outbox(
      support: getApplicationSupportDirectory,
      relay: url == null ? null : RelayClient(base: url, client: http.Client()),
    );
  }

  /// How long an unsent draft stays.
  static const Duration keep = Duration(days: 30);

  /// A file younger than this may be a save in progress: a sweep leaves it.
  static const Duration _settled = Duration(hours: 1);

  final Future<Directory> Function() support;

  /// Null: nothing is ever sent.
  final RelayClient? relay;
  final DateTime Function() _now;

  Future<void> _last = Future.value();
  (ReportContent, Future<RelayAnswer>)? _sendingReport;
  ({_PhotoSend args, Completer<void> cancel, Future<RelayAnswer> answer})?
  _sendingPhoto;
  int _cancels = 0;

  /// True while a photo is on its way.
  bool get sendingPhoto => _sendingPhoto != null;

  // ---- the report ----

  /// The saved report, or null.
  Future<ReportDraft?> report() => _locked(_readReport);

  /// Saves what is in the form; call it as the user types. The same content
  /// keeps its id. Empty content deletes the draft and gives null. Throws a
  /// [FileSystemException] when it cannot be written.
  Future<ReportDraft?> saveReport(ReportContent content) => _locked(() async {
    final old = await _readReport();
    if (content.isEmpty) {
      await _delete(await _file(_reportName));
      return null;
    }
    if (old != null && old.content == content) return old;
    final draft = ReportDraft(
      id: newSendId(),
      content: content,
      edited: _now(),
    );
    await _write(_reportName, draft.toJson());
    return draft;
  });

  /// Throws a [FileSystemException] when the draft is still there.
  Future<void> deleteReport() => _locked(() async {
    final file = await _file(_reportName);
    await _delete(file);
    if (await file.exists()) throw const FileSystemException('Not deleted');
  });

  /// The code of the last report the relay took, until [codeSeen].
  Future<String?> sentCode() => _locked(_readSent);

  /// The user has seen [code]. Never throws.
  Future<void> codeSeen(String code) => _locked(() async {
    try {
      if (await _readSent() == code) await _delete(await _file(_sentName));
    } catch (_) {
      // Shown once more, then.
    }
  });

  /// Saves [content] and sends it. [details] goes with it only when the
  /// content says so. Never throws. While a send runs, the same content gets
  /// its answer; other content is saved and gets [RelayProblem.later], and is
  /// not sent by itself.
  Future<RelayAnswer> sendReport(
    ReportContent content, {
    FeedbackDetails? details,
  }) {
    final running = _sendingReport;
    if (running != null) {
      if (running.$1 == content) return running.$2;
      return saveReport(content).then(
        (_) => const RelayNotSent(RelayProblem.later),
        onError: (_) => const RelayNotSent(RelayProblem.notSaved),
      );
    }
    final send = _sendReport(content, details);
    _sendingReport = (content, send);
    return send.whenComplete(() => _sendingReport = null);
  }

  Future<RelayAnswer> _sendReport(
    ReportContent content,
    FeedbackDetails? details,
  ) async {
    final ReportDraft? draft;
    try {
      draft = await saveReport(content);
    } catch (_) {
      return const RelayNotSent(RelayProblem.notSaved);
    }
    final text = content.text.trim();
    if (draft == null || text.isEmpty || draft.refused) {
      return const RelayNotSent(RelayProblem.bad);
    }
    final relay = this.relay;
    if (relay == null) return const RelayNotSent(RelayProblem.off);
    final email = content.email.trim();
    final sent = draft.content.withDetails ? _details(details) : null;
    final answer = await relay.report({
      'id': draft.id,
      'kind': content.kind.name,
      'text': content.text,
      if (email.isNotEmpty) 'email': email,
      if (sent != null && sent.isNotEmpty) 'details': sent,
    }, relayCode(draft.id));
    try {
      await _locked(() async {
        // Before the draft goes, so a killed app still has the code.
        if (answer case RelaySent(:final code)) await _keepCode(code);
        // Only what was sent: the user may have typed on meanwhile.
        final now = await _readReport();
        if (now == null || now.id != draft!.id) return;
        if (answer is RelaySent) {
          await _delete(await _file(_reportName));
        } else if (answer case RelayNotSent(problem: RelayProblem.bad)) {
          await _write(
            _reportName,
            ReportDraft(
              id: now.id,
              content: now.content,
              edited: now.edited,
              refused: true,
            ).toJson(),
          );
        }
      });
    } catch (_) {
      // The draft stays; sending it again gives the same answer.
    }
    return answer;
  }

  /// The code and the time, nothing of what was written.
  Future<void> _keepCode(String code) async {
    try {
      await _write(_sentName, {
        'v': 1,
        'code': code,
        'sent': _now().toUtc().toIso8601String(),
      });
    } catch (_) {
      // A full phone: the page still shows it, and the draft goes.
    }
  }

  static Map<String, String>? _details(FeedbackDetails? d) {
    if (d == null) return null;
    return {
      for (final (key, value) in [
        ('version', d.version),
        ('android', d.android),
        ('phone', d.phone),
        ('language', d.language),
        ('textSize', '${d.textSize}%'),
      ])
        if (value != null && value.isNotEmpty) key: _short(value),
    };
  }

  /// The relay takes 80 code points.
  static String _short(String s) => String.fromCharCodes(s.runes.take(80));

  // ---- the photo ----

  /// The saved photo, or null.
  Future<PhotoDraft?> photo() => _locked(_readPhoto);

  /// The picture of [draft], to show it.
  Future<File> photoFile(PhotoDraft draft) => _file(draft.fileName);

  /// Takes over [clean], a JPEG with nothing hidden in it, as the photo of
  /// [mug], in place of any draft; [clean] is deleted once stored. Throws a
  /// [FileSystemException] when it cannot be written, and the draft that was
  /// there stays.
  Future<PhotoDraft> savePhoto(File clean, {required String mug}) async {
    final (sha, bytes) = await _measure(clean.path);
    final draft = await _locked(() async {
      final old = await _readPhoto();
      if (old != null && old.sha256 == sha && old.mug == mug) return old;
      // A send of the photo this replaces is pointless now.
      cancelPhotoSend();
      final draft = PhotoDraft(
        id: newSendId(),
        mug: mug,
        sha256: sha,
        bytes: bytes,
        created: _now(),
      );
      final target = await _file(draft.fileName);
      await target.parent.create(recursive: true);
      final part = File('${target.path}.tmp');
      try {
        await clean.copy(part.path);
        await part.rename(target.path);
        await _write(_photoName, draft.toJson());
      } catch (_) {
        await _delete(part);
        if (old?.fileName != draft.fileName) await _delete(target);
        rethrow;
      }
      if (old != null && old.fileName != draft.fileName) {
        await _delete(await _file(old.fileName));
      }
      return draft;
    });
    if (clean.absolute.path != (await _file(draft.fileName)).absolute.path) {
      await _delete(clean);
    }
    return draft;
  }

  /// Deletes the photo draft, and stops a send of it.
  Future<void> deletePhoto() {
    cancelPhotoSend();
    return _locked(() async {
      final draft = await _readPhoto();
      await _delete(await _file(_photoName));
      if (draft != null) await _delete(await _file(draft.fileName));
    });
  }

  /// Sends the photo that the page shows, [shown], with what the user ticked
  /// and filled in for it. [terms] is the version of the permission text they
  /// ticked now. Never throws. If the saved photo is another one by the time
  /// it is its turn, nothing is sent ([RelayProblem.noDraft]).
  ///
  /// While a send runs, the same photo and words get its answer and anything
  /// else gets [RelayProblem.later]: nothing waits to be sent later. After a
  /// cancelled send (also by a retake) the call waits for it to end.
  Future<RelayAnswer> sendPhoto({
    required PhotoDraft shown,
    required String terms,
    required String lang,
    required String version,
    String credit = '',
    String email = '',
  }) => _photoSend((
    // Not the id: other words give a new one.
    sha256: shown.sha256,
    mug: shown.mug,
    terms: terms,
    lang: lang,
    version: version,
    credit: credit.trim(),
    email: email.trim(),
  ));

  Future<RelayAnswer> _photoSend(_PhotoSend args) {
    final running = _sendingPhoto;
    if (running == null) {
      final cancel = Completer<void>();
      final answer = _sendPhoto(args, cancel);
      _sendingPhoto = (args: args, cancel: cancel, answer: answer);
      return answer.whenComplete(() => _sendingPhoto = null);
    }
    if (!running.cancel.isCompleted) {
      return running.args == args
          ? running.answer
          : Future.value(const RelayNotSent(RelayProblem.later));
    }
    final cancels = _cancels;
    return running.answer.then(
      (_) => cancels == _cancels
          ? _photoSend(args)
          : Future.value(const RelayNotSent(RelayProblem.cancelled)),
    );
  }

  /// Stops the photo send, if any, and one that waits for it. The draft stays.
  void cancelPhotoSend() {
    _cancels++;
    final cancel = _sendingPhoto?.cancel;
    if (cancel != null && !cancel.isCompleted) cancel.complete();
  }

  Future<RelayAnswer> _sendPhoto(
    _PhotoSend args,
    Completer<void> cancel,
  ) async {
    final PhotoDraft draft;
    final File file;
    try {
      final saved = await _locked(() async {
        // A stopped send writes no words onto what may be another photo.
        if (cancel.isCompleted) return null;
        // Asked here, in the lock: a save may have replaced the photo since
        // the tap, and the words are only for the one the page showed.
        final now = await _readPhoto();
        if (now == null || now.sha256 != args.sha256 || now.mug != args.mug) {
          return null;
        }
        return _consent(now, args.credit, args.email, args.terms);
      });
      if (cancel.isCompleted) {
        return const RelayNotSent(RelayProblem.cancelled);
      }
      if (saved == null) return const RelayNotSent(RelayProblem.noDraft);
      draft = saved;
      file = await photoFile(draft);
    } catch (_) {
      return const RelayNotSent(RelayProblem.notSaved);
    }
    if (draft.refused case final refused?) {
      return RelayNotSent(
        refused == PhotoRefusal.photo ? RelayProblem.photo : RelayProblem.bad,
      );
    }
    final relay = this.relay;
    if (relay == null) return const RelayNotSent(RelayProblem.off);

    final code = relayCode(draft.id);
    final body = <String, Object?>{
      'id': draft.id,
      'mug': draft.mug,
      'bytes': draft.bytes,
      'sha256': draft.sha256,
      'terms': draft.terms,
      if (draft.credit.isNotEmpty) 'credit': draft.credit,
      if (draft.email.isNotEmpty) 'email': draft.email,
      'lang': _short(args.lang),
      'version': _short(args.version),
    };
    Future<RelayAnswer?> reserve() =>
        relay.reservePhoto(body, code, cancel: cancel);
    Future<RelayAnswer?> upload() =>
        relay.uploadPhoto(file, draft.bytes, draft.id, code, cancel: cancel);
    // A reservation the relay no longer has is made once more.
    var answer = await reserve() ?? await upload();
    answer ??= await reserve() ?? await upload();
    answer ??= const RelayNotSent(RelayProblem.later);

    final refusal = switch (answer) {
      RelayNotSent(problem: RelayProblem.bad) => PhotoRefusal.bad,
      RelayNotSent(problem: RelayProblem.photo) => PhotoRefusal.photo,
      _ => null,
    };
    try {
      await _locked(() async {
        final now = await _readPhoto();
        if (now == null || now.id != draft.id) return;
        if (answer is RelaySent) {
          await _delete(await _file(_photoName));
          await _delete(file);
        } else if (refusal != null) {
          await _write(_photoName, _copy(now, refused: refusal).toJson());
        }
      });
    } catch (_) {
      // The draft stays; sending it again gives the same answer.
    }
    return answer;
  }

  /// The draft with these words. A change gets a new id.
  Future<PhotoDraft> _consent(
    PhotoDraft old,
    String credit,
    String email,
    String terms,
  ) async {
    if (old.credit == credit && old.email == email && old.terms == terms) {
      return old;
    }
    final draft = PhotoDraft(
      // Nothing was sent under the first id while there were no terms.
      id: old.terms.isEmpty ? old.id : newSendId(),
      mug: old.mug,
      sha256: old.sha256,
      bytes: old.bytes,
      created: old.created,
      credit: credit,
      email: email,
      terms: terms,
      // A picture that was not taken stays not taken, whatever the words.
      refused: old.refused == PhotoRefusal.photo ? old.refused : null,
    );
    await _write(_photoName, draft.toJson());
    return draft;
  }

  static PhotoDraft _copy(PhotoDraft d, {required PhotoRefusal refused}) =>
      PhotoDraft(
        id: d.id,
        mug: d.mug,
        sha256: d.sha256,
        bytes: d.bytes,
        created: d.created,
        credit: d.credit,
        email: d.email,
        terms: d.terms,
        refused: refused,
      );

  /// Hash and size, off the UI thread.
  static Future<(String, int)> _measure(String path) => Isolate.run(() {
    final bytes = File(path).readAsBytesSync();
    return (crypto.sha256.convert(bytes).toString(), bytes.length);
  });

  // ---- the files ----

  static const String _reportName = 'report.json';
  static const String _photoName = 'photo.json';
  static const String _sentName = 'sent.json';

  /// Deletes drafts older than [keep] and what a killed app left behind. Call
  /// it at start. Never throws.
  Future<void> sweep() => _locked(() async {
    try {
      // Reading drops an expired draft or code.
      await _readReport();
      await _readSent();
      final photo = await _readPhoto();
      final folder = (await _file(_photoName)).parent;
      if (!await folder.exists()) return;
      // A draft this version cannot read (cut, or from a newer app) is left
      // alone, with its picture, until it is old.
      final unread = photo == null && await (await _file(_photoName)).exists();
      await for (final item in folder.list()) {
        if (item is! File) continue;
        final name = item.uri.pathSegments.last;
        final isDraft = name == _reportName || name == _photoName;
        final modified = await item.lastModified();
        if (_now().difference(modified) < _settled) continue;
        final old = _expired(modified);
        final orphan =
            name.endsWith('.tmp') ||
            (name.endsWith('.jpg') && !unread && name != photo?.fileName);
        if (orphan || (old && (isDraft ? await _unreadable(name) : unread))) {
          await _delete(item);
        }
      }
    } catch (_) {
      // The next start tries again.
    }
  });

  bool _expired(DateTime since) => _now().difference(since) >= keep;

  Future<bool> _unreadable(String name) async {
    final json = await _read(name);
    try {
      if (json == null) return true;
      name == _reportName
          ? ReportDraft.fromJson(json)
          : PhotoDraft.fromJson(json);
      return false;
    } catch (_) {
      return true;
    }
  }

  Future<ReportDraft?> _readReport() async {
    final json = await _read(_reportName);
    if (json == null) return null;
    try {
      final draft = ReportDraft.fromJson(json);
      if (!_expired(draft.edited)) return draft;
      await _delete(await _file(_reportName));
    } catch (_) {
      // Another version or shape.
    }
    return null;
  }

  Future<String?> _readSent() async {
    final json = await _read(_sentName);
    if (json == null) return null;
    try {
      if (!_expired(DateTime.parse(json['sent'] as String))) {
        return json['code'] as String;
      }
    } catch (_) {
      // Not a code of ours.
    }
    await _delete(await _file(_sentName));
    return null;
  }

  Future<PhotoDraft?> _readPhoto() async {
    final json = await _read(_photoName);
    if (json == null) return null;
    try {
      final draft = PhotoDraft.fromJson(json);
      final file = await _file(draft.fileName);
      if (!_expired(draft.created) &&
          await file.exists() &&
          await file.length() == draft.bytes) {
        return draft;
      }
      // Expired, or the picture is gone or cut: nothing left to send.
      await _delete(await _file(_photoName));
      await _delete(file);
    } catch (_) {
      // Another version or shape.
    }
    return null;
  }

  /// The JSON object in [name], or null. A parse error is swallowed here: its
  /// message would quote the user's text.
  Future<Map<String, Object?>?> _read(String name) async {
    try {
      final json = jsonDecode(await (await _file(name)).readAsString());
      return json is Map<String, Object?> ? json : null;
    } catch (_) {
      return null;
    }
  }

  Future<File> _file(String name) async =>
      File('${(await support()).path}/outbox/$name');

  Future<void> _write(String name, Map<String, Object?> json) async {
    final file = await _file(name);
    await file.parent.create(recursive: true);
    final part = File('${file.path}.tmp');
    try {
      await part.writeAsString(jsonEncode(json), flush: true);
      await part.rename(file.path);
    } catch (_) {
      await _delete(part);
      rethrow;
    }
  }

  static Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // Not there, or the next sweep gets it.
    }
  }

  /// Runs [job] after the jobs before it.
  Future<T> _locked<T>(Future<T> Function() job) {
    final result = _last.then((_) => job());
    _last = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}

typedef _PhotoSend = ({
  String sha256,
  String mug,
  String terms,
  String lang,
  String version,
  String credit,
  String email,
});
