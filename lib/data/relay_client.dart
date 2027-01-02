/// The requests to the relay (`tools/relay`). Nothing here logs, and no answer
/// or error text is kept.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// What came of a send.
@immutable
sealed class RelayAnswer {
  const RelayAnswer();
}

/// The relay has it. [code] is what the user quotes to have it deleted.
final class RelaySent extends RelayAnswer {
  const RelaySent(this.code);
  final String code;
}

/// The relay does not have it, as far as the app knows. The draft is kept.
final class RelayNotSent extends RelayAnswer {
  const RelayNotSent(this.problem, {this.reachedCode});
  final RelayProblem problem;

  /// The code of a report that may have reached the relay all the same.
  final String? reachedCode;
}

enum RelayProblem {
  /// The build has no relay address.
  off,

  /// The draft could not be written (a full phone); nothing was sent.
  notSaved,

  /// There is no photo to send, or the one the send was for is gone.
  noDraft,

  /// Refused (400, 413, 415): the same is not sent again. Offer e-mail.
  bad,

  /// 422: the picture was not taken. A new one is needed.
  photo,

  /// 409: this version of the app is too old to send photos.
  terms,

  /// 429: no room today. Try again tomorrow.
  full,

  /// Not now: the relay says so, or the server failed.
  later,

  /// No network, no answer in time, or an answer that is not the relay's (a
  /// Wi-Fi sign-in page, a redirect).
  noAnswer,

  /// The user stopped it. The relay may refuse a retry for 5 minutes.
  cancelled,
}

/// The three requests. Each answer of the relay is a small JSON object; what is
/// not one is [RelayProblem.noAnswer], or [RelayProblem.later] with a status of
/// 400 or more.
class RelayClient {
  RelayClient({
    required this.base,
    required this.client,
    this.reportTimeout = const Duration(seconds: 30),
    this.reserveTimeout = const Duration(seconds: 20),
    this.uploadTimeout = const Duration(minutes: 3),
  }) {
    if (!base.isScheme('https')) throw ArgumentError('https only');
  }

  final Uri base;
  final http.Client client;

  /// Longer than the relay's two calls to GitHub can take together.
  final Duration reportTimeout;
  final Duration reserveTimeout;
  final Duration uploadTimeout;

  /// `POST /v1/report`. [body] holds the id, whose code is [code].
  Future<RelayAnswer> report(Map<String, Object?> body, String code) async {
    final reply = await _post('/v1/report', body, reportTimeout, null);
    final sent = _sent(reply, code);
    if (sent != null) return sent;
    final problem = _problem(reply).problem;
    final mayHaveIt =
        reply.left &&
        (problem == RelayProblem.later || problem == RelayProblem.noAnswer) &&
        // Reports are switched off: it took nothing.
        reply.error != 'closed';
    return RelayNotSent(problem, reachedCode: mayHaveIt ? code : null);
  }

  /// `POST /v1/photo`. Null: go on and upload.
  Future<RelayAnswer?> reservePhoto(
    Map<String, Object?> body,
    String code, {
    Completer<void>? cancel,
  }) async {
    final reply = await _post('/v1/photo', body, reserveTimeout, cancel);
    if (reply.status == 200 && reply.json?['upload'] == true) {
      return reply.json?['ok'] == true ? null : _problem(reply);
    }
    return _sent(reply, code) ?? _problem(reply);
  }

  /// `PUT /v1/photo`, streamed from [file], which is [bytes] long. Null: the
  /// relay has no reservation for [id]; reserve again.
  Future<RelayAnswer?> uploadPhoto(
    File file,
    int bytes,
    String id,
    String code, {
    Completer<void>? cancel,
  }) async {
    final reply = await _exchange(
      'PUT',
      '/v1/photo',
      headers: {'content-type': 'image/jpeg', 'x-send-id': id},
      length: bytes,
      body: file.openRead,
      limit: uploadTimeout,
      cancel: cancel,
    );
    if (reply.status == 404 && reply.error == 'unknown') return null;
    return _sent(reply, code) ?? _problem(reply);
  }

