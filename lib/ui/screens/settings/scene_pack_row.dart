// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/image_pack_state.dart';
import '../../../strings.dart';
import '../../catalog_refresh_scope.dart';
import '../../scene_pack_scope.dart';
import 'download_row.dart';

/// The "Extra scenes" row of Settings, next to the mug pictures: the free
/// scene pack. Only this row rebuilds while a download progresses.
class ScenePackRow extends StatelessWidget {
  const ScenePackRow({super.key});

  @override
  Widget build(BuildContext context) {
    final pack = ScenePackScope.of(context);
    final manifest = CatalogRefreshScope.of(context).manifest;
    return PackDownloadRow(
      id: 'settings-scenes',
      pack: pack,
      view: scenePackView(pack.value, manifest),
      entry: manifest?.scenes,
      words: PackWords(
        title: Strings.scenePackTitle,
        why: Strings.scenesWhy,
        newOnes: Strings.scenesNew,
        done: Strings.scenePackDownloaded,
        get: Strings.scenesGet,
        getNoSize: Strings.scenesGetNoSize,
        getNew: Strings.scenesGetNew,
        getNewNoSize: Strings.scenesGetNewNoSize,
        missing: Strings.scenePackNotDownloadedNoSize,
      ),
    );
  }
}
