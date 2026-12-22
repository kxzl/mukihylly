import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A file server in memory that answers `Range` requests and can cut the
/// connection after a chosen number of bytes. Nothing opens a socket.
class RangeHost {
  /// File bodies by path, like `/data/model.tflite`.
  final Map<String, Uint8List> files = {};

  /// Paths whose next answer breaks off after this many bytes of its body.
  final Map<String, int> cutAfter = {};

  /// Paths whose next answer fails with this error instead of the file.
  final Map<String, Object> failWith = {};

  /// Status codes to answer instead of the file, by path.
  final Map<String, int> failing = {};

  /// False makes the server send the whole file, whatever is asked.
  bool ranges = true;

  /// Added to the start a 206 answer claims, for a confused server.
  int rangeShift = 0;

  /// Every request as `path` or `path bytes=12-`.
  final List<String> requests = [];

  /// The requests for paths that end in [suffix].
  List<String> asked(String suffix) => [
    for (final r in requests)
      if (r.split(' ').first.endsWith(suffix)) r,
  ];

  http.Client client() => MockClient.streaming((request, _) async {
    final path = request.url.path;
    final range = request.headers['Range'];
    requests.add(range == null ? path : '$path $range');
    final status = failing[path];
    if (status != null) return _answer(status, const []);
    final body = files[path];
    if (body == null) return _answer(404, const []);
    var start = 0;
    if (ranges && range != null) {
      start = int.parse(range.substring('bytes='.length, range.length - 1));
      if (start >= body.length) {
        return _answer(416, const [], {'content-range': '*/${body.length}'});
      }
    }
    final rest = body.sublist(start);
    final partial = ranges && range != null;
    return http.StreamedResponse(
      _send(rest, cutAfter.remove(path), failWith.remove(path)),
      partial ? 206 : 200,
      contentLength: rest.length,
      headers: {
        if (partial)
          'content-range':
              'bytes ${start + rangeShift}-${body.length - 1}/${body.length}',
      },
    );
  });

  static http.StreamedResponse _answer(
    int status,
    List<int> body, [
    Map<String, String> headers = const {},
  ]) => http.StreamedResponse(
    Stream.value(body),
    status,
    contentLength: body.length,
    headers: headers,
  );

  static Stream<List<int>> _send(
    Uint8List body,
    int? cut,
    Object? error,
  ) async* {
    final end = cut ?? (error == null ? body.length : 0);
    for (var i = 0; i < end; i += 700) {
      yield body.sublist(i, i + 700 < end ? i + 700 : end);
    }
    if (error != null) throw error;
    if (cut != null) throw http.ClientException('Connection closed');
  }
}
