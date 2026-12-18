import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/camera_frame.dart';
import 'package:mukihylly/logic/rgba_image.dart';

/// A raw 4 wide, 2 high YUV picture whose luma is the pixel's index 0..7 times
/// 30, with no colour (chroma 128).
CameraFrame raw(int rotation) {
  final y = Uint8List.fromList([for (var i = 0; i < 8; i++) i * 30]);
  return CameraFrame.yuv(
    atMs: 5,
    rawWidth: 4,
    rawHeight: 2,
    rotation: rotation,
    y: y,
    yRowStride: 4,
    u: Uint8List.fromList([128, 128]),
    v: Uint8List.fromList([128, 128]),
    uvRowStride: 2,
    uvPixelStride: 1,
  );
}

void main() {
  group('rotation', () {
    test('0 keeps the picture', () {
      final f = raw(0);
      expect((f.width, f.height), (4, 2));
      expect(f.lumaAt(0, 0), 0);
      expect(f.lumaAt(3, 1), 210);
    });

    test(
      '90 turns it clockwise: the left column of the raw is the top row',
      () {
        final f = raw(90);
        expect((f.width, f.height), (2, 4));
        // Raw (0,0) = 0 and raw (0,1) = 120 become the top row, the bottom raw
        // row first: upright (0,0) is raw (0, rawH-1) = 120.
        expect(f.lumaAt(0, 0), 120);
        expect(f.lumaAt(1, 0), 0);
        expect(f.lumaAt(0, 3), 210);
        expect(f.lumaAt(1, 3), 90);
      },
    );

    test('180 turns it half way', () {
      final f = raw(180);
      expect(f.lumaAt(0, 0), 210);
      expect(f.lumaAt(3, 1), 0);
    });

    test('270 turns it the other way', () {
      final f = raw(270);
      expect((f.width, f.height), (2, 4));
      expect(f.lumaAt(0, 0), 90);
      expect(f.lumaAt(1, 0), 210);
      expect(f.lumaAt(0, 3), 0);
    });
  });

  group('crop', () {
    test('cuts the region and scales the long side down', () {
      final image = RgbaImage.blank(200, 100);
      for (var y = 0; y < 100; y++) {
        for (var x = 0; x < 200; x++) {
          final i = (y * 200 + x) * 4;
          image.pixels[i] = x < 100 ? 255 : 0;
          image.pixels[i + 3] = 255;
        }
      }
      final f = CameraFrame.rgba(image, atMs: 0);
      final left = f.crop(const FrameRegion(0, 0, 0.5, 1), maxSide: 50);
      expect((left.width, left.height), (50, 50));
      expect(left.pixels[0], 255);
      final right = f.crop(const FrameRegion(0.5, 0, 1, 1), maxSide: 50);
      expect(right.pixels[0], 0);
      // Never enlarged.
      final small = f.crop(const FrameRegion(0, 0, 0.1, 0.2), maxSide: 500);
      expect((small.width, small.height), (20, 20));
    });

    test('turns YUV into colour (a red patch)', () {
      // Y 76, Cb 85, Cr 255 is about pure red.
      final f = CameraFrame.yuv(
        atMs: 0,
        rawWidth: 2,
        rawHeight: 2,
        rotation: 0,
        y: Uint8List.fromList([76, 76, 76, 76]),
        yRowStride: 2,
        u: Uint8List.fromList([85]),
        v: Uint8List.fromList([255]),
        uvRowStride: 1,
        uvPixelStride: 1,
      );
      final c = f.crop(const FrameRegion(0, 0, 1, 1), maxSide: 10);
      expect(c.pixels[0], greaterThan(240));
      expect(c.pixels[1], lessThan(20));
      expect(c.pixels[2], lessThan(20));
      expect(c.pixels[3], 255);
    });

    test('an interleaved chroma plane (two planes) reads Cb then Cr', () {
      final uv = Uint8List.fromList([85, 255]);
      final f = CameraFrame.yuv(
        atMs: 0,
        rawWidth: 2,
        rawHeight: 2,
        rotation: 0,
        y: Uint8List.fromList([76, 76, 76, 76]),
        yRowStride: 2,
        u: uv,
        v: Uint8List.sublistView(uv, 1),
        uvRowStride: 2,
        uvPixelStride: 2,
      );
      expect(
        f.crop(const FrameRegion(0, 0, 1, 1), maxSide: 4).pixels[0],
        greaterThan(240),
      );
    });
  });

  test('the signature is a small picture of the region', () {
    final image = RgbaImage.blank(100, 100);
    for (var i = 0; i < image.pixels.length; i += 4) {
      image.pixels[i] = image.pixels[i + 1] = image.pixels[i + 2] = 200;
      image.pixels[i + 3] = 255;
    }
    final s = CameraFrame.rgba(
      image,
      atMs: 0,
    ).signature(const FrameRegion(0, 0, 1, 1), cols: 4, rows: 6);
    expect(s.length, 24);
    expect(s.every((v) => (v - 200).abs() <= 1), isTrue);
  });

  test('a region grows by its share and stays inside', () {
    const r = FrameRegion(0.1, 0.4, 0.5, 0.6);
    final p = r.padded(0.5);
    expect(p.left, closeTo(0, 1e-9));
    expect(p.right, closeTo(0.7, 1e-9));
    expect(p.top, closeTo(0.3, 1e-9));
    expect(p.bottom, closeTo(0.7, 1e-9));
  });

  group('crop of a turned colour picture', () {
    // Raw 4 x 2, the left two columns red, the right two blue.
    CameraFrame split(int rotation, {bool interleaved = false}) {
      final Uint8List u;
      final Uint8List v;
      if (interleaved) {
        // CbCr CbCr in one plane: v starts one byte after u.
        final uv = Uint8List.fromList([90, 240, 240, 110]);
        u = uv;
        v = Uint8List.sublistView(uv, 1);
      } else {
        u = Uint8List.fromList([90, 240]);
        v = Uint8List.fromList([240, 110]);
      }
      return CameraFrame.yuv(
        atMs: 0,
        rawWidth: 4,
        rawHeight: 2,
        rotation: rotation,
        y: Uint8List.fromList(List.filled(8, 100)),
        yRowStride: 4,
        u: u,
        v: v,
        uvRowStride: interleaved ? 4 : 2,
        uvPixelStride: interleaved ? 2 : 1,
      );
    }

    (int, int, int) at(RgbaImage i, int x, int y) {
      final o = (y * i.width + x) * 4;
      return (i.pixels[o], i.pixels[o + 1], i.pixels[o + 2]);
    }

    bool red((int, int, int) p) => p.$1 > p.$3 + 60;
    bool blue((int, int, int) p) => p.$3 > p.$1 + 60;

    for (final interleaved in [false, true]) {
      final label = interleaved ? 'interleaved chroma' : 'separate chroma';
      test('at 0 ($label): red left, blue right', () {
        final i = split(
          0,
          interleaved: interleaved,
        ).crop(const FrameRegion(0, 0, 1, 1), maxSide: 100);
        expect((i.width, i.height), (4, 2));
        expect(red(at(i, 0, 0)) && red(at(i, 1, 1)), isTrue);
        expect(blue(at(i, 2, 0)) && blue(at(i, 3, 1)), isTrue);
      });

      test('at 90 ($label): red on top, blue below', () {
        final i = split(
          90,
          interleaved: interleaved,
        ).crop(const FrameRegion(0, 0, 1, 1), maxSide: 100);
        expect((i.width, i.height), (2, 4));
        expect(red(at(i, 0, 0)) && red(at(i, 1, 1)), isTrue);
        expect(blue(at(i, 0, 2)) && blue(at(i, 1, 3)), isTrue);
      });

      test('at 270 ($label): blue on top, red below', () {
        final i = split(
          270,
          interleaved: interleaved,
        ).crop(const FrameRegion(0, 0, 1, 1), maxSide: 100);
        expect(blue(at(i, 0, 0)) && blue(at(i, 1, 1)), isTrue);
        expect(red(at(i, 0, 2)) && red(at(i, 1, 3)), isTrue);
      });

      test('at 180 ($label): blue left, red right', () {
        final i = split(
          180,
          interleaved: interleaved,
        ).crop(const FrameRegion(0, 0, 1, 1), maxSide: 100);
        expect(blue(at(i, 0, 0)) && blue(at(i, 1, 1)), isTrue);
        expect(red(at(i, 2, 0)) && red(at(i, 3, 1)), isTrue);
      });
    }

    test('a region of a turned frame takes the upright area', () {
      // At 90 the top half is red: a crop of the bottom half is all blue.
      final i = split(90).crop(const FrameRegion(0, 0.5, 1, 1), maxSide: 100);
      expect((i.width, i.height), (2, 2));
      expect(blue(at(i, 0, 0)) && blue(at(i, 1, 1)), isTrue);
    });
  });
}
