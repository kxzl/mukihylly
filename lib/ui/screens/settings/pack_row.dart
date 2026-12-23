// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/image_pack_repository.dart';
import '../../../data/image_pack_state.dart';
import '../../../models/manifest.dart';
import '../../../strings.dart';
import '../../pencil/pencil.dart';
import 'note_row.dart';

/// The words of one downloadable pack's row. The words that only speak of
/// sizes, downloading and buttons are the same for every pack.
class PackTexts {
  const PackTexts({
    required this.title,
    required this.notDownloadedNoSize,
    required this.notDownloaded,
    required this.downloaded,
    this.switchedOff,
    required this.downloadAskTitle,
    required this.updateAskTitle,
    required this.downloadAskNoSize,
    required this.downloadAsk,
    required this.removeAskTitle,
    required this.removeAsk,
  });

  final String title;
  final String notDownloadedNoSize;
  final String Function(String size) notDownloaded;
  final String downloaded;

  /// Null for a pack with no kill switch: it reads as not downloaded.
  final String? switchedOff;
  final String downloadAskTitle;
  final String updateAskTitle;
  final String downloadAskNoSize;
  final String Function(String size) downloadAsk;
  final String removeAskTitle;
  final String removeAsk;
}

/// The Settings row of one downloadable pack: its state and the buttons that
/// fit it. [view] is what [pack] shows, [entry] what the manifest offers.
/// Download, Update and Remove ask first.
class PackRow extends StatelessWidget {
  const PackRow({
    super.key,
    required this.pack,
    required this.view,
    required this.entry,
    required this.texts,
  });

  final ImagePackRepository pack;
  final PackView view;
  final ManifestFile? entry;
  final PackTexts texts;

  @override
  Widget build(BuildContext context) {
    final state = pack.value;
    final entry = this.entry;
    final size = entry?.bytes;
    final sized = size == null ? null : Strings.fileSize(size);
    final installed = state.installedVersion != null;
    final notDownloaded = sized == null
        ? texts.notDownloadedNoSize
        : texts.notDownloaded(sized);

    return NoteRow(
      title: texts.title,
      state: switch (view) {
        PackView.notDownloaded => notDownloaded,
        PackView.downloading =>
          state.percent == null
              ? Strings.picturesDownloadingNoSize
              : Strings.picturesDownloading(state.percent!),
        PackView.downloaded => texts.downloaded,
        PackView.updateAvailable =>
          sized == null
              ? Strings.picturesUpdateAvailableNoSize
              : Strings.picturesUpdateAvailable(sized),
        PackView.switchedOff => texts.switchedOff ?? notDownloaded,
      },
      error: state.error,
      actions: [
        if (view == PackView.notDownloaded && entry != null)
          PencilButton(
            pullTab: true,
            onPressed: () => _askDownload(context, entry, update: false),
            label: Strings.picturesDownloadButton,
          ),
        if (view == PackView.updateAvailable && entry != null)
          PencilButton(
            pullTab: true,
            onPressed: () => _askDownload(context, entry, update: true),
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
            onPressed: () => _askRemove(context),
            label: Strings.picturesRemoveButton,
          ),
      ],
    );
  }

  Future<void> _askDownload(
    BuildContext context,
    ManifestFile entry, {
    required bool update,
  }) async {
    final size = entry.bytes;
    final confirmed = await showPencilConfirm(
      context,
      title: update ? texts.updateAskTitle : texts.downloadAskTitle,
      // With no size in the manifest the dialog still says what happens.
      message: size == null
          ? texts.downloadAskNoSize
          : texts.downloadAsk(Strings.fileSize(size)),
      confirmLabel: update
          ? Strings.picturesUpdateButton
          : Strings.picturesDownloadButton,
      cancelLabel: Strings.dialogCancel,
    );
    if (confirmed) pack.download();
  }

  Future<void> _askRemove(BuildContext context) async {
    final confirmed = await showPencilConfirm(
      context,
      title: texts.removeAskTitle,
      message: texts.removeAsk,
      confirmLabel: Strings.picturesRemoveButton,
      cancelLabel: Strings.dialogCancel,
    );
    if (confirmed) pack.remove();
  }
}
