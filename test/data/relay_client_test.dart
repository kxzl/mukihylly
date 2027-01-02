import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mukihylly/data/relay_client.dart';

const code = 'H9DX-PK61';
const id = 'AAAAAAAAAAAAAAAAAAAAAA';
final base = Uri.parse('https://relay.example');

http.Response answer(int status, Map<String, Object?> body) =>
    http.Response(jsonEncode(body), status);
http.Response refusal(int status, String error) =>
    answer(status, {'ok': false, 'error': error});

RelayClient relay(FutureOr<http.Response> Function(http.Request) handler) =>
    RelayClient(base: base, client: MockClient((r) async => handler(r)));

RelayProblem? problemOf(RelayAnswer? a) => a is RelayNotSent ? a.problem : null;

void main() {
  late File file;
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('relay_client');
    addTearDown(() => dir.delete(recursive: true));
    file = await File('${dir.path}/p.jpg').writeAsBytes(List.filled(9, 7));
  });

  test('http is refused', () {
    expect(
      () => RelayClient(
        base: Uri.parse('http://relay.example'),
        client: MockClient((_) async => http.Response('', 200)),
      ),
      throwsArgumentError,
    );
  });

  test('the timeouts are the plan\'s', () {
    final r = relay((_) => http.Response('', 200));
    expect(r.reserveTimeout, const Duration(seconds: 20));
    expect(r.uploadTimeout, const Duration(minutes: 3));
  });

  test('each request has the form the relay takes', () async {
    final seen = <(http.BaseRequest, List<int>)>[];
    final client = RelayClient(
      base: base,
      client: MockClient.streaming((request, body) async {
        seen.add((request, await body.toBytes()));
        final reply = request.method == 'POST'
            ? {'ok': true, 'upload': true}
            : {'ok': true, 'code': code};
        return http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode(reply))),
          200,
        );
      }),
    );
    expect(await client.reservePhoto({'id': id}, code), isNull);
    expect(await client.uploadPhoto(file, 9, id, code), isA<RelaySent>());

    final (post, json) = seen[0];
    expect(post.url.toString(), 'https://relay.example/v1/photo');
    expect(post.headers['content-type'], 'application/json');
    expect(post.contentLength, json.length);
    expect(post.followRedirects, isFalse);
    final (put, sent) = seen[1];
    expect(put.method, 'PUT');
    expect(put.url.toString(), 'https://relay.example/v1/photo');
    expect(put.headers['content-type'], 'image/jpeg');
    expect(put.headers['x-send-id'], id);
    expect(put.contentLength, 9);
    expect(put.followRedirects, isFalse);
    expect(sent, List.filled(9, 7));
  });

  test('each answer of the table', () async {
    const rows = [
      (400, 'bad', RelayProblem.bad),
      (413, 'bad', RelayProblem.bad),
      (415, 'bad', RelayProblem.bad),
      (409, 'terms', RelayProblem.terms),
      (422, 'photo', RelayProblem.photo),
      (429, 'full', RelayProblem.full),
      (503, 'closed', RelayProblem.later),
      (503, 'later', RelayProblem.later),
      (500, 'x', RelayProblem.later),
    ];
    for (final (status, word, problem) in rows) {
      final r = relay((_) => refusal(status, word));
      expect(problemOf(await r.report({}, code)), problem, reason: '$status');
      expect(
        problemOf(await r.reservePhoto({}, code)),
        problem,
        reason: '$status',
      );
      expect(
        problemOf(await r.uploadPhoto(file, 9, id, code)),
        problem,
        reason: '$status',
      );
    }
  });

  test('404 unknown asks for a new reservation, any other 404 waits', () async {
    final unknown = relay((_) => refusal(404, 'unknown'));
    expect(await unknown.uploadPhoto(file, 9, id, code), isNull);
    final gone = relay((_) => http.Response('', 404));
    expect(
      problemOf(await gone.uploadPhoto(file, 9, id, code)),
      RelayProblem.later,
    );
  });

  test('a code in the reservation answer means it is already in', () async {
    final r = relay((_) => answer(200, {'ok': true, 'code': code}));
    expect(await r.reservePhoto({}, code), isA<RelaySent>());
  });

  test('what is not the relay\'s answer is no answer', () async {
    final answers = [
      http.Response('<html>Sign in to the Wi-Fi</html>', 200),
      http.Response('<html>Bad request</html>', 400),
      http.Response('', 200),
      http.Response('[1]', 200),
      answer(200, {'ok': true}),
      answer(200, {'ok': true, 'code': 'AAAA-AAAA'}),
      answer(200, {'upload': true}),
      http.Response('x' * 100000, 200),
    ];
    for (final a in answers) {
      final r = relay((_) => a);
      // A server that failed is not a lost connection.
      final problem = a.statusCode >= 400
          ? RelayProblem.later
          : RelayProblem.noAnswer;
      expect(problemOf(await r.report({}, code)), problem);
      expect(problemOf(await r.reservePhoto({}, code)), problem);
    }
  });

  test('a redirect is not followed', () async {
    var requests = 0;
    final r = relay((request) {
      requests++;
      expect(request.followRedirects, isFalse);
      return http.Response(
        '',
        307,
        headers: {'location': 'https://other.example/v1/report'},
      );
    });
    expect(problemOf(await r.report({}, code)), RelayProblem.noAnswer);
    expect(requests, 1);
  });

  test('no network is no answer', () async {
    for (final error in [
      http.ClientException('no route'),
      const SocketException('no route'),
      const HandshakeException(),
    ]) {
      final r = relay((_) => throw error);
      expect(problemOf(await r.report({}, code)), RelayProblem.noAnswer);
      expect(
        problemOf(await r.uploadPhoto(file, 9, id, code)),
        RelayProblem.noAnswer,
      );
    }
  });

  test('no answer in time is no answer, and the request is aborted', () async {
    var aborted = 0;
    final client = RelayClient(
      base: base,
      client: MockClient.streaming((request, body) {
        (request as http.Abortable).abortTrigger!.then((_) => aborted++);
        return Completer<http.StreamedResponse>().future;
      }),
      reportTimeout: const Duration(milliseconds: 10),
      uploadTimeout: const Duration(milliseconds: 10),
    );
    expect(problemOf(await client.report({}, code)), RelayProblem.noAnswer);
    expect(
      problemOf(await client.uploadPhoto(file, 9, id, code)),
      RelayProblem.noAnswer,
    );
    expect(aborted, 2);
  });

  test('an answer that stops half way times out too', () async {
    final body = StreamController<List<int>>();
    addTearDown(body.close);
    final client = RelayClient(
      base: base,
      client: MockClient.streaming((_, _) async {
        body.add(utf8.encode('{"ok":'));
        return http.StreamedResponse(body.stream, 200);
      }),
      reportTimeout: const Duration(milliseconds: 10),
    );
    expect(problemOf(await client.report({}, code)), RelayProblem.noAnswer);
  });

  test('the code comes back when the report may have arrived', () async {
    Future<String?> reached(http.Client client) async {
      final answer = await RelayClient(
        base: base,
        client: client,
        reportTimeout: const Duration(milliseconds: 10),
      ).report({}, code);
      return (answer as RelayNotSent).reachedCode;
    }

    http.Client answers(http.Response response) =>
        MockClient((_) async => response);

    // Sent, then lost, late or failed.
    expect(
      await reached(MockClient((_) async => throw http.ClientException('x'))),
      code,
    );
    expect(
      await reached(MockClient((_) => Completer<http.Response>().future)),
      code,
    );
    expect(await reached(answers(refusal(503, 'later'))), code);
    expect(await reached(answers(http.Response('', 502))), code);
    // Nothing left the phone.
    expect(
      await reached(
        MockClient.streaming((_, _) async => throw http.ClientException('x')),
      ),
      isNull,
    );
    // The relay took nothing.
    expect(await reached(answers(refusal(503, 'closed'))), isNull);
    expect(await reached(answers(refusal(429, 'full'))), isNull);
    expect(await reached(answers(refusal(400, 'bad'))), isNull);
  });

  test('cancel stops a running upload, and none starts after it', () async {
    var requests = 0;
    final cancel = Completer<void>();
    final client = RelayClient(
      base: base,
      client: MockClient.streaming((_, _) {
        requests++;
        cancel.complete();
        return Completer<http.StreamedResponse>().future;
      }),
    );
    for (var i = 0; i < 2; i++) {
      expect(
        problemOf(await client.uploadPhoto(file, 9, id, code, cancel: cancel)),
        RelayProblem.cancelled,
      );
    }
    expect(requests, 1);
  });
}
