import 'dart:async';

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'data/catalog_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = CatalogRepository.fromConfig();
  // The repository never throws: a failure ends up in its state.
  unawaited(repository.load());
  runApp(MukihyllyApp(repository: repository));
}
