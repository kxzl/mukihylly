import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The address of the fake manifest. Nothing is fetched from it: every request
/// goes to a [FakeHost].
const String manifestUrl = 'https://example.org/data/manifest.json';

/// The hex SHA-256 of [bytes].
String sha256Of(List<int> bytes) => sha256.convert(bytes).toString();

/// A catalog with one mug and the given [version].
Uint8List catalogBytes(
  int version, {
  String id = 'new-mug',
  int schema = 1,
}) => Uint8List.fromList(
  utf8.encode(
    '{"schema": $schema, "version": $version, "updated": "2026-12-0$version", '
    '"mugs": [{"id": "$id", "name": "Fresh Mug"}]}',
  ),
);

/// A `manifest.json` for [catalog] and, if given, an image [pack] and a
/// [sponsors] list (published as `sponsors.json`).
Uint8List manifestBytes({
  int version = 2,
  Uint8List? catalog,
  String? catalogHash,
  bool? imagesEnabled,
  Uint8List? pack,
  int packVersion = 1,
  int schema = 1,
  Uint8List? sponsors,
  String? sponsorsHash,
}) {
  final body = catalog ?? catalogBytes(version);
  return Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'schema': schema,
        'version': version,
        'updated': '2026-12-0$version',
        'images_enabled': ?imagesEnabled,
        'files': {
          'catalog': {
            'url': 'catalog.v$version.json',
            'sha256': catalogHash ?? sha256Of(body),
          },
          if (pack != null)
            'images': {
              'url': 'images.v$packVersion.pack',
              'sha256': sha256Of(pack),
              'bytes': pack.length,
              'version': packVersion,
            },
          if (sponsors != null)
            'sponsors': {
              'url': 'sponsors.json',
              'sha256': sponsorsHash ?? sha256Of(sponsors),
              'bytes': sponsors.length,
            },
        },
      }),
    ),
  );
}

/// A static host that lives in memory: files by name, the manifest with an
/// `ETag`, and a log of every request. Nothing opens a socket.
class FakeHost {
  FakeHost();

  /// File bodies by path, like `/data/catalog.v2.json`.
  final Map<String, Uint8List> files = {};

  /// Status codes to answer instead of the file, by path.
  final Map<String, int> failing = {};

  /// Paths whose body is cut to half before it is sent.
  final Set<String> cutOff = {};

  /// When set, the manifest is not answered before it completes.
  Future<void>? hold;

  /// The `ETag` of the manifest. Change it when the manifest changes.
  String etag = '"m1"';

  /// Every request as `GET /data/manifest.json` (with ` if-none-match=...`
  /// when the header was sent).
  final List<String> requests = [];

  /// The number of requests for paths that end in [suffix].
  int count(String suffix) =>
      requests.where((r) => r.split(' ')[1].endsWith(suffix)).length;

  /// Publishes [manifest] and the files it names (the catalog, the image
  /// [pack], the [sponsors] list).
  void publish(
    Uint8List manifest, {
    Uint8List? catalog,
    int version = 2,
    Uint8List? pack,
    int packVersion = 1,
    Uint8List? sponsors,
    String? newEtag,
  }) {
    files['/data/manifest.json'] = manifest;
    if (catalog != null) files['/data/catalog.v$version.json'] = catalog;
    if (pack != null) files['/data/images.v$packVersion.pack'] = pack;
    if (sponsors != null) files['/data/sponsors.json'] = sponsors;
    if (newEtag != null) etag = newEtag;
  }

  /// A client that talks to this host.
  http.Client client() => MockClient.streaming((request, _) async {
    final path = request.url.path;
    final match = request.headers['If-None-Match'];
    requests.add('GET $path${match == null ? '' : ' if-none-match=$match'}');
    if (path.endsWith('manifest.json')) await hold;
    final failure = failing[path];
    final body = files[path];
    int status;
    List<int> bytes = const [];
    Map<String, String> headers = const {};
    if (failure != null) {
      status = failure;
    } else if (body == null) {
      status = 404;
    } else if (path.endsWith('manifest.json') && match == etag) {
      status = 304;
      headers = {'etag': etag};
    } else {
      status = 200;
      bytes = cutOff.contains(path) ? body.sublist(0, body.length ~/ 2) : body;
      headers = path.endsWith('manifest.json') ? {'etag': etag} : {};
    }
    return http.StreamedResponse(
      Stream.value(bytes),
      status,
      contentLength: bytes.length,
      headers: headers,
    );
  });
}
