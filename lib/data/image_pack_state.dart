import 'package:flutter/foundation.dart';

import '../models/manifest.dart';
import 'download_failure.dart';

/// What the phone has of the image pack, and what a download is doing.
@immutable
class ImagePackState {
  const ImagePackState({
    this.installedVersion,
    this.downloading = false,
    this.received = 0,
    this.total,
    this._error,
    this.errorText,
    this.failure,
  });

  /// The version of the pack on the phone, or null if there is none.
  final int? installedVersion;
  final bool downloading;

  /// Bytes of the running download that are on disk so far.
  final int received;

  /// Bytes the running download will have, if the manifest says.
  final int? total;

  /// A message for the user if the last download or check failed.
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

  ImagePackState copyWith({
    int? installedVersion,
    bool clearInstalled = false,
    bool? downloading,
    int? received,
    int? total,
    String Function()? errorText,
  }) => ImagePackState(
    installedVersion: clearInstalled
        ? null
        : installedVersion ?? this.installedVersion,
    downloading: downloading ?? this.downloading,
    received: received ?? this.received,
    total: total ?? this.total,
    error: _error,
    errorText: errorText ?? this.errorText,
    failure: failure,
  );
}

/// What the Settings row shows, from the state on the phone and the manifest.
enum PackView {
  /// No pack on the phone. There may be one to download.
  notDownloaded,
  downloading,
  downloaded,

  /// The manifest names a higher pack version than the one on the phone.
  updateAvailable,

  /// The manifest kill switch is on: nothing is offered.
  switchedOff,
}

/// The view for [state] given the last [manifest] and its kill switch.
/// A running download comes first; then the kill switch; then the versions.
PackView packView(ImagePackState state, Manifest? manifest) {
  if (state.downloading) return PackView.downloading;
  if (manifest != null && !manifest.imagesEnabled) return PackView.switchedOff;
  return _versions(state, manifest?.images?.version);
}

/// The view of the scene pack row for [state]: like [packView], with the
/// `scenes` entry of [manifest] and no kill switch (the scenes are the app's
/// own art).
PackView scenePackView(ImagePackState state, Manifest? manifest) {
  if (state.downloading) return PackView.downloading;
  return _versions(state, manifest?.scenes?.version);
}

PackView _versions(ImagePackState state, int? offered) {
  final installed = state.installedVersion;
  if (installed == null) return PackView.notDownloaded;
  if (offered != null && offered > installed) return PackView.updateAvailable;
  return PackView.downloaded;
}
