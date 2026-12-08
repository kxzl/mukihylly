import 'dart:async';

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'data/catalog_refresh.dart';
import 'data/catalog_repository.dart';
import 'data/image_pack_repository.dart';
import 'data/collection_store.dart';
import 'data/review_gateway.dart';
import 'data/store_purchase_gateway.dart';
import 'data/support_store.dart';
import 'data/treat_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = CatalogRepository.fromConfig();
  // The repository never throws: a failure ends up in its state.
  unawaited(repository.load());
  // Reads the stored manifest, so the image kill switch holds with no network.
  final refresh = CatalogRefresh.fromConfig(repository);
  unawaited(refresh.restore());
  // Reads the version of the pack on the phone. Never throws.
  final imagePack = ImagePackRepository.fromConfig(refresh);
  unawaited(imagePack.restore());
  // A small file read that never throws: a missing or bad file gives defaults.
  // It is awaited so the first frame already has the theme and the marks.
  final collection = CollectionStore.fromConfig();
  await collection.load();
  // Only builds the objects: the store is not asked anything until after the
  // first frame (listening) or until the Thanks screen opens (products).
  final support = SupportStore(
    gateway: StorePurchaseGateway.forThisPhone(),
    collection: collection,
  );
  runApp(
    MukihyllyApp(
      repository: repository,
      collection: collection,
      refresh: refresh,
      support: support,
      treat: TreatStore(
        collection: collection,
        reviews: StoreReviewGateway.forThisPhone(),
      ),
      imagePack: imagePack,
    ),
  );
  // Waits for the first frame, never throws, and runs at most once a day.
  refresh.checkAfterFirstFrame();
}
