import 'dart:async';

import 'package:camera/camera.dart' as plugin;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../logic/camera_frame.dart';
import 'capture_diagnostics.dart';
import 'phone_settings.dart';

/// Why the camera could not be used.
enum CameraFailure {
  /// The user refused the permission (or the phone blocks it).
  permissionDenied,

  /// The phone has no camera the app can use.
  noCamera,

  /// Anything else: the camera failed to start or to take the picture.
  error,
}

/// Thrown by a [CameraGateway]. Screens show a message for [failure]; they
/// never see a plugin exception.
class CameraGatewayException implements Exception {
  const CameraGatewayException(this.failure, [this.detail]);

  final CameraFailure failure;

  /// For logs only, never shown to the user.
  final String? detail;

  @override
  String toString() => 'CameraGatewayException($failure, $detail)';
}

/// The camera, behind a small interface so screens and tests never touch the
/// `camera` package. One gateway is one session: [open], use, [dispose]. After
/// [dispose] it may be opened again (the capture screen does so when the app
/// comes back from the background).
abstract interface class CameraGateway {
  /// Opens the back camera. Asks for the camera permission the first time.
  /// Throws [CameraGatewayException] if it cannot.
  Future<void> open();

  /// Width divided by height of the preview in portrait (for example 0.75).
  /// Only meaningful after [open].
  double get previewAspect;

  /// Reads again how far the screen is turned. Large screens turn although
  /// the camera page asks for portrait: Android 16 ignores the request there.
  /// Works before and after [open].
  Future<void> screenTurned();

  /// Fires when [previewAspect] may have changed, or null if it never does.
  Listenable? get turned;

  /// The zoom in use: 1 unless this gateway was made to zoom.
  double get zoom;

  /// The most [zoom] this camera can do. 1 when the gateway does not zoom, and
  /// before [open].
  double get maxZoom;

  /// Zooms to the nearest the camera can do, now and after the next [open].
  /// Never throws; does nothing on a gateway that does not zoom.
  Future<void> setZoom(double zoom);

  /// The live preview. It repaints by itself, not through the widget tree.
  Widget buildPreview();

  /// Takes a picture and returns the path of the JPEG file. The caller owns
  /// the file and deletes it. Throws [CameraGatewayException].
  Future<String> takePicture();

  /// Starts the live stream of camera pictures: [onFrame] gets each one, about
  /// as often as the camera makes them (a screen that cannot keep up drops
  /// them). Only while the camera is open; [stopFrames] and [dispose] end it.
  /// Throws [CameraGatewayException].
  Future<void> startFrames(void Function(CameraFrame frame) onFrame);

  /// Ends the live stream. Safe when it is not running.
  Future<void> stopFrames();

  /// Releases the camera. Safe to call twice and when never opened.
  Future<void> dispose();
}

/// The gateway the app uses, on the official `camera` plugin (CameraX on
/// Android, AVFoundation on iPhone).
class PluginCameraGateway implements CameraGateway {
  /// [diagnostics] gets the camera id, sizes, timings and errors (a phone test
  /// build only; null otherwise). [releaseWait] is the longest [open] waits
  /// for a camera that is still closing.
  PluginCameraGateway({
    this.diagnostics,
    this.displayRotation = readDisplayRotation,
    this.releaseWait = defaultReleaseWait,
  }) : resolution = plugin.ResolutionPreset.veryHigh,
       _wantedZoom = null;

  /// The camera for a photo that is sent to the catalog: 4K (2160 px on the
  /// short side) and 2x zoom. A phone without them gets the nearest it has.
  PluginCameraGateway.catalogPhoto({
    this.diagnostics,
    this.displayRotation = readDisplayRotation,
    this.releaseWait = defaultReleaseWait,
  }) : resolution = plugin.ResolutionPreset.ultraHigh,
       _wantedZoom = 2;

  /// The size asked for; the plugin takes the nearest the phone has.
  /// The default, 1080p, serves the preview, the live frames and the photo.
  /// (High, 720p, gave the cut-out of a live frame under 500 px for a 512 px
  /// picture.)
  final plugin.ResolutionPreset resolution;

