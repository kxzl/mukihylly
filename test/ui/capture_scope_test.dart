import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/camera_gateway.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/ui/capture_scope.dart';

import '../helpers/fake_camera_gateway.dart';

class _NoStore extends Fake implements PhotoStore {}

class _NoPipeline extends Fake implements PhotoPipeline {}

void main() {
  test('without a catalog camera the services give the usual one', () {
    final usual = FakeCameraGateway();
    final sharp = FakeCameraGateway();
    CaptureServices services(CameraGateway Function()? catalog) =>
        CaptureServices(
          photos: _NoStore(),
          pipeline: _NoPipeline(),
          camera: () => usual,
          catalogCamera: catalog,
        );
    expect(services(null).newCatalogCamera(), same(usual));
    expect(services(() => sharp).newCatalogCamera(), same(sharp));
  });
}
