import 'package:camera/camera.dart' as plugin;
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/camera_gateway.dart';

void main() {
  test('the three permission codes of the plugin mean permission denied', () {
    for (final code in [
      'CameraAccessDenied',
      'CameraAccessDeniedWithoutPrompt',
      'CameraAccessRestricted',
    ]) {
      expect(
        mapCameraException(plugin.CameraException(code, 'no')).failure,
        CameraFailure.permissionDenied,
        reason: code,
      );
    }
  });

  test('any other plugin error is a camera error', () {
    expect(
      mapCameraException(plugin.CameraException('Other', 'x')).failure,
      CameraFailure.error,
    );
  });

  test('the plugin gateway can be disposed before it was opened', () async {
    final gateway = PluginCameraGateway();

    await gateway.dispose();
    await gateway.dispose();

    await expectLater(
      gateway.takePicture(),
      throwsA(isA<CameraGatewayException>()),
    );
  });
}
