import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';

/// The bundled sample catalog, read without the asset bundle.
Catalog sampleCatalog() {
  final json = jsonDecode(
    File('assets/catalog/sample.json').readAsStringSync(),
  );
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

/// A collection store that is already loaded, with nothing on disk. Its file
/// points at a missing folder, and tests that change it never wait for a save.
/// The store is disposed when the test ends, so a change that schedules a save
/// (the list hint counts its views) leaves no timer behind. Call it inside a
/// test or a `setUp`.
CollectionStore fakeCollection({
  Map<String, CollectionEntry> entries = const {},
  AppSettings settings = const AppSettings(),
  DateTime Function()? now,
}) {
  // Its own folder: a checked save (`flushChecked`) really writes the file.
  final dir = Directory.systemTemp.createTempSync('fake-collection');
  final store = CollectionStore(
    file: CollectionFile(() async => dir),
    saveDelay: const Duration(days: 1),
    now: now,
  );
  addTearDown(() {
    store.dispose();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  store.value = CollectionState(
    entries: entries,
    settings: settings,
    loaded: true,
  );
  return store;
}
