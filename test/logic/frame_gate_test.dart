import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/camera_frame.dart';
import 'package:mukihylly/logic/frame_gate.dart';
import 'package:mukihylly/logic/rgba_image.dart';

import '../helpers/generated_mug.dart';

const all = FrameRegion(0, 0, 1, 1);

/// A frame of one grey level, or a stripe pattern, taken at [atMs].
CameraFrame grey(int level, int atMs) {
  final image = RgbaImage.blank(64, 64);
  for (var i = 0; i < image.pixels.length; i += 4) {
    image.pixels[i] = image.pixels[i + 1] = image.pixels[i + 2] = level;
    image.pixels[i + 3] = 255;
  }
  return CameraFrame.rgba(image, atMs: atMs);
}

/// A drawn mug on white: sharp, or blurred by a box of radius [blur] pixels.
RgbaImage mugPicture({int blur = 0}) {
  final mug = GeneratedMug(
    canvasWidth: 320,
    canvasHeight: 300,
    left: 50,
    top: 50,
    bodyWidth: 150,
    bodyHeight: 170,
    color: const [0.8, 0.3, 0.2],
  ).build();
  final out = RgbaImage.blank(320, 300);
  for (var y = 0; y < 300; y++) {
    for (var x = 0; x < 320; x++) {
      for (var c = 0; c < 3; c++) {
        var sum = 0, n = 0;
        for (var j = -blur; j <= blur; j++) {
          for (var i = -blur; i <= blur; i++) {
            final yy = y + j, xx = x + i;
            if (yy < 0 || xx < 0 || yy >= 300 || xx >= 320) continue;
            final p = (yy * 320 + xx) * 4;
            final a = mug.pixels[p + 3];
            sum += (mug.pixels[p + c] * a + 255 * (255 - a)) ~/ 255;
            n++;
          }
        }
        out.pixels[(y * 320 + x) * 4 + c] = sum ~/ n;
      }
      out.pixels[(y * 320 + x) * 4 + 3] = 255;
    }
  }
  return out;
}

/// The drawn mug as a frame, every channel raised by [lift], moved [shift]
/// pixels to the right.
CameraFrame mugFrame(int atMs, int lift, {int shift = 0}) {
  final src = _mug;
  final out = RgbaImage.blank(src.width, src.height);
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      final sx = (x - shift).clamp(0, src.width - 1);
      final i = (y * src.width + sx) * 4;
      final o = (y * src.width + x) * 4;
      for (var c = 0; c < 3; c++) {
        out.pixels[o + c] = (src.pixels[i + c] + lift).clamp(0, 255);
      }
      out.pixels[o + 3] = 255;
    }
  }
  return CameraFrame.rgba(out, atMs: atMs);
}

final RgbaImage _mug = mugPicture();