  /// The zoom asked for, or null to leave the camera's zoom alone.
  double? _wantedZoom;
  double _zoom = 1;
  double _minZoom = 1;
  double _maxZoom = 1;

  final CaptureDiagnostics? diagnostics;

  /// Asks Android how far the screen is turned.
  final Future<int> Function() displayRotation;
  final Duration releaseWait;

  /// Long enough for CameraX to close, short enough that a close that never
  /// ends does not hold the screen on "Starting the camera".
  static const Duration defaultReleaseWait = Duration(seconds: 3);

  plugin.CameraController? _controller;

  /// How far the sensor's picture is turned from upright, clockwise (the
  /// camera's sensor orientation), and the clock the frames are stamped by.
  int _sensorOrientation = 90;
  final Stopwatch _clock = Stopwatch()..start();
  bool _streaming = false;

  /// How far Android's screen is turned from the way the device is built to
  /// stand (0, 90, 180 or 270). Always 0 elsewhere.
  final ValueNotifier<int> _display = ValueNotifier(0);
  bool _front = false;

  /// The plugin's last word on the orientation, which tells that the screen
  /// turned (also half way round, when its size stays the same).
  DeviceOrientation? _orientation;

  /// Counts opens and releases. An [open] that finds the number changed was
  /// overtaken (a pause, a close, a newer open): it frees only its own camera
  /// and gives up, so it never frees or replaces the newer one.
  int _generation = 0;

  /// The release that is still running. Shared by every gateway: each visit to
  /// the capture screen makes a new gateway, and its [open] must still wait
  /// for the camera the last visit is closing.
  static Future<void> _releasing = Future.value();

  /// Forgets the release in progress (for tests).
  @visibleForTesting
  static void forgetReleases() => _releasing = Future.value();

  /// Waits for the running release, for at most [releaseWait].
  Future<void> _settled() => _releasing.timeout(releaseWait, onTimeout: () {});

  /// Queues the release of [controller] behind the one that is running.
  void _release(plugin.CameraController controller) {
    _releasing = _settled().then((_) async {
      try {
        await controller.dispose();
      } catch (_) {
        // Already released by the system: nothing left to free.
      }
    });
  }

  /// Gives up an [open] that was overtaken: frees its own [controller], never
  /// the current one.
  Never _overtaken(plugin.CameraController? controller) {
    if (controller != null) {
      if (identical(_controller, controller)) _controller = null;
      _release(controller);
    }
    throw const CameraGatewayException(CameraFailure.error, 'open overtaken');
  }

  @override
  Future<void> open() async {
    final mine = ++_generation;
    final old = _controller;
    _controller = null;
    if (old != null) _release(old);
    await _settled();
    if (mine != _generation) _overtaken(null);
    final watch = Stopwatch()..start();
    final List<plugin.CameraDescription> cameras;
    try {
      cameras = await plugin.availableCameras();
    } on plugin.CameraException catch (e) {
      diagnostics?.set('camera error', '${e.code}: ${e.description}');
      throw mapCameraException(e);
    }
    if (mine != _generation) _overtaken(null);
    if (cameras.isEmpty) {
      throw const CameraGatewayException(CameraFailure.noCamera);
    }
    final back = cameras.firstWhere(
      (c) => c.lensDirection == plugin.CameraLensDirection.back,
      orElse: () => cameras.first,
    );
    final controller = plugin.CameraController(
      back,
      resolution,
      enableAudio: false,
      // YUV, so the live scan can read the stream; the still is a JPEG anyway.
      imageFormatGroup: plugin.ImageFormatGroup.yuv420,
    );
    _controller = controller;
    _sensorOrientation = back.sensorOrientation;
    _front = back.lensDirection == plugin.CameraLensDirection.front;
    _orientation = null;
    _zoom = _minZoom = _maxZoom = 1;
    controller.addListener(_followOrientation);
    try {
      await controller.initialize();
      if (mine == _generation) {
        // Android's plugin follows the screen by itself. Locked to portrait,
        // a device that is wide by nature would save its photos sideways.
        if (defaultTargetPlatform != TargetPlatform.android) {
          await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
        }
        await screenTurned();
      }
    } on plugin.CameraException catch (e) {
      final error = mapCameraException(e);
      // A refusal is told also when the open was overtaken, so that the screen
      // does not ask again.
      if (mine != _generation &&
          error.failure != CameraFailure.permissionDenied) {
        _overtaken(controller);
      }
      diagnostics?.set('camera error', '${e.code}: ${e.description}');
      if (identical(_controller, controller)) _controller = null;
      _release(controller);
      throw error;
    }
    if (mine != _generation) _overtaken(controller);
    if (_wantedZoom != null) {
      await _readZoomRange(controller);
      await _applyZoom(controller);
      if (mine != _generation) _overtaken(controller);
    }
    _report(back, cameras.length, controller, watch.elapsedMilliseconds);
  }

