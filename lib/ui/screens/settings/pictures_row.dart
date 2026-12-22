// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/image_pack_state.dart';
import '../../../strings.dart';
import '../../catalog_refresh_scope.dart';
import '../../image_pack_scope.dart';
import 'pack_row.dart';

/// The "Mug pictures" row of Settings: the image pack. Only this row rebuilds
/// while a download progresses.
class PicturesRow extends StatelessWidget {
  const PicturesRow({super.key});

  @override
  Widget build(BuildContext context) {
    final pack = ImagePackScope.of(context);
    final manifest = CatalogRefreshScope.of(context).manifest;
    return PackRow(
      pack: pack,
      view: packView(pack.value, manifest),
      entry: manifest?.images,
      texts: PackTexts(
        title: Strings.picturesTitle,
        notDownloadedNoSize: Strings.picturesState,
        notDownloaded: Strings.picturesNotDownloaded,
        downloaded: Strings.picturesDownloaded,
        switchedOff: Strings.picturesSwitchedOff,
        downloadAskTitle: Strings.picturesDownloadAskTitle,
        updateAskTitle: Strings.picturesUpdateAskTitle,
        downloadAskNoSize: Strings.picturesDownloadAskNoSize,
        downloadAsk: Strings.picturesDownloadAsk,
        removeAskTitle: Strings.picturesRemoveAskTitle,
        removeAsk: Strings.picturesRemoveAsk,
      ),
    );
  }
}
