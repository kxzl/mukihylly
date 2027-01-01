import 'package:flutter/foundation.dart';

import '../models/manifest.dart';
import 'download_failure.dart';

/// What the phone has of the quick scan files (model and vectors), and what a
/// download is doing.
@immutable
class RecognitionState {
  const RecognitionState({
    this.hasModel = false,
    this.hasVectors = false,
    this.modelSha,
    this.vectorsSha,
    this.modelBytes,
    this.vectorsBytes,
    this.downloading = false,
    this.received = 0,
    this.total,
    this._error,
    this.errorText,
    this.failure,
  });

  /// Both files are on the phone.
  bool get installed => hasModel && hasVectors;

  final bool hasModel;
  final bool hasVectors;

  /// The SHA-256 the file had when this app installed it, or null for a file
  /// that was put there by hand (then the size is compared instead).
  final String? modelSha;
  final String? vectorsSha;
  final int? modelBytes;
  final int? vectorsBytes;
  final bool downloading;

  /// Bytes of the running download that are on disk so far.
  final int received;

  /// Bytes the running download will have, if the manifest says.
  final int? total;

  /// A message for the user if the last download failed.
  String? get error => errorText?.call() ?? _error;
  final String? _error;

  /// [error] as a text that is looked up when it is read, so it follows a
  /// change of language.
  final String Function()? errorText;

  /// Why the last download failed, or null.
  final DownloadFailure? failure;

  /// 0 to 100 while a download runs and its size is known, else null.
  int? get percent {
    final total = this.total;
    if (!downloading || total == null || total <= 0) return null;
    return (received * 100 ~/ total).clamp(0, 100);
  }

  /// True when the file on the phone is not the one [entry] names. A file put
  /// there by hand is the same when its size is.
  bool modelStale(ManifestFile entry) =>
      !hasModel || _stale(modelSha, modelBytes, entry);

  /// Like [modelStale], for the vectors.
  bool vectorsStale(ManifestFile entry) =>
      !hasVectors || _stale(vectorsSha, vectorsBytes, entry);

  static bool _stale(String? sha, int? bytes, ManifestFile entry) {
    if (sha != null) return sha != entry.sha256;
    return entry.bytes != null && bytes != entry.bytes;
  }

  RecognitionState copyWith({
    bool? downloading,
    int? received,
    int? total,
    String Function()? errorText,
  }) => RecognitionState(
    hasModel: hasModel,
    hasVectors: hasVectors,
    modelSha: modelSha,
    vectorsSha: vectorsSha,
    modelBytes: modelBytes,
    vectorsBytes: vectorsBytes,
    downloading: downloading ?? this.downloading,
    received: received ?? this.received,
    total: total ?? this.total,
    error: _error,
    errorText: errorText ?? this.errorText,
    failure: failure,
  );
}

/// The bytes a download would fetch now, or null when not known.
int? quickScanBytes(RecognitionState state, Manifest? manifest) {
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

/// What the Settings row shows.
enum QuickScanView {
  /// The manifest names no model and vectors, and none are on the phone.
  unavailable,
  notDownloaded,
  downloading,
  downloaded,
  updateAvailable,
}

/// The view for [state] given the last [manifest].
QuickScanView quickScanView(RecognitionState state, Manifest? manifest) {
  if (state.downloading) return QuickScanView.downloading;
  final vectors = manifest?.vectors;
  final model = manifest?.model;
  final offered = vectors != null && model != null;
  if (!state.installed) {
    return offered ? QuickScanView.notDownloaded : QuickScanView.unavailable;
  }
  if (offered && (state.vectorsStale(vectors) || state.modelStale(model))) {
    return QuickScanView.updateAvailable;
  }
  return QuickScanView.downloaded;
}
