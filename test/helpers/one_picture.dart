import 'dart:io';

import 'package:mukihylly/data/catalog_images.dart';
import 'package:mukihylly/data/image_pack_repository.dart';

import 'fake_pack.dart';
import 'stand_in_mug.dart';

/// Catalog pictures that are on the phone for the mugs in [ids].
CatalogImages picturesOf(Set<String> ids) {
  final refresh = FakeRefresh();
  return ShotPictures(
    pack: ImagePackRepository(
      documents: () async => Directory.systemTemp,
      refresh: refresh,
    ),
    refresh: refresh,
    pics: {for (final id in ids) id: tinyPng},
  );
}
