// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/image_pack_repository.dart';
import '../../../data/image_pack_state.dart';
import '../../../models/manifest.dart';
import '../../../strings.dart';
import '../../catalog_refresh_scope.dart';
import '../../image_pack_scope.dart';
import '../../pencil/pencil.dart';
import 'note_row.dart';

/// The "Mug pictures" row of Settings: the state of the image pack and the
/// buttons that fit it. Download, Update and Remove ask first. Only this row
/// rebuilds while a download progresses.
class PicturesRow extends StatelessWidget {
  const PicturesRow({super.key});

  @override
  Widget build(BuildContext context) {
    final pack = ImagePackScope.of(context);
    final manifest = CatalogRefreshScope.of(context).manifest;
    final state = pack.value;
    final view = packView(state, manifest);
    final entry = manifest?.images;
    final size = entry?.bytes;
    final sized = size == null ? null : Strings.fileSize(size);
    final installed = state.installedVersion != null;

    return NoteRow(
      title: Strings.picturesTitle,
      state: switch (view) {
        PackView.notDownloaded =>
          sized == null
              ? Strings.picturesState
              : Strings.picturesNotDownloaded(sized),
        PackView.downloading =>
          state.percent == null
              ? Strings.picturesDownloadingNoSize
              : Strings.picturesDownloading(state.percent!),
        PackView.downloaded => Strings.picturesDownloaded,
        PackView.updateAvailable =>
          sized == null
              ? Strings.picturesUpdateAvailableNoSize
              : Strings.picturesUpdateAvailable(sized),
        PackView.switchedOff => Strings.picturesSwitchedOff,
      },
      error: state.error,
      actions: [
        if (view == PackView.notDownloaded && entry != null)
          PencilButton(
            onPressed: () => _askDownload(context, pack, entry, update: false),
            label: Strings.picturesDownloadButton,
          ),
        if (view == PackView.updateAvailable && entry != null)
          PencilButton(
            onPressed: () => _askDownload(context, pack, entry, update: true),
            label: Strings.picturesUpdateButton,
          ),
        if (view == PackView.downloading)
          PencilButton(
            primary: false,
            index: 1,
            onPressed: pack.cancel,
            label: Strings.picturesCancelButton,
          ),
        if (installed && view != PackView.downloading)
          PencilButton(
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
    ImagePackRepository pack,
    ManifestFile entry, {
    required bool update,
  }) async {
    final size = entry.bytes;
    final confirmed = await _confirm(
      context,
      title: update
          ? Strings.picturesUpdateAskTitle
          : Strings.picturesDownloadAskTitle,
      // With no size in the manifest the dialog still says what happens.
      body: size == null
          ? Strings.picturesDownloadAskNoSize
          : Strings.picturesDownloadAsk(Strings.fileSize(size)),
      confirm: update
          ? Strings.picturesUpdateButton
          : Strings.picturesDownloadButton,
    );
    if (confirmed) pack.download();
  }

  Future<void> _askRemove(
    BuildContext context,
    ImagePackRepository pack,
  ) async {
    final confirmed = await _confirm(
      context,
      title: Strings.picturesRemoveAskTitle,
      body: Strings.picturesRemoveAsk,
      confirm: Strings.picturesRemoveButton,
    );
    if (confirmed) pack.remove();
  }

  static Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String confirm,
  }) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(Strings.dialogCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirm),
          ),
        ],
      ),
    );
    return answer ?? false;
  }
}
