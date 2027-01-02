import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../data/camera_gateway.dart';
import '../data/capture_diagnostics.dart';
import '../data/frame_analyzer.dart';
import '../data/photo_migrator.dart';
import '../data/photo_pipeline.dart';
import '../data/photo_picker.dart';
import '../data/picked_files.dart';
import '../data/share_picture.dart';
import '../data/photo_store.dart';
import '../logic/mug_matcher.dart';

/// What the "my photo" feature needs: where photos are kept, the cutout and
/// normalize pipeline, and a way to get a fresh camera. Tests give fakes.
class CaptureServices {
  const CaptureServices({
    required this.photos,
    required this.pipeline,
    required this.camera,
    this.catalogCamera,
    this.diagnostics,
    this.pickPhoto = pickGalleryPhoto,
    this.discardPhoto = deletePickedCopy,
    this.sharePicture = shareMyPicture,
    this.frameAnalyzer,
    this.migrator,
  });

  final PhotoStore photos;
  final PhotoPipeline pipeline;

  /// Makes a new camera session. The capture screen opens and disposes it.
  final CameraGateway Function() camera;

  /// The sharper, zoomed camera of a photo for the catalog, or null to use
  /// [camera]. Call [newCatalogCamera].
  final CameraGateway Function()? catalogCamera;

  /// A new camera session for a photo that is sent to the catalog.
  CameraGateway newCatalogCamera() => (catalogCamera ?? camera)();

  /// The diagnostics readout of a phone test build, or null.
  final CaptureDiagnostics? diagnostics;

  /// Lets the user pick one photo from the gallery (the scan screen's second
  /// input), or null when they cancel. Tests give a fake.
  final Future<File?> Function() pickPhoto;

  /// Called when the app is done with a picked photo: the picker's copy goes.
  final Future<void> Function(File file) discardPhoto;

  /// Hands a picture of the user's own photo to the system share sheet (the
  /// mug page), unless [wanted] says no by then. Throws when that fails. Tests
  /// give a fake.
  final Future<void> Function(
    Uint8List photo, {
    required bool cutout,
    Rect? origin,
    bool Function()? wanted,
  })
  sharePicture;

  /// Makes the analyzer of the scan screen's live loop for a matcher, or null
  /// for the real one ([LiveFrameAnalyzer]). Tests give a fake.
  final FrameAnalyzer Function(MugMatcher matcher)? frameAnalyzer;

  /// The photo migrator, so the scan's Undo runs in its exclusive turn.
  final PhotoMigrator? migrator;
}

/// Gives the screens the [CaptureServices], or nothing: without services the
/// photo feature is simply absent (no button, and the catalog picture shows).
class CaptureScope extends InheritedWidget {
  const CaptureScope({super.key, required this.services, required super.child});

  final CaptureServices? services;

  /// The services, or null. Does not rebuild [context] later: the services of
  /// an app never change while it runs.
  static CaptureServices? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<CaptureScope>()?.services;

  @override
  bool updateShouldNotify(CaptureScope old) => old.services != services;
}
