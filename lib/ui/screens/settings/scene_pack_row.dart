// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/image_pack_state.dart';
import '../../../data/scene_pack_repository.dart';
import '../../../models/manifest.dart';
import '../../../strings.dart';
import '../../catalog_refresh_scope.dart';
import '../../pencil/pencil.dart';
import '../../scene_pack_scope.dart';
import 'note_row.dart';

/// The "Extra scenes" row of Settings, next to the mug pictures: the free
/// scene pack, its size and the buttons that fit its state. Download, Update
/// and Remove ask first, in the same way as the pictures. Only this row
/// rebuilds while a download progresses.
class ScenePackRow extends StatelessWidget {
  const ScenePackRow({super.key});

  @override
  Widget build(BuildContext context) {
    final pack = ScenePackScope.of(context);
    final manifest = CatalogRefreshScope.of(context).manifest;
    final state = pack.value;
    final view = scenePackView(state, manifest);
    final entry = manifest?.scenes;
    final size = entry?.bytes;
    final sized = size == null ? null : Strings.fileSize(size);
    final installed = state.installedVersion != null;

    return NoteRow(
      title: Strings.scenePackTitle,
      state: switch (view) {
        PackView.notDownloaded || PackView.switchedOff =>
          sized == null
              ? Strings.scenePackNotDownloadedNoSize
              : Strings.scenePackNotDownloaded(sized),
        PackView.downloading =>
          state.percent == null
              ? Strings.picturesDownloadingNoSize
              : Strings.picturesDownloading(state.percent!),
        PackView.downloaded => Strings.scenePackDownloaded,
        PackView.updateAvailable =>
          sized == null
              ? Strings.picturesUpdateAvailableNoSize
              : Strings.picturesUpdateAvailable(sized),
      },
      error: state.error,
      actions: [
        if (view == PackView.notDownloaded && entry != null)
          PencilButton(
            pullTab: true,
            onPressed: () => _askDownload(context, pack, entry, update: false),
            label: Strings.picturesDownloadButton,
          ),
        if (view == PackView.updateAvailable && entry != null)
          PencilButton(
            pullTab: true,
            onPressed: () => _askDownload(context, pack, entry, update: true),
            label: Strings.picturesUpdateButton,
          ),
        if (view == PackView.downloading)
          PencilButton(
            pullTab: true,
            primary: false,
            index: 1,
            onPressed: pack.cancel,
            label: Strings.picturesCancelButton,
          ),
        if (installed && view != PackView.downloading)
          PencilButton(
            pullTab: true,
            primary: false,
            index: 2,
            onPressed: () => _askRemove(context, pack),
            label: Strings.picturesRemoveButton,
          ),
      ],
    );
  }

  Future<void> _askDownload(
    BuildContext context,
    ScenePackRepository pack,
    ManifestFile entry, {
    required bool update,
  }) async {
    final size = entry.bytes;
    final confirmed = await showPencilConfirm(
      context,
      title: update
          ? Strings.scenePackUpdateAskTitle
          : Strings.scenePackDownloadAskTitle,
      message: size == null
          ? Strings.scenePackDownloadAskNoSize
          : Strings.scenePackDownloadAsk(Strings.fileSize(size)),
      confirmLabel: update
          ? Strings.picturesUpdateButton
          : Strings.picturesDownloadButton,
      cancelLabel: Strings.dialogCancel,
    );
    if (confirmed) pack.download();
  }

  Future<void> _askRemove(
    BuildContext context,
    ScenePackRepository pack,
  ) async {
    final confirmed = await showPencilConfirm(
      context,
      title: Strings.scenePackRemoveAskTitle,
      message: Strings.scenePackRemoveAsk,
      confirmLabel: Strings.picturesRemoveButton,
      cancelLabel: Strings.dialogCancel,
    );
    if (confirmed) pack.remove();
  }
}
