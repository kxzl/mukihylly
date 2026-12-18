import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart' as plugin;
import 'package:camera_platform_interface/camera_platform_interface.dart'
    show CameraImageData, CameraImageFormat, CameraImagePlane, ImageFormatGroup;
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/camera_gateway.dart';
import 'package:mukihylly/data/fake_frames_gateway.dart';
import 'package:mukihylly/logic/camera_frame.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:mukihylly/logic/rgba_image.dart';

import '../helpers/wait_for.dart';

RgbaImage coloured() {
  final image = RgbaImage.blank(40, 30);
  for (var i = 0; i < image.pixels.length; i += 4) {
    image.pixels.setRange(i, i + 4, const [200, 60, 40, 255]);
  }
  return image;
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('fake-frames'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('an empty folder is a camera error', () async {
    final gateway = FakeFramesGateway(dir);
    await expectLater(
      gateway.open(),
      throwsA(
        isA<CameraGatewayException>().having(
          (e) => e.failure,
          'failure',
          CameraFailure.error,
        ),
      ),
    );
  });

  testWidgets('streams each picture on a white frame, then a blank gap', (
    tester,
  ) async {
    File('${dir.path}/a.png').writeAsBytesSync(encodePng(coloured()));
    final gateway = FakeFramesGateway(
      dir,
      showFor: const Duration(milliseconds: 150),
      gapFor: const Duration(milliseconds: 150),
      every: const Duration(milliseconds: 15),
    );
    addTearDown(gateway.dispose);
    final frames = <CameraFrame>[];
    await tester.runAsync(() async {
      await gateway.open();
      await gateway.startFrames(frames.add);
      await waitFor(
        () => frames.any((f) => f.atMs >= 150) && frames.length > 12,
        reason: 'frames of a picture and of a gap',
      );
      await gateway.stopFrames();
      final count = frames.length;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(frames.length, count, reason: 'no frames after stopFrames');
    });
    expect(frames.first.width, FakeFramesGateway.frameWidth);
    expect(frames.first.height, FakeFramesGateway.frameHeight);
    // On show the middle has the picture's red; in the gap it is all white.
    final show = frames.firstWhere((f) => f.atMs < 100);
    final gap = frames.firstWhere((f) => f.atMs >= 170 && f.atMs < 290);
    int red(CameraFrame f) =>
        f.crop(const FrameRegion(0.4, 0.35, 0.6, 0.45), maxSide: 8).pixels[1];
    expect(red(show), lessThan(100));
    expect(red(gap), 255);
  });

  testWidgets('the manual shutter takes the frame on show', (tester) async {
    File('${dir.path}/a.png').writeAsBytesSync(encodePng(coloured()));
    final gateway = FakeFramesGateway(dir);
    addTearDown(gateway.dispose);
    final path = await tester.runAsync(() async {
      await gateway.open();
      return gateway.takePicture();
    });
    expect(File(path!).existsSync(), isTrue);
    File(path).parent.deleteSync(recursive: true);
  });

  group('frameOf (plugin picture to frame)', () {
    plugin.CameraImage image(List<CameraImagePlane> planes) =>
        plugin.CameraImage.fromPlatformInterface(
          CameraImageData(
            format: const CameraImageFormat(ImageFormatGroup.yuv420, raw: 35),
            planes: planes,
            width: 4,
            height: 2,
          ),
        );

    CameraImagePlane plane(int length, int row, int pixel) => CameraImagePlane(
      bytes: Uint8List(length),
      bytesPerRow: row,
      bytesPerPixel: pixel,
    );

    test('three planes (Android) keep their size and time', () {
      final f = frameOf(
        image([plane(8, 4, 1), plane(2, 2, 1), plane(2, 2, 1)]),
        rotation: 90,
        atMs: 7,
      )!;
      expect((f.width, f.height, f.atMs), (2, 4, 7));
    });

    test('two planes (iPhone) read chroma interleaved', () {
      final f = frameOf(
        image([plane(8, 4, 1), plane(4, 4, 2)]),
        rotation: 0,
        atMs: 0,
      )!;
      expect((f.width, f.height), (4, 2));
    });

    test('any other layout is skipped', () {
      expect(frameOf(image([plane(8, 4, 1)]), rotation: 0, atMs: 0), isNull);
    });
  });
}
