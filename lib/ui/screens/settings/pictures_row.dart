// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/image_pack_state.dart';
import '../../../strings.dart';
import '../../catalog_refresh_scope.dart';
import '../../image_pack_scope.dart';
import 'download_row.dart';

/// The "Mug pictures" row of Settings: the image pack. Only this row rebuilds
/// while a download progresses.
class PicturesRow extends StatelessWidget {
  const PicturesRow({super.key});

  @override
  Widget build(BuildContext context) {
    final pack = ImagePackScope.of(context);
    final manifest = CatalogRefreshScope.of(context).manifest;
    return PackDownloadRow(
      id: 'settings-pictures',
      pack: pack,
      view: packView(pack.value, manifest),
      entry: manifest?.images,
      primary: true,
      words: PackWords(
        title: Strings.picturesTitle,
        why: Strings.picturesWhy,
        newOnes: Strings.picturesNew,
        done: Strings.picturesHere,
        get: Strings.picturesGet,
        getNoSize: Strings.picturesGetNoSize,
        getNew: Strings.picturesGetNew,
        getNewNoSize: Strings.picturesGetNewNoSize,
        missing: Strings.picturesState,
      ),
    );
  }
}
