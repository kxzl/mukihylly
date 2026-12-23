import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../config.dart';
import '../models/catalog.dart';
import '../strings.dart';
import 'catalog_cache.dart';

/// What the app has of the catalog right now.
@immutable
class CatalogState {
  const CatalogState({this.catalog, this.error});

  /// Null until something is loaded.
  final Catalog? catalog;

  /// A message for the user if the last load failed. [catalog] stays usable.
  final String? error;
}

/// Loads the catalog and publishes it: the copy on the phone, then any newer
/// one that `CatalogRefresh` hands to [adopt].
class CatalogRepository extends ValueNotifier<CatalogState> {
  CatalogRepository({required this.cache, this.loadBundled = _loadBundledAsset})
    : super(const CatalogState());

  /// The repository the app uses. A build with a catalog address never shows
  /// the bundled sample catalog: its mugs are made up, and marks on them would
  /// vanish when the real list arrives.
  factory CatalogRepository.fromConfig({
    String catalogUrl = AppConfig.catalogUrl,
    CatalogCache cache = const CatalogCache(getApplicationDocumentsDirectory),
  }) => CatalogRepository(
    cache: cache,
    loadBundled: catalogUrl.isEmpty ? _loadBundledAsset : _noBundled,
  );

  final CatalogCache cache;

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

  /// Publishes the cached or bundled catalog. Never throws: a failure ends up
  /// in [CatalogState.error]. A call during a running load joins it.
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
    return value;
  }

  /// Publishes a catalog that was downloaded, checked and cached.
  void adopt(Catalog catalog) => _publish(CatalogState(catalog: catalog));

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
      return bytes == null ? null : await parse(bytes);
    } catch (_) {
      return null;
    }
  }

  /// Every catalog is decoded and parsed here, off the UI thread. Throws
  /// [UnsupportedCatalogSchema] or a [FormatException] for a bad one.
  static Future<Catalog> parse(Uint8List bytes) =>
      compute(_decodeCatalog, bytes);

  static Future<Uint8List> _noBundled() async =>
      throw const FormatException('No bundled catalog in this build');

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
