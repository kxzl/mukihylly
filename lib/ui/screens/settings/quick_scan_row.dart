// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/recognition_state.dart';
import '../../../strings.dart';
import '../../catalog_refresh_scope.dart';
import '../../recognition_files_scope.dart';
import '../../widgets/download_block.dart';
import 'download_row.dart';

/// The "What the camera needs" row of Settings: the model and vectors of the
/// quick scan. One tap gets them or what is new. Only this row rebuilds while a
/// download progresses.
class QuickScanRow extends StatelessWidget {
  const QuickScanRow({super.key});

  @override
  Widget build(BuildContext context) {
    final files = RecognitionFilesScope.of(context);
    final manifest = CatalogRefreshScope.of(context).manifest;
    final state = files.value;
    final view = quickScanView(state, manifest);
    final bytes = quickScanBytes(state, manifest);
    final size = bytes == null ? null : Strings.fileSize(bytes);
    final update = view == QuickScanView.updateAvailable;
    return DownloadRow(
      title: Strings.quickScanTitle,
      child: view == QuickScanView.unavailable
          ? ListMissing(id: 'settings-camera', state: Strings.picturesState)
          : DownloadBlock(
              id: 'settings-camera',
              downloading: view == QuickScanView.downloading,
              percent: state.percent,
              onStop: files.cancel,
              line: update ? Strings.cameraNew : Strings.cameraWhy,
              problem: downloadProblem(state.failure) ?? state.error,
              done: view == QuickScanView.downloaded ? Strings.scanReady : null,
              get: switch (view) {
                QuickScanView.notDownloaded =>
                  size == null
                      ? Strings.cameraGetNoSize
                      : Strings.cameraGet(size),
                QuickScanView.updateAvailable =>
                  size == null
                      ? Strings.cameraGetNewNoSize
                      : Strings.cameraGetNew(size),
                _ => null,
              },
              bytes: bytes,
              onGet: files.download,
            ),
    );
  }
}
