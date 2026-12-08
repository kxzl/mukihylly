import 'dart:async';

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'data/catalog_repository.dart';
import 'data/collection_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = CatalogRepository.fromConfig();
  // The repository never throws: a failure ends up in its state.
  unawaited(repository.load());
  // A small file read that never throws: a missing or bad file gives defaults.
  // It is awaited so the first frame already has the theme and the marks.
  final collection = CollectionStore.fromConfig();
  await collection.load();
  runApp(MukihyllyApp(repository: repository, collection: collection));
}