  /// A camera that cannot tell its range is left at 1x.
  Future<void> _readZoomRange(plugin.CameraController controller) async {
    try {
      final min = await controller.getMinZoomLevel();
      final max = await controller.getMaxZoomLevel();
      if (!identical(_controller, controller)) return;
      _minZoom = min;
      _maxZoom = max;
    } catch (e) {
      diagnostics?.set('zoom', 'range unknown: $e');
    }
  }

  /// Sets the nearest the camera can do to [_wantedZoom]. A failure leaves the
  /// zoom as it was: the photo can still be taken.
  Future<void> _applyZoom(plugin.CameraController controller) async {
    if (_maxZoom <= _minZoom) return;
    final level = _wantedZoom!.clamp(_minZoom, _maxZoom);
    try {
      // A camera that gives no frames never answers.
      await controller.setZoomLevel(level).timeout(releaseWait);
      if (identical(_controller, controller)) _zoom = level;
    } catch (e) {
      diagnostics?.set('zoom', 'not set: $e');
    }
  }

  @override
  double get zoom => _zoom;

  @override
  double get maxZoom => _maxZoom;

  @override
  Future<void> setZoom(double zoom) async {
    if (_wantedZoom == null) return;
    _wantedZoom = zoom;
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      await _applyZoom(controller);
    }
  }

  void _report(
    plugin.CameraDescription camera,
    int count,
    plugin.CameraController controller,
    int openMs,
  ) {
    final d = diagnostics;
    if (d == null) return;
    final size = controller.value.previewSize;
    d.set(
      'camera',
      'id ${camera.name}, ${camera.lensDirection.name}, '
          'sensor ${camera.sensorOrientation} deg, $count found',
    );
    d.set(
      'preview',
      size == null
          ? 'unknown'
          : '${size.width.round()}x${size.height.round()}, '
                'aspect ${controller.value.aspectRatio.toStringAsFixed(3)}',
    );
    d.set('camera open', '$openMs ms');
    d.set('camera error', 'none');
  }

  @override
  double get previewAspect {
    final ratio = _controller?.value.aspectRatio ?? 4 / 3;
    // The plugin reports the sensor (landscape) ratio.
    final tall = ratio > 1 ? 1 / ratio : ratio;
    final wide =
        defaultTargetPlatform == TargetPlatform.android && _turn % 180 == 0;
    return wide ? 1 / tall : tall;
  }

  /// How far the camera's picture is turned clockwise to stand upright on the
  /// screen as it is now.
  int get _turn =>
      frameRotation(_sensorOrientation, _display.value, front: _front);

  @override
  Listenable? get turned => _display;

  @override
  Future<void> screenTurned() async {
    // The iPhone's plugin turns its own frames.
    if (defaultTargetPlatform != TargetPlatform.android) return;
    _display.value = await displayRotation();
  }

  void _followOrientation() {
    final now = _controller?.value.deviceOrientation;
    if (now == null || now == _orientation) return;
    _orientation = now;
    unawaited(screenTurned());
  }

  @override
  Widget buildPreview() => plugin.CameraPreview(_controller!);

  @override
  Future<String> takePicture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw const CameraGatewayException(CameraFailure.error, 'not open');
    }
    final watch = Stopwatch()..start();
    try {
      final path = (await controller.takePicture()).path;
      diagnostics?.set('shutter', '${watch.elapsedMilliseconds} ms');
      return path;
    } on plugin.CameraException catch (e) {
      diagnostics?.set('camera error', '${e.code}: ${e.description}');
      throw mapCameraException(e);
    }
  }

  @override
  Future<void> startFrames(void Function(CameraFrame frame) onFrame) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw const CameraGatewayException(CameraFailure.error, 'not open');
    }
    if (_streaming) await stopFrames();
    try {
      _streaming = true;
      await controller.startImageStream((image) {
        final frame = frameOf(
          image,
          rotation: _turn,
          atMs: _clock.elapsedMilliseconds,
        );
        if (frame != null && _streaming) onFrame(frame);
      });
    } on plugin.CameraException catch (e) {
      _streaming = false;
      diagnostics?.set('camera error', '${e.code}: ${e.description}');
      throw mapCameraException(e);
    }
  }

  @override
  Future<void> stopFrames() async {
    if (!_streaming) return;
    _streaming = false;
    final controller = _controller;
    if (controller == null || !controller.value.isStreamingImages) return;
    try {
      await controller.stopImageStream();
    } on plugin.CameraException catch (e) {
      diagnostics?.set('camera error', '${e.code}: ${e.description}');
    }
  }

  @override
  Future<void> dispose() {
    _generation++;
    _streaming = false;
    final controller = _controller;
    _controller = null;
    if (controller != null) _release(controller);
    return _settled();
  }
}