  Future<_Reply> _post(
    String path,
    Map<String, Object?> body,
    Duration limit,
    Completer<void>? cancel,
  ) {
    final bytes = utf8.encode(jsonEncode(body));
    return _exchange(
      'POST',
      path,
      headers: {'content-type': 'application/json'},
      length: bytes.length,
      body: () => Stream.value(bytes),
      limit: limit,
      cancel: cancel,
    );
  }

  /// One request, given up after [limit] or when [cancel] completes. Never
  /// throws.
  Future<_Reply> _exchange(
    String method,
    String path, {
    required Map<String, String> headers,
    required int length,
    required Stream<List<int>> Function() body,
    required Duration limit,
    required Completer<void>? cancel,
  }) async {
    if (cancel?.isCompleted ?? false) return const _Reply.cancelled();
    final abort = Completer<void>();
    void stop() {
      if (!abort.isCompleted) abort.complete();
    }

    // Set once the request's body is taken: before that nothing has left.
    var left = false;
    final timer = Timer(limit, stop);
    unawaited(cancel?.future.then((_) => stop()));
    try {
      final request =
          _Request(method, base.replace(path: path), abort.future, () async* {
              left = true;
              yield* body();
            })
            ..followRedirects = false
            ..contentLength = length
            ..headers.addAll(headers);
      // Not only the abort trigger: not every client listens to it.
      final reply = await Future.any([
        _roundTrip(request),
        abort.future.then((_) => throw http.RequestAbortedException()),
      ]);
      return reply.after(left);
    } catch (_) {
      return cancel?.isCompleted ?? false
          ? const _Reply.cancelled()
          : _Reply.none(left: left);
    } finally {
      timer.cancel();
    }
  }

  /// The longest answer read; the relay's are under 100 bytes.
  static const int _maxAnswer = 4096;

  Future<_Reply> _roundTrip(http.BaseRequest request) async {
    final response = await client.send(request);
    final bytes = <int>[];
    await for (final chunk in response.stream) {
      bytes.addAll(chunk);
      if (bytes.length > _maxAnswer) return const _Reply.none();
    }
    Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      // A page from something between the phone and the relay.
    }
    return _Reply(
      response.statusCode,
      json is Map<String, Object?> ? json : null,
    );
  }

  /// [RelaySent] if the relay says it has it. The code must be the one the app
  /// made itself, so nothing else passes for the relay.
  static RelaySent? _sent(_Reply reply, String code) =>
      reply.status == 200 &&
          reply.json?['ok'] == true &&
          reply.json?['code'] == code
      ? RelaySent(code)
      : null;

  static RelayNotSent _problem(_Reply reply) {
    if (reply.wasCancelled) return const RelayNotSent(RelayProblem.cancelled);
    // Only the relay's own words count: a 400 from elsewhere must not mark
    // the draft as refused for good.
    final problem = switch ((reply.status, reply.error)) {
      (400 || 413 || 415, 'bad') => RelayProblem.bad,
      (422, 'photo') => RelayProblem.photo,
      (409, 'terms') => RelayProblem.terms,
      (429, 'full') => RelayProblem.full,
      _ when reply.error != null || reply.status >= 400 => RelayProblem.later,
      _ => RelayProblem.noAnswer,
    };
    return RelayNotSent(problem);
  }
}

class _Reply {
  const _Reply(this.status, this.json, {this.left = false})
    : wasCancelled = false;
  const _Reply.none({this.left = false})
    : status = 0,
      json = null,
      wasCancelled = false;
  const _Reply.cancelled()
    : status = 0,
      json = null,
      left = false,
      wasCancelled = true;

  /// Whether the request may have left the phone.
  final bool left;

  _Reply after(bool left) => _Reply(status, json, left: left);

  final int status;
  final Map<String, Object?>? json;
  final bool wasCancelled;

  /// The relay's error word, if this is a refusal of its.
  Object? get error => json?['ok'] == false ? json!['error'] : null;
}

/// A request with a known length, a streamed body and an abort trigger.
class _Request extends http.BaseRequest with http.Abortable {
  _Request(super.method, super.url, this.abortTrigger, this._body);

  @override
  final Future<void> abortTrigger;
  final Stream<List<int>> Function() _body;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_body());
  }
}
