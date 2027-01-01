// The camera plugin's own platform seam stands in for the phone here.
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
  Completer<void>? holdCameras;
  Completer<void>? holdInit;
  Completer<void>? holdCreate;
  int _nextId = 0;

  /// The size the last camera was asked for.
  ResolutionPreset? preset;

  double minZoom = 1;
  double maxZoom = 8;
  bool zoomFails = false;
  bool zoomHangs = false;
  final List<double> zooms = [];
  int zoomReads = 0;

  @override
  Future<double> getMinZoomLevel(int cameraId) async {
    zoomReads++;
    if (zoomFails) throw CameraException('zoomStateNotSet', 'no zoom');
    return minZoom;
  }

  @override
  Future<double> getMaxZoomLevel(int cameraId) async => maxZoom;

  @override
  Future<void> setZoomLevel(int cameraId, double zoom) {
    if (zoomHangs) return Completer<void>().future;
    zooms.add(zoom);
    return Future.value();
  }

  @override
  Future<List<CameraDescription>> availableCameras() async {
    final hold = holdCameras;
    holdCameras = null;
    await hold?.future;
    return cameras ??
        const [
          CameraDescription(
            name: '0',
            lensDirection: CameraLensDirection.back,
            sensorOrientation: 90,
          ),
        ];
  }

  @override
  Future<int> createCameraWithSettings(
    CameraDescription camera,
    MediaSettings? settings,
  ) async {
    final error = createError;
    final hold = holdCreate;
    holdCreate = null;
    await hold?.future;
    if (error != null) throw error;
    preset = settings?.resolutionPreset;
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

  final StreamController<DeviceOrientationChangedEvent> turns =
      StreamController.broadcast(sync: true);

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      turns.stream;

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {
    log.add('init $cameraId');
    final hold = holdInit;
    holdInit = null;
    await hold?.future;
    log.add('init done $cameraId');
  }

  @override
  Future<void> lockCaptureOrientation(
    int cameraId,
    DeviceOrientation orientation,
  ) async => log.add('lock $cameraId');

  @override
  Future<void> unlockCaptureOrientation(int cameraId) async =>
      log.add('unlock $cameraId');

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
  // The gateway asks Android how the screen is turned.
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakePlatform platform;

  Future<void> install(_FakePlatform p) async {
    PluginCameraGateway.forgetReleases();
    platform = p;
    CameraPlatform.instance = p;
  }

  /// Lets queued microtasks and zero timers run.
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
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

  test('a refusal is still told after the camera was let go', () async {
    await install(
      _FakePlatform(
        createError: plugin.CameraException('CameraAccessDenied', 'refused'),
      ),
    );
    final answer = platform.holdCreate = Completer<void>();
    final gateway = PluginCameraGateway();
    final refused = expectLater(
      gateway.open(),
      throwsA(
        isA<CameraGatewayException>().having(
          (e) => e.failure,
          'failure',
          CameraFailure.permissionDenied,
        ),
      ),
    );
    await settle();
    // The screen goes off while the phone asks.
    unawaited(gateway.dispose());
    answer.complete();
    await refused;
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
      await settle();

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

  test(
    'a new gateway (the next visit) also waits for the closing camera',
    () async {
      await install(_FakePlatform());
      final first = PluginCameraGateway();
      await first.open();
      platform.holdDispose = Completer<void>();

      // Leave the capture screen, and at once open "Add my photo" again: the
      // new visit has a new gateway.
      unawaited(first.dispose());
      final second = PluginCameraGateway();
      final reopened = second.open();
      await settle();

      expect(platform.log, isNot(contains('create 1')));

      platform.holdDispose!.complete();
      await reopened;

      expect(
        platform.log.indexOf('release end 0'),
        lessThan(platform.log.indexOf('create 1')),
      );
      await second.dispose();
    },
  );

  test(
    'a release that never ends does not hold the next open for ever',
    () async {
      await install(_FakePlatform());
      final first = PluginCameraGateway();
      await first.open();
      platform.holdDispose = Completer<void>();
      unawaited(first.dispose());

      final second = PluginCameraGateway(
        releaseWait: const Duration(milliseconds: 40),
      );
      await second.open();

      expect(platform.log, contains('create 1'));
      expect(platform.log, isNot(contains('release end 0')));
      // Let the stuck release go, so no test after this one waits for it.
      platform.holdDispose!.complete();
      await second.dispose();
    },
  );

  test(
    'a pause during availableCameras does not start a second camera',
    () async {
      await install(_FakePlatform());
      final gateway = PluginCameraGateway();
      final hold = Completer<void>();
      platform.holdCameras = hold;

      // Open #1 is still looking for cameras when the app pauses and resumes.
      final first = gateway.open();
      final firstEnds = expectLater(
        first,
        throwsA(isA<CameraGatewayException>()),
      );
      await settle();
      unawaited(gateway.dispose());
      await gateway.open();
      // Now #1 gets its answer, far too late.
      hold.complete();
      await settle();

      expect(platform.log.where((l) => l.startsWith('create')), ['create 0']);
      await firstEnds;
      expect(await gateway.takePicture(), '/cache/shot.jpg');
      // Only one camera was made, and it is still the open one.
      expect(platform.log.where((l) => l.startsWith('release')), isEmpty);
      await gateway.dispose();
    },
  );

  test(
    'a stale open that ends later does not close the newer camera',
    () async {
      await install(_FakePlatform());
      final gateway = PluginCameraGateway(
        releaseWait: const Duration(milliseconds: 40),
      );
      final hold = Completer<void>();
      platform.holdInit = hold;

      // Open #1 is starting its camera when the app pauses and resumes.
      final first = gateway.open();
      final firstEnds = expectLater(
        first,
        throwsA(isA<CameraGatewayException>()),
      );
      await settle();
      unawaited(gateway.dispose());
      await gateway.open();
      expect(platform.log, contains('create 1'));

      // Camera 0 finishes starting, long after it was given up.
      hold.complete();
      await firstEnds;
      await settle();

      // Camera 1 is still the open one: it was never released and still shoots.
      expect(platform.log, isNot(contains('release start 1')));
      expect(await gateway.takePicture(), '/cache/shot.jpg');
      await gateway.dispose();
    },
  );

  test(
    'a pause while an open waits for the old camera makes no extra camera',
    () async {
      await install(_FakePlatform());
      final gateway = PluginCameraGateway();
      await gateway.open();
      platform.holdDispose = Completer<void>();
      unawaited(gateway.dispose());

      // Open #1 waits for camera 0 to close; the app pauses and resumes.
      final first = gateway.open();
      final firstEnds = expectLater(
        first,
        throwsA(isA<CameraGatewayException>()),
      );
      await settle();
      unawaited(gateway.dispose());
      final second = gateway.open();
      await settle();
      platform.holdDispose!.complete();
      await second;
      await firstEnds;

      expect(platform.log.where((l) => l.startsWith('create')), [
        'create 0',
        'create 1',
      ]);
      await gateway.dispose();
    },
  );

  test('on a phone the picture is upright and tall', () async {
    await install(_FakePlatform());
    final gateway = PluginCameraGateway(displayRotation: () async => 0);
    await gateway.open();
    // Android's plugin follows the screen; a lock would be to the device's
    // natural way, which is wide on many large screens.
    expect(platform.log, isNot(contains('lock 0')));
    expect(gateway.previewAspect, 720 / 1280);
    await gateway.dispose();
  });

  test('the picture turns with the screen', () async {
    await install(_FakePlatform());
    var display = 90;
    final gateway = PluginCameraGateway(displayRotation: () async => display);
    await gateway.open();
    expect(gateway.previewAspect, 1280 / 720);

    var told = 0;
    gateway.turned!.addListener(() => told++);
    // Half way round: the screen keeps its size, only the plugin tells.
    display = 270;
    platform.turns.add(
      const DeviceOrientationChangedEvent(DeviceOrientation.landscapeRight),
    );
    await settle();
    expect(told, 1);
    expect(gateway.previewAspect, 1280 / 720);

    display = 0;
    await gateway.screenTurned();
    expect(told, 2);
    expect(gateway.previewAspect, 720 / 1280);
    await gateway.dispose();
  });

  test('an unfolded phone, wide by nature with a sensor at 90, shows a tall '
      'picture on its wide screen', () async {
    await install(_FakePlatform());
    final gateway = PluginCameraGateway(displayRotation: () async => 0);
    await gateway.open();
    // What the plugin calls such a screen when it is not turned at all.
    platform.turns.add(
      const DeviceOrientationChangedEvent(DeviceOrientation.landscapeLeft),
    );
    await settle();
    expect(gateway.previewAspect, 720 / 1280);
    await gateway.dispose();
  });

  test(
    'My photo and the scan ask for 1080p and leave the zoom alone',
    () async {
      await install(_FakePlatform());
      final gateway = PluginCameraGateway();
      await gateway.open();
      await gateway.setZoom(2);

      expect(platform.preset, ResolutionPreset.veryHigh);
      expect(platform.zoomReads, 0);
      expect(platform.zooms, isEmpty);
      expect(gateway.maxZoom, 1);
      await gateway.dispose();
    },
  );

  test('a catalog photo asks for 4K and 2x', () async {
    await install(_FakePlatform());
    final gateway = PluginCameraGateway.catalogPhoto();
    await gateway.open();

    expect(platform.preset, ResolutionPreset.ultraHigh);
    expect(platform.zooms, [2]);
    expect(gateway.zoom, 2);
    expect(gateway.maxZoom, 8);
    await gateway.dispose();
  });

  test('the zoom stays within what the phone has', () async {
    await install(_FakePlatform()..maxZoom = 1.5);
    final gateway = PluginCameraGateway.catalogPhoto();
    await gateway.open();
    expect(gateway.zoom, 1.5);

    await gateway.setZoom(0.2);
    expect(gateway.zoom, 1);
    await gateway.setZoom(20);
    expect(platform.zooms, [1.5, 1, 1.5]);
    await gateway.dispose();
  });

  test('the chosen zoom is kept when the camera opens again', () async {
    await install(_FakePlatform());
    final gateway = PluginCameraGateway.catalogPhoto();
    await gateway.open();
    await gateway.setZoom(1);
    await gateway.dispose();
    await gateway.open();

    expect(platform.zooms, [2, 1, 1]);
    expect(gateway.zoom, 1);
    await gateway.dispose();
  });

  test('a phone that cannot zoom opens and shoots without an error', () async {
    for (final p in [
      _FakePlatform()..maxZoom = 1,
      _FakePlatform()..zoomFails = true,
    ]) {
      await install(p);
      final gateway = PluginCameraGateway.catalogPhoto();
      await gateway.open();
      await gateway.setZoom(2);

      expect(platform.zooms, isEmpty);
      expect(gateway.zoom, 1);
      expect(gateway.maxZoom, 1);
      expect(await gateway.takePicture(), '/cache/shot.jpg');
      await gateway.dispose();
    }
  });

  test('a zoom that fails is in the readout under its own name', () async {
    await install(_FakePlatform()..zoomFails = true);
    final d = CaptureDiagnostics();
    final gateway = PluginCameraGateway.catalogPhoto(diagnostics: d);
    await gateway.open();

    expect(d.values['zoom'], contains('zoomStateNotSet'));
    expect(d.values['camera error'], 'none');
    await gateway.dispose();
  });

  test('a zoom that never answers does not hold the open', () async {
    await install(_FakePlatform()..zoomHangs = true);
    final d = CaptureDiagnostics();
    final gateway = PluginCameraGateway.catalogPhoto(
      diagnostics: d,
      releaseWait: const Duration(milliseconds: 40),
    );
    await gateway.open();

    expect(gateway.zoom, 1);
    expect(d.values['zoom'], contains('TimeoutException'));
    await gateway.dispose();
  });

  test('a frame is turned by the sensor less the screen', () {
    List<int> turns(int sensor, {bool front = false}) => [
      for (final display in [0, 90, 180, 270])
        frameRotation(sensor, display, front: front),
    ];
    expect(turns(90), [90, 0, 270, 180]);
    expect(turns(270), [270, 180, 90, 0]);
    expect(turns(0), [0, 270, 180, 90]);
    expect(turns(270, front: true), [270, 0, 90, 180]);
  });
}
