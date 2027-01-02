import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/catalog.dart';
import '../models/manifest.dart';
import '../models/sponsors.dart';
import '../strings.dart';
import 'catalog_cache.dart';
import 'catalog_repository.dart';
import 'download_failure.dart';

/// Where a refresh stands.
enum RefreshPhase { idle, running, upToDate, updated, failed }

/// The result of the last refresh, for the Settings row.
@immutable
class RefreshState {
  const RefreshState(
    this.phase, {
    this.updated,
    this._error,
    this.errorText,
    this.failure,
  });

  static const RefreshState idle = RefreshState(RefreshPhase.idle);

  final RefreshPhase phase;

  /// The publish date of the new catalog, after [RefreshPhase.updated].
  final String? updated;

  /// A message for the user after [RefreshPhase.failed].
  String? get error => errorText?.call() ?? _error;
  final String? _error;

  /// [error] as a text that is looked up when it is read, so it follows a
  /// change of language.
  final String Function()? errorText;

  /// What broke the check, after [RefreshPhase.failed] from a fetch.
  final DownloadFailure? failure;
}

/// Checks the manifest and brings in a newer catalog (`docs/SPEC.md`, section
/// 6, Manifest). It runs on request, never as a service: [checkDaily] after
/// the first frame and [checkNow] from Settings.
///
/// It also holds the last manifest, so the rest of the app can read the
/// image kill switch ([imagesEnabled]) and the image pack entry. The manifest
/// is kept on the phone, so both still hold after a restart with no network.
class CatalogRefresh extends ChangeNotifier {
  /// An empty [manifestUrl] means nothing is fetched.
  CatalogRefresh({
    required this.repository,
    required this.manifestUrl,
    this.newClient = http.Client.new,
    this.now = DateTime.now,
    this.manifestTimeout = const Duration(seconds: 10),
    this.downloadTimeout = const Duration(seconds: 30),
    this.minInterval = const Duration(hours: 24),
  });

  /// The refresh the app uses.
  factory CatalogRefresh.fromConfig(CatalogRepository repository) =>
      CatalogRefresh(repository: repository, manifestUrl: AppConfig.catalogUrl);

  final CatalogRepository repository;

  /// The address of `manifest.json`.
  final String manifestUrl;

  /// Makes the client for one check. It is closed afterwards, which also drops
  /// a request that timed out.
  final http.Client Function() newClient;

  /// The clock, so tests can move time.
  final DateTime Function() now;
  final Duration manifestTimeout;
  final Duration downloadTimeout;

  /// The shortest time between two automatic checks.
  final Duration minInterval;

  CatalogCache get _cache => repository.cache;

  RefreshState _state = RefreshState.idle;
  Manifest? _manifest;
  Sponsors _sponsors = Sponsors.none;

  /// The hash of the stored sponsors file: a manifest that names the same
  /// hash needs no download.
  String? _sponsorsSha;
  bool _restored = false;

  /// False while the catalog on screen could not be stored: the next start
  /// has the old one and must not be told "not changed".
  bool _catalogKept = true;
  Future<RefreshState>? _running;

  /// True while the running check says nothing about itself.
  bool _quiet = false;
  bool _disposed = false;

  /// The result of the last refresh.
  RefreshState get state => _state;

  /// The last manifest seen, from this run or the stored copy. Null before
  /// [restore] has finished or when there never was one.
  Manifest? get manifest => _manifest;

  /// The public sponsors, from the stored list: empty until a list has been
  /// fetched once. Works offline.
  Sponsors get sponsors => _sponsors;

  /// True once [restore] has read the stored manifest.
  bool get restored => _restored;

  /// Whether catalog pictures may be fetched and shown: the build allows them
  /// ([AppConfig.catalogPictures]) and the kill switch is not on. Only `false`
  /// in the manifest turns the switch on.
  bool get imagesEnabled =>
      AppConfig.catalogPictures && (_manifest?.imagesEnabled ?? true);

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _set({RefreshState? state, Manifest? manifest}) {
    if (_disposed) return;
    if (state != null) _state = state;
    if (manifest != null) _manifest = manifest;
    notifyListeners();
  }

  /// Reads the stored manifest. Never throws: none, or a bad one, leaves the
  /// manifest null.
  Future<void> restore() async {
    try {
      final bytes = await _cache.readManifest();
      if (bytes != null) _manifest = await _parseManifest(bytes);
    } catch (_) {
      _manifest = null;
    }
    try {
      final bytes = AppConfig.sponsors ? await _cache.readSponsors() : null;
      if (bytes != null) {
        _sponsors = Sponsors.parse(bytes);
        _sponsorsSha = sha256.convert(bytes).toString();
      }
    } catch (_) {
      _sponsors = Sponsors.none;
      _sponsorsSha = null;
    }
    _restored = true;
    if (!_disposed) notifyListeners();
  }

