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

  /// The catalog shipped with the app, used when there is no good cache.
  final Future<Uint8List> Function() loadBundled;

  Future<CatalogState>? _running;

  /// Publishes the cached or bundled catalog, then fetches a new one. Never
  /// throws: a failure ends up in [CatalogState.error]. A call during a running
  /// load joins it.
  Future<CatalogState> load() =>
      _running ??= _load().whenComplete(() => _running = null);

  Future<CatalogState> _load() async {
    final shown =
        value.catalog ??
        await _tryRead(cache.read) ??
        await _tryRead(loadBundled);
    value = CatalogState(
      catalog: shown,
      error: shown == null ? Strings.catalogLoadFailed : null,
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
      value = CatalogState(catalog: catalog);
    } on UnsupportedCatalogSchema {
      value = CatalogState(catalog: shown, error: Strings.catalogNeedsNewApp);
    } catch (_) {
      value = CatalogState(catalog: shown, error: Strings.catalogLoadFailed);
    }
    return value;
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
