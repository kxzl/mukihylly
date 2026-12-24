import 'package:camera/camera.dart' as plugin;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../logic/camera_frame.dart';
import 'capture_diagnostics.dart';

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

  /// Keeps the picture upright for a phone held upright ([on], the start), or
  /// lets it follow the way the screen is turned. Large screens turn although
  /// the camera page asks for portrait: Android 16 ignores the request there.
  /// Works before and after [open].
  Future<void> holdUpright(bool on);

  /// Fires when [previewAspect] may have changed, or null if it never does.
  Listenable? get turned;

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
    this.releaseWait = defaultReleaseWait,
  });

  final CaptureDiagnostics? diagnostics;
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

  /// What [holdUpright] asked for. The iPhone's plugin turns its own frames.
  bool _held = true;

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
      // 1080p: the preview, the live frames and the photo. (High, 720p, gave
      // the cut-out of a live frame under 500 px for a 512 px picture.)
      plugin.ResolutionPreset.veryHigh,
      enableAudio: false,
      // YUV, so the live scan can read the stream; the still is a JPEG anyway.
      imageFormatGroup: plugin.ImageFormatGroup.yuv420,
    );
    _controller = controller;
    _sensorOrientation = back.sensorOrientation;
    try {
      await controller.initialize();
      if (mine == _generation && _held) {
        await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
      }
    } on plugin.CameraException catch (e) {
      if (mine != _generation) _overtaken(controller);
      diagnostics?.set('camera error', '${e.code}: ${e.description}');
      _controller = null;
      _release(controller);
      throw mapCameraException(e);
    }
    if (mine != _generation) _overtaken(controller);
    _report(back, cameras.length, controller, watch.elapsedMilliseconds);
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
    final upright = ratio > 1 ? 1 / ratio : ratio;
    return _sideways ? 1 / upright : upright;
  }

  /// True while the screen, and so the picture, is wider than tall.
  bool get _sideways => switch (_controller?.value.deviceOrientation) {
    DeviceOrientation.landscapeLeft ||
    DeviceOrientation.landscapeRight => !_held,
    _ => false,
  };

  @override
  Listenable? get turned => _controller;

  @override
  Future<void> holdUpright(bool on) async {
    final held = on || defaultTargetPlatform != TargetPlatform.android;
    if (held == _held) return;
    _held = held;
    final controller = _controller;
    // Not open yet: [open] reads [_held].
    if (controller == null || !controller.value.isInitialized) return;
    try {
      await (held
          ? controller.lockCaptureOrientation(DeviceOrientation.portraitUp)
          : controller.unlockCaptureOrientation());
    } on plugin.CameraException catch (e) {
      diagnostics?.set('camera error', '${e.code}: ${e.description}');
    }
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
          rotation: _held
              ? _sensorOrientation
              : frameRotation(
                  _sensorOrientation,
                  controller.value.deviceOrientation,
                ),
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

/// How far a frame of a back camera is turned clockwise to stand upright on a
/// screen turned to [screen]. A camera at 90 or 270 degrees sits in a phone
/// (upright by nature), one at 0 or 180 in a tablet that is wide by nature.
int frameRotation(int sensorOrientation, DeviceOrientation screen) {
  final fromUpright = switch (screen) {
    DeviceOrientation.portraitUp => 0,
    DeviceOrientation.landscapeLeft => 90,
    DeviceOrientation.portraitDown => 180,
    DeviceOrientation.landscapeRight => 270,
  };
  // The plugin calls the first two turns of a wide tablet landscapeLeft and
  // portraitUp, the last two landscapeRight and portraitDown.
  final fromWide = switch (screen) {
    DeviceOrientation.landscapeLeft => 0,
    DeviceOrientation.portraitUp => 90,
    DeviceOrientation.landscapeRight => 180,
    DeviceOrientation.portraitDown => 270,
  };
  final turned = sensorOrientation % 180 == 0 ? fromWide : fromUpright;
  return (sensorOrientation - turned) % 360;
}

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