void main() {
  group('steadiness', () {
    test('the first frame is not steady yet', () {
      expect(FrameGate().isSteady(grey(100, 0), all), isFalse);
    });

    test('two like pictures 120 ms apart are steady', () {
      final gate = FrameGate()..isSteady(grey(100, 0), all);
      expect(gate.isSteady(grey(101, 130), all), isTrue);
    });

    test('a change of the picture is moving', () {
      final gate = FrameGate()..isSteady(mugFrame(0, 0), all);
      expect(gate.isSteady(mugFrame(130, 0, shift: 40), all), isFalse);
    });

    test('an exposure step alone is not motion', () {
      // The camera darkens the whole picture by 20: no part moved.
      final gate = FrameGate()..isSteady(mugFrame(0, 0), all);
      expect(gate.isSteady(mugFrame(130, -20), all), isTrue);
      expect(gate.lastMotion, lessThan(1));
    });

    test('a hand-held tremor of a pixel is still steady', () {
      final gate = FrameGate()..isSteady(mugFrame(0, 0), all);
      expect(gate.isSteady(mugFrame(130, 0, shift: 1), all), isTrue);
    });

    test('motionBetween takes the mean shift out', () {
      final a = Uint8List.fromList([10, 20, 30, 40]);
      final b = Uint8List.fromList([20, 30, 40, 50]);
      expect(FrameGate.motionBetween(a, b), 0);
      final c = Uint8List.fromList([10, 20, 30, 60]);
      expect(FrameGate.motionBetween(a, c), closeTo(7.5, 1e-9));
    });

    test('between two looks the last answer holds', () {
      final gate = FrameGate()..isSteady(mugFrame(0, 0), all);
      expect(gate.isSteady(mugFrame(130, 0), all), isTrue);
      // 20 ms later: no new look, even for a different picture.
      expect(gate.isSteady(mugFrame(150, 0, shift: 40), all), isTrue);
      // The look after 120 ms sees the change.
      expect(gate.isSteady(mugFrame(260, 0, shift: 40), all), isFalse);
      expect(gate.isSteady(mugFrame(400, 0, shift: 40), all), isTrue);
    });

    test('a flat outline is told apart from one with a mug in it', () {
      final gate = FrameGate()..isSteady(grey(240, 0), all);
      expect(gate.flat, isTrue);
      gate.isSteady(CameraFrame.rgba(mugPicture(), atMs: 200), all);
      expect(gate.flat, isFalse);
      gate.reset();
      expect(gate.flat, isFalse);
    });

    test('a reset forgets the past', () {
      final gate = FrameGate()
        ..isSteady(grey(100, 0), all)
        ..isSteady(grey(100, 130), all);
      gate.reset();
      expect(gate.isSteady(grey(100, 300), all), isFalse);
    });

    test('only the outline region counts', () {
      final a = RgbaImage.blank(64, 64);
      final b = RgbaImage.blank(64, 64);
      for (var i = 0; i < a.pixels.length; i += 4) {
        a.pixels[i + 3] = b.pixels[i + 3] = 255;
      }
      // Everything left of the middle changes; the region is the right part.
      for (var y = 0; y < 64; y++) {
        for (var x = 0; x < 32; x++) {
          b.pixels[(y * 64 + x) * 4] = 255;
        }
      }
      const right = FrameRegion(0.5, 0, 1, 1);
      final gate = FrameGate()..isSteady(CameraFrame.rgba(a, atMs: 0), right);
      expect(gate.isSteady(CameraFrame.rgba(b, atMs: 130), right), isTrue);
    });
  });

  group('contrast and sharpness', () {
    test('a flat picture is empty', () {
      final stats = cropStats(grey(120, 0).crop(all, maxSide: 100));
      expect(stats.empty, isTrue);
    });

    test('a picture with a mug-like pattern is not empty and is sharp', () {
      final stats = cropStats(mugPicture());
      expect(stats.empty, isFalse);
      expect(stats.blurry, isFalse, reason: 'sharpness ${stats.sharpness}');
    });

    test('the same picture blurred is blurry', () {
      final sharp = cropStats(mugPicture());
      final soft = cropStats(mugPicture(blur: 9));
      expect(soft.empty, isFalse);
      expect(soft.blurry, isTrue, reason: 'sharpness ${soft.sharpness}');
      expect(soft.sharpness, lessThan(sharp.sharpness / 2));
    });

    test('dark and light versions of a picture count the same', () {
      final a = mugPicture();
      final b = RgbaImage.blank(a.width, a.height);
      for (var i = 0; i < a.pixels.length; i += 4) {
        for (var c = 0; c < 3; c++) {
          b.pixels[i + c] = a.pixels[i + c] ~/ 2;
        }
        b.pixels[i + 3] = 255;
      }
      expect(cropStats(b).sharpness, closeTo(cropStats(a).sharpness, 0.01));
    });
  });

  group('scene change since a mark', () {
    CameraFrame mugAt(int atMs, {int shift = 0}) {
      final image = RgbaImage.blank(64, 64);
      for (var y = 0; y < 64; y++) {
        for (var x = 0; x < 64; x++) {
          final v = ((x + shift) ~/ 8 + y ~/ 8).isEven ? 40 : 220;
          final i = (y * 64 + x) * 4;
          image.pixels[i] = image.pixels[i + 1] = image.pixels[i + 2] = v;
          image.pixels[i + 3] = 255;
        }
      }
      return CameraFrame.rgba(image, atMs: atMs);
    }

    test('nothing marked counts as changed', () {
      final g = FrameGate()..isSteady(mugAt(0), all);
      expect(g.changed, isTrue);
    });

    test('the same scene after a mark is not a change', () {
      final g = FrameGate()
        ..isSteady(mugAt(0), all)
        ..isSteady(mugAt(150), all)
        ..mark();
      g.isSteady(mugAt(300), all);
      expect(g.changed, isFalse);
    });

    test('another picture after a mark is a change', () {
      final g = FrameGate()
        ..isSteady(mugAt(0), all)
        ..isSteady(mugAt(150), all)
        ..mark();
      g.isSteady(grey(30, 300), all);
      expect(g.changed, isTrue);
    });

    test('an empty outline forgets the mark: the same scene is new again', () {
      final g = FrameGate()
        ..isSteady(mugAt(0), all)
        ..isSteady(mugAt(150), all)
        ..mark()
        ..isSteady(grey(240, 300), all);
      expect(g.flat, isTrue);
      g.isSteady(mugAt(450), all);
      expect(g.changed, isTrue);
    });

    test('reset forgets the mark', () {
      final g = FrameGate()
        ..isSteady(mugAt(0), all)
        ..isSteady(mugAt(150), all)
        ..mark()
        ..reset();
      g.isSteady(mugAt(300), all);
      expect(g.changed, isTrue);
    });
  });
}