  /// Starts [checkDaily] once the first frame is on screen, so the cached
  /// catalog is never held up. Call it after `runApp`.
  void checkAfterFirstFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) => checkDaily());
  }

  /// A check unless the last good one was less than [minInterval] ago, in which
  /// case it sends no request and the state stays as it is.
  Future<RefreshState> checkDaily() => _start(force: false);

  /// A check that ignores [minInterval]. A call during a running check joins
  /// it.
  Future<RefreshState> checkNow() => _start(force: true);

  /// True in a build with a catalog address while the phone has no list of
  /// mugs: the first one needs the internet.
  bool get awaitingFirstCatalog =>
      manifestUrl.isNotEmpty && repository.value.catalog == null;

  /// A check now if the phone still has no list of mugs, else nothing. With
  /// [quiet] the screens do not show that it runs, only what came of it.
  Future<void> checkIfNoCatalog({bool quiet = false}) async {
    if (manifestUrl.isEmpty) return;
    await repository.load();
    if (awaitingFirstCatalog) await _start(force: true, quiet: quiet);
  }

  Future<RefreshState> _start({required bool force, bool quiet = false}) {
    final running = _running;
    if (running != null) {
      // A tap during a quiet check: show that one.
      if (_quiet && !quiet) {
        _quiet = false;
        _set(state: const RefreshState(RefreshPhase.running));
      }
      return running;
    }
    _quiet = quiet;
    return _running = _check(force).whenComplete(() => _running = null);
  }

  /// Never throws: a failure ends up in [state] and the old files stay.
  Future<RefreshState> _check(bool force) async {
    if (!_restored) await restore();
    if (manifestUrl.isEmpty) {
      if (force) _fail(() => Strings.catalogNoSource);
      return _state;
    }
    // The local catalog must be in, so its version can be compared.
    await repository.load();
    final stamp = await _cache.readStamp();
    final checked = stamp.checked;
    // With no list at all, the last check counts for nothing.
    if (!force && checked != null && repository.value.catalog != null) {
      final age = now().difference(checked);
      if (!age.isNegative && age < minInterval) return _state;
    }
    if (!_quiet) _set(state: const RefreshState(RefreshPhase.running));
    http.Client? client;
    try {
      client = newClient();
      await _run(client, stamp);
    } on UnsupportedManifestSchema {
      _fail(() => Strings.catalogNeedsNewApp);
    } on UnsupportedCatalogSchema {
      // Checked, and the same answer comes until the app is updated: not the
      // whole catalog again at every start. The old ETag stays.
      await _stamp(etag: stamp.etag);
      _fail(() => Strings.catalogNeedsNewApp);
    } catch (e) {
      _fail(() => Strings.catalogLoadFailed, downloadFailureOf(e));
    } finally {
      client?.close();
    }
    return _state;
  }

  void _fail(String Function() message, [DownloadFailure? failure]) => _set(
    state: RefreshState(
      RefreshPhase.failed,
      errorText: message,
      failure: failure,
    ),
  );

  Future<void> _run(http.Client client, RefreshStamp stamp) async {
    final uri = Uri.parse(manifestUrl);
    // The ETag belongs to the stored manifest: without one, ask for it all.
    final etag = stamp.etag;
    final response = await _get(
      client,
      uri,
      max: _maxManifestBytes,
      timeout: manifestTimeout,
      headers: {
        'If-None-Match': ?(_manifest == null || repository.value.catalog == null
            ? null
            : etag),
      },
    );

    if (response.statusCode == 304) {
      await _syncSponsors(client);
      await _stamp(etag: etag);
      _set(state: const RefreshState(RefreshPhase.upToDate));
      return;
    }
    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}', uri);
    }

    final manifest = await _parseManifest(response.bodyBytes);
    // The manifest is kept at once, so a kill switch works even if the catalog
    // download below fails. Its ETag is kept only after the catalog is in.
    // With a file that could not be kept, the old ETag stays: a 304 would hide
    // the new one for good.
    var newEtag = response.headers['etag'];
    try {
      await _cache.writeManifest(response.bodyBytes);
    } catch (_) {
      // Still good for this run.
      newEtag = etag;
    }
    _set(manifest: manifest);
    await _syncSponsors(client);

    final shown = repository.value.catalog;
    if (shown != null && shown.version >= manifest.version) {
      await _stamp(etag: _catalogKept ? newEtag : etag);
      _set(state: const RefreshState(RefreshPhase.upToDate));
      return;
    }

    final (catalog, kept) = await _download(client, manifest.catalog);
    _catalogKept = kept;
    await _stamp(etag: kept ? newEtag : etag);
    repository.adopt(catalog);
    _set(
      state: RefreshState(
        RefreshPhase.updated,
        updated: manifest.updated ?? catalog.updated,
      ),
    );
  }

  /// The address of a file the manifest names, which is relative to the
  /// manifest URL or absolute. Throws a [FormatException] for anything that is
  /// not an https address: Dart does not follow Android's block of cleartext.
  /// http is left for a host on this machine, in development.
  Uri resolveUrl(String url) {
    final uri = Uri.parse(manifestUrl).resolve(url);
    const local = {'localhost', '127.0.0.1', '10.0.2.2'};
    if (uri.scheme != 'https' &&
        !(uri.scheme == 'http' && local.contains(uri.host))) {
      throw FormatException('Not a web address: $url');
    }
    return uri;
  }

  /// The most a manifest and a catalog may weigh. The real ones are far below;
  /// this only stops a broken host from filling the memory.
  static const int _maxManifestBytes = 1024 * 1024;
  static const int _maxCatalogBytes = 20 * 1024 * 1024;

  /// Fetches [uri]. Throws when the body is larger than [max] bytes, as soon as
  /// it is.
  Future<http.Response> _get(
    http.Client client,
    Uri uri, {
    required int max,
    required Duration timeout,
    Map<String, String> headers = const {},
  }) {
    Future<http.Response> read() async {
      final response = await client.send(
        http.Request('GET', uri)..headers.addAll(headers),
      );
      final body = BytesBuilder(copy: false);
      await for (final chunk in response.stream) {
        if (body.length + chunk.length > max) {
          throw FormatException('The file is too large', uri);
        }
        body.add(chunk);
      }
      return http.Response.bytes(
        body.takeBytes(),
        response.statusCode,
        headers: response.headers,
      );
    }

    return read().timeout(timeout);
  }

  /// Downloads the catalog file, checks it, caches it and returns it, and
  /// whether it could be cached. The old cache stays until the new bytes have
  /// passed every check.
  Future<(Catalog, bool)> _download(
    http.Client client,
    ManifestFile file,
  ) async {
    final uri = resolveUrl(file.url);
    final response = await _get(
      client,
      uri,
      max: _maxCatalogBytes,
      timeout: downloadTimeout,
    );
    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}', uri);
    }
    final bytes = response.bodyBytes;
    if (file.bytes != null && file.bytes != bytes.length) {
      throw const FormatException('Catalog has the wrong size');
    }
    if (sha256.convert(bytes).toString() != file.sha256) {
      throw const FormatException('Catalog hash does not match');
    }
    final catalog = await CatalogRepository.parse(bytes);
    try {
      await _cache.write(bytes);
    } catch (_) {
      // The new catalog is still good for this run; the old cache stays.
      return (catalog, false);
    }
    return (catalog, true);
  }

  /// The most a sponsors list may weigh, whatever the manifest says.
  static const int _maxSponsorsBytes = 200000;

  /// Brings in the sponsors list when the manifest names one that is not on
  /// the phone yet. It never fails the refresh: the page is a thank-you, so a
  /// bad or missing list leaves the stored one as it is.
  Future<void> _syncSponsors(http.Client client) async {
    final file = _manifest?.sponsors;
    if (!AppConfig.sponsors) return;
    if (file == null || file.sha256 == _sponsorsSha) return;
    try {
      final response = await _get(
        client,
        resolveUrl(file.url),
        max: _maxSponsorsBytes,
        timeout: downloadTimeout,
      );
      final bytes = response.bodyBytes;
      if (response.statusCode != 200 ||
          (file.bytes != null && file.bytes != bytes.length) ||
          sha256.convert(bytes).toString() != file.sha256) {
        return;
      }
      final parsed = Sponsors.parse(bytes);
      try {
        await _cache.writeSponsors(bytes);
      } catch (_) {
        // Still good for this run.
      }
      _sponsors = parsed;
      _sponsorsSha = file.sha256;
      _set();
    } catch (_) {
      // Keep the stored list.
    }
  }

  Future<void> _stamp({required String? etag}) async {
    try {
      await _cache.writeStamp(RefreshStamp(checked: now(), etag: etag));
    } catch (_) {
      // The next start just checks again.
    }
  }

  /// The manifest is a few hundred bytes, so it is parsed here.
  static Future<Manifest> _parseManifest(Uint8List bytes) async {
    final json = jsonDecode(utf8.decode(bytes));
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Manifest is not a JSON object');
    }
    return Manifest.fromJson(json);
  }
}
