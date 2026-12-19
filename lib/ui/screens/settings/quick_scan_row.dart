// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/recognition_repository.dart';
import '../../../data/recognition_state.dart';
import '../../../models/manifest.dart';
import '../../../strings.dart';
import '../../catalog_refresh_scope.dart';
import '../../pencil/pencil.dart';
import '../../recognition_files_scope.dart';
import 'note_row.dart';

/// The "Quick scan data" row of Settings: the model and vectors the quick scan
/// needs. Download, Update and Remove ask first. Only this row rebuilds while
/// a download progresses.
class QuickScanRow extends StatelessWidget {
  const QuickScanRow({super.key});

  @override
  Widget build(BuildContext context) {
    final files = RecognitionFilesScope.of(context);
    final manifest = CatalogRefreshScope.of(context).manifest;
    final state = files.value;
    final view = quickScanView(state, manifest);
    final size = _size(state, manifest);
    final sized = size == null ? null : Strings.fileSize(size);

    return NoteRow(
      title: Strings.quickScanTitle,
      state: switch (view) {
        QuickScanView.unavailable => Strings.quickScanUnavailable,
        QuickScanView.notDownloaded =>
          sized == null
              ? Strings.picturesState
              : Strings.quickScanNotDownloaded(sized),
        QuickScanView.downloading =>
          state.percent == null
              ? Strings.quickScanDownloadingNoSize
              : Strings.quickScanDownloading(state.percent!),
        QuickScanView.downloaded => Strings.quickScanDownloaded,
        QuickScanView.updateAvailable =>
          sized == null
              ? Strings.picturesUpdateAvailableNoSize
              : Strings.quickScanUpdateAvailable(sized),
      },
      error: state.error,
      actions: [
        if (view == QuickScanView.notDownloaded ||
            view == QuickScanView.updateAvailable)
          PencilButton(
            pullTab: true,
            onPressed: () => _askDownload(
              context,
              files,
              sized,
              update: view == QuickScanView.updateAvailable,
            ),
            label: view == QuickScanView.updateAvailable
                ? Strings.picturesUpdateButton
                : Strings.picturesDownloadButton,
          ),
        if (view == QuickScanView.downloading)
          PencilButton(
            pullTab: true,
            primary: false,
            index: 1,
            onPressed: files.cancel,
            label: Strings.picturesCancelButton,
          ),
        if (state.installed && view != QuickScanView.downloading)
          PencilButton(
            pullTab: true,
            primary: false,
            index: 2,
            onPressed: () => _askRemove(context, files),
            label: Strings.picturesRemoveButton,
          ),
      ],
    );
  }

  /// The bytes a download would fetch now, or null when not known.
  static int? _size(RecognitionState state, Manifest? manifest) {
    final vectors = manifest?.vectors;
    final model = manifest?.model;
    if (vectors == null || model == null) return null;
    final sizes = [
      if (state.modelStale(model)) model.bytes,
      if (state.vectorsStale(vectors)) vectors.bytes,
    ];
    if (sizes.isEmpty || sizes.contains(null)) return null;
    return sizes.fold<int>(0, (a, b) => a + b!);
  }

  Future<void> _askDownload(
    BuildContext context,
    RecognitionRepository files,
    String? sized, {
    required bool update,
  }) async {
    final confirmed = await showPencilConfirm(
      context,
      title: update
          ? Strings.quickScanUpdateAskTitle
          : Strings.quickScanDownloadAskTitle,
      message: Strings.quickScanDownloadAsk(sized ?? '?'),
      confirmLabel: update
          ? Strings.picturesUpdateButton
          : Strings.picturesDownloadButton,
      cancelLabel: Strings.dialogCancel,
    );
    if (confirmed) files.download();
  }

  Future<void> _askRemove(
    BuildContext context,
    RecognitionRepository files,
  ) async {
    final confirmed = await showPencilConfirm(
      context,
      title: Strings.quickScanRemoveAskTitle,
      message: Strings.quickScanRemoveAsk,
      confirmLabel: Strings.picturesRemoveButton,
      cancelLabel: Strings.dialogCancel,
    );
    if (confirmed) files.remove();
  }
}