/// Turns a plugin error into a [CameraGatewayException]. The three permission
/// codes are the ones the plugin documents for a refused or blocked camera.
CameraGatewayException mapCameraException(plugin.CameraException e) {
  const denied = {
    'CameraAccessDenied',
    'CameraAccessDeniedWithoutPrompt',
    'CameraAccessRestricted',
  };
  return CameraGatewayException(
    denied.contains(e.code)
        ? CameraFailure.permissionDenied
        : CameraFailure.error,
    '${e.code}: ${e.description}',
  );
}

/// How far a camera's picture is turned clockwise to stand upright on a screen
/// turned [display] degrees from the device's natural way: Android's own rule.
/// The natural way is upright on a phone and wide on many tablets and unfolded
/// phones, so neither the sensor's angle nor the screen's shape can tell it.
int frameRotation(int sensorOrientation, int display, {bool front = false}) =>
    (sensorOrientation + (front ? display : -display)) % 360;

/// The live-scan frame of a plugin picture: three planes (Android) or two, the
/// second holding the chroma samples interleaved (iPhone). Null for any other
/// layout, which the scan then skips.
CameraFrame? frameOf(
  plugin.CameraImage image, {
  required int rotation,
  required int atMs,
}) {
  final planes = image.planes;
  if (planes.length == 3) {
    return CameraFrame.yuv(
      atMs: atMs,
      rawWidth: image.width,
      rawHeight: image.height,
      rotation: rotation,
      y: planes[0].bytes,
      yRowStride: planes[0].bytesPerRow,
      u: planes[1].bytes,
      v: planes[2].bytes,
      uvRowStride: planes[1].bytesPerRow,
      uvPixelStride: planes[1].bytesPerPixel ?? 1,
    );
  }
  if (planes.length == 2) {
    final uv = planes[1].bytes;
    return CameraFrame.yuv(
      atMs: atMs,
      rawWidth: image.width,
      rawHeight: image.height,
      rotation: rotation,
      y: planes[0].bytes,
      yRowStride: planes[0].bytesPerRow,
      u: uv,
      v: Uint8List.sublistView(uv, 1),
      uvRowStride: planes[1].bytesPerRow,
      uvPixelStride: 2,
    );
  }
  return null;
}
