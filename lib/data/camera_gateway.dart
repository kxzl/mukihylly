import 'package:camera/camera.dart' as plugin;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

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

  /// The live preview. It repaints by itself, not through the widget tree.
  Widget buildPreview();

  /// Takes a picture and returns the path of the JPEG file. The caller owns
  /// the file and deletes it. Throws [CameraGatewayException].
  Future<String> takePicture();

  /// Releases the camera. Safe to call twice and when never opened.
  Future<void> dispose();
}

/// The gateway the app uses, on the official `camera` plugin (CameraX on
/// Android, AVFoundation on iPhone).
class PluginCameraGateway implements CameraGateway {
  plugin.CameraController? _controller;

  @override
  Future<void> open() async {
    await dispose();
    final List<plugin.CameraDescription> cameras;
    try {
      cameras = await plugin.availableCameras();
    } on plugin.CameraException catch (e) {
      throw mapCameraException(e);
    }
    if (cameras.isEmpty) {
      throw const CameraGatewayException(CameraFailure.noCamera);
    }
    final back = cameras.firstWhere(
      (c) => c.lensDirection == plugin.CameraLensDirection.back,
      orElse: () => cameras.first,
    );
    final controller = plugin.CameraController(
      back,
      plugin.ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: plugin.ImageFormatGroup.jpeg,
    );
    _controller = controller;
    try {
      await controller.initialize();
      await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
    } on plugin.CameraException catch (e) {
      await dispose();
      throw mapCameraException(e);
    }
  }

  @override
  double get previewAspect {
    final ratio = _controller?.value.aspectRatio ?? 4 / 3;
    // The plugin reports the sensor (landscape) ratio.
    return ratio > 1 ? 1 / ratio : ratio;
  }

  @override
  Widget buildPreview() => plugin.CameraPreview(_controller!);

  @override
  Future<String> takePicture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw const CameraGatewayException(CameraFailure.error, 'not open');
    }
    try {
      return (await controller.takePicture()).path;
    } on plugin.CameraException catch (e) {
      throw mapCameraException(e);
    }
  }

  @override
  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    if (controller == null) return;
    try {
      await controller.dispose();
    } catch (_) {
      // Already released by the system: nothing left to free.
    }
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
