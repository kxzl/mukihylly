import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/models/catalog.dart';

/// The bundled sample catalog, read without the asset bundle.
Catalog sampleCatalog() {
  final json = jsonDecode(File('assets/catalog/sample.json').readAsStringSync());
  return Catalog.fromJson(json as Map<String, dynamic>);
}

/// A repository that already holds [catalog] (or an [error]) and never loads
/// or fetches anything.
CatalogRepository fakeRepository({Catalog? catalog, String? error}) {
  final repository = CatalogRepository(
    cache: CatalogCache(() async => Directory.systemTemp),
    loadBundled: () async => Uint8List(0),
  );
  repository.value = CatalogState(catalog: catalog, error: error);
  return repository;
}
