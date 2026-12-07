import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../config.dart';
import '../models/catalog.dart';
import '../strings.dart';
import 'catalog_cache.dart';

/// Where a new catalog comes from.
abstract interface class CatalogSource {
  /// The bytes of the catalog file. Throws on any failure.
  Future<Uint8List> fetch();
}

/// Downloads the catalog file from [url].
class HttpCatalogSource implements CatalogSource {
  const HttpCatalogSource(
    this.url, {
    this.newClient = http.Client.new,
    this.timeout = const Duration(seconds: 10),
  });

  final String url;

  /// Makes the client for one fetch. It is closed afterwards, which also drops
  /// a request that timed out.
  final http.Client Function() newClient;
  final Duration timeout;

  @override
  Future<Uint8List> fetch() async {
    final uri = Uri.parse(url);
    final client = newClient();
    try {
      final response = await client.get(uri).timeout(timeout);
      if (response.statusCode != 200) {
        throw http.ClientException('HTTP ${response.statusCode}', uri);
      }
      return response.bodyBytes;
    } finally {
      client.close();
    }
  }
}

/// What the app has of the catalog right now.
@immutable
class CatalogState {
  const CatalogState({this.catalog, this.error});

  /// Null until something is loaded.
  final Catalog? catalog;

  /// A message for the user if the last load failed. [catalog] stays usable.
  final String? error;
}

/// Loads the catalog and publishes it: first the copy on the phone, then the
/// one from [source].
class CatalogRepository extends ValueNotifier<CatalogState> {
  /// A null [source] means nothing is fetched.
  CatalogRepository({
    required this.cache,
    this.source,
    this.loadBundled = _loadBundledAsset,
  }) : super(const CatalogState());

  /// The repository the app uses.
  factory CatalogRepository.fromConfig() => CatalogRepository(
    cache: const CatalogCache(getApplicationDocumentsDirectory),
    source: AppConfig.catalogUrl.isEmpty
        ? null
        : const HttpCatalogSource(AppConfig.catalogUrl),
  );

  final CatalogCache cache;
  final CatalogSource? source;

  /// The catalog shipped with the app, used when there is no good cache or the
  /// cache is older.
  final Future<Uint8List> Function() loadBundled;

  Future<CatalogState>? _running;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// A load can outlive the repository, so every new state goes through here.
  void _publish(CatalogState state) {
    if (!_disposed) value = state;
  }

  /// Publishes the cached or bundled catalog, then fetches a new one. Never
  /// throws: a failure ends up in [CatalogState.error]. A call during a running
  /// load joins it.
  Future<CatalogState> load() =>
      _running ??= _load().whenComplete(() => _running = null);

  Future<CatalogState> _load() async {
    final shown = value.catalog ?? await _newestLocal();
    _publish(
      CatalogState(
        catalog: shown,
        error: shown == null ? Strings.catalogLoadFailed : null,
      ),
    );

    final source = this.source;
    if (source == null) return value;
    try {
      final bytes = await source.fetch();
      final catalog = await _parse(bytes);
      try {
        await cache.write(bytes);
      } catch (_) {
        // The new catalog is still good for this run; the old cache stays.
      }
      _publish(CatalogState(catalog: catalog));
    } on UnsupportedCatalogSchema {
      _publish(CatalogState(catalog: shown, error: Strings.catalogNeedsNewApp));
    } catch (_) {
      _publish(CatalogState(catalog: shown, error: Strings.catalogLoadFailed));
    }
    return value;
  }

  /// The cached or the bundled catalog, whichever has the higher version. The
  /// cache wins a tie. Null if neither is good.
  Future<Catalog?> _newestLocal() async {
    final (cached, bundled) = await (
      _tryRead(cache.read),
      _tryRead(loadBundled),
    ).wait;
    if (cached == null) return bundled;
    if (bundled == null) return cached;
    return bundled.version > cached.version ? bundled : cached;
  }

  /// A local copy, or null if it is missing or bad.
  static Future<Catalog?> _tryRead(Future<Uint8List?> Function() read) async {
    try {
      final bytes = await read();
      return bytes == null ? null : await _parse(bytes);
    } catch (_) {
      return null;
    }
  }

  /// Every catalog is decoded and parsed here, off the UI thread.
  static Future<Catalog> _parse(Uint8List bytes) =>
      compute(_decodeCatalog, bytes);

  static Future<Uint8List> _loadBundledAsset() async {
    final data = await rootBundle.load('assets/catalog/sample.json');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }
}

/// Runs in the background isolate. A catalog with no readable mug is bad.
Catalog _decodeCatalog(Uint8List bytes) {
  final json = jsonDecode(utf8.decode(bytes));
  if (json is! Map<String, dynamic>) {
    throw const FormatException('Catalog is not a JSON object');
  }
  final catalog = Catalog.fromJson(json);
  if (catalog.mugs.isEmpty) {
    throw const FormatException('Catalog has no mugs');
  }
  return catalog;
}
