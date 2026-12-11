// The camera plugin's platform interface and its test mixin are not direct
// dependencies of the app; they are the plugin's own seam, used here only to
// stand in for the phone.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:camera/camera.dart' as plugin;
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/camera_gateway.dart';
import 'package:mukihylly/data/capture_diagnostics.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// A phone with one back camera. It records the order of platform calls, and
/// [release] can be held back to model a slow camera shutdown.
class _FakePlatform extends CameraPlatform with MockPlatformInterfaceMixin {
  _FakePlatform({this.cameras, this.createError});

  final List<CameraDescription>? cameras;
  final CameraException? createError;
  final List<String> log = [];
  Completer<void>? holdDispose;
  int _nextId = 0;

  @override
  Future<List<CameraDescription>> availableCameras() async =>
      cameras ??
      const [
        CameraDescription(
          name: '0',
          lensDirection: CameraLensDirection.back,
          sensorOrientation: 90,
        ),
      ];

  @override
  Future<int> createCameraWithSettings(
    CameraDescription camera,
    MediaSettings? settings,
  ) async {
    final error = createError;
    if (error != null) throw error;
    final id = _nextId++;
    log.add('create $id');
    return id;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      Stream.value(
        CameraInitializedEvent(
          cameraId,
          1280,
          720,
          ExposureMode.auto,
          true,
          FocusMode.auto,
          true,
        ),
      );

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) =>
      StreamController<CameraErrorEvent>.broadcast().stream;

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async => log.add('init $cameraId');

  @override
  Future<void> lockCaptureOrientation(
    int cameraId,
    DeviceOrientation orientation,
  ) async {}

  @override
  Future<XFile> takePicture(int cameraId) async => XFile('/cache/shot.jpg');

  @override
  Future<void> dispose(int cameraId) async {
    log.add('release start $cameraId');
    await holdDispose?.future;
    log.add('release end $cameraId');
  }
}

void main() {
  late _FakePlatform platform;

  Future<void> install(_FakePlatform p) async {
    platform = p;
    CameraPlatform.instance = p;
  }

  test(
    'open and a shot report the camera, the preview and the timings',
    () async {
      await install(_FakePlatform());
      final d = CaptureDiagnostics();
      final gateway = PluginCameraGateway(diagnostics: d);

      await gateway.open();
      final path = await gateway.takePicture();

      expect(path, '/cache/shot.jpg');
      expect(d.values['camera'], 'id 0, back, sensor 90 deg, 1 found');
      expect(d.values['preview'], startsWith('1280x720'));
      expect(d.values['camera open'], endsWith(' ms'));
      expect(d.values['shutter'], endsWith(' ms'));
      expect(d.values['camera error'], 'none');
      await gateway.dispose();
    },
  );

  test('a refused permission is reported with the plugin code', () async {
    await install(
      _FakePlatform(
        createError: plugin.CameraException('CameraAccessDenied', 'refused'),
      ),
    );
    final d = CaptureDiagnostics();
    final gateway = PluginCameraGateway(diagnostics: d);

    await expectLater(
      gateway.open(),
      throwsA(
        isA<CameraGatewayException>().having(
          (e) => e.failure,
          'failure',
          CameraFailure.permissionDenied,
        ),
      ),
    );
    expect(d.values['camera error'], 'CameraAccessDenied: refused');
  });

  test('no camera at all is reported as no camera', () async {
    await install(_FakePlatform(cameras: const []));

    await expectLater(
      PluginCameraGateway().open(),
      throwsA(
        isA<CameraGatewayException>().having(
          (e) => e.failure,
          'failure',
          CameraFailure.noCamera,
        ),
      ),
    );
  });

  test(
    'a new open waits for the camera that is still being released',
    () async {
      await install(_FakePlatform());
      final gateway = PluginCameraGateway();
      await gateway.open();
      platform.holdDispose = Completer<void>();

      // The screen releases without waiting, then the app resumes.
      unawaited(gateway.dispose());
      final reopened = gateway.open();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(platform.log, isNot(contains('create 1')));

      platform.holdDispose!.complete();
      await reopened;

      expect(
        platform.log.indexOf('release end 0'),
        lessThan(platform.log.indexOf('create 1')),
      );
      await gateway.dispose();
    },
  );
}
