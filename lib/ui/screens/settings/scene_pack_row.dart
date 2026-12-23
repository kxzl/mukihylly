// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/image_pack_state.dart';
import '../../../strings.dart';
import '../../catalog_refresh_scope.dart';
import '../../scene_pack_scope.dart';
import 'pack_row.dart';

/// The "Extra scenes" row of Settings, next to the mug pictures: the free
/// scene pack. Only this row rebuilds while a download progresses.
class ScenePackRow extends StatelessWidget {
  const ScenePackRow({super.key});

  @override
  Widget build(BuildContext context) {
    final pack = ScenePackScope.of(context);
    final manifest = CatalogRefreshScope.of(context).manifest;
    return PackRow(
      pack: pack,
      view: scenePackView(pack.value, manifest),
      entry: manifest?.scenes,
      texts: PackTexts(
        title: Strings.scenePackTitle,
        notDownloadedNoSize: Strings.scenePackNotDownloadedNoSize,
        notDownloaded: Strings.scenePackNotDownloaded,
        downloaded: Strings.scenePackDownloaded,
        downloadAskTitle: Strings.scenePackDownloadAskTitle,
        updateAskTitle: Strings.scenePackUpdateAskTitle,
        downloadAskNoSize: Strings.scenePackDownloadAskNoSize,
        downloadAsk: Strings.scenePackDownloadAsk,
        removeAskTitle: Strings.scenePackRemoveAskTitle,
        removeAsk: Strings.scenePackRemoveAsk,
      ),
    );
  }
}
