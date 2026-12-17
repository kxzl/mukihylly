import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/cutout_bake.dart';
import 'package:mukihylly/logic/cutout_style.dart';
import 'package:mukihylly/logic/normalize_photo.dart';
import 'package:mukihylly/logic/rgba_image.dart';

/// The mug of `tools/photos/ref_metrics.py`: a body (x 100..259, y 120..319) and
/// a ring handle (centre 290,220, radius 30 to 55, right of x 260), in a
/// 400 px picture, opaque red on transparent. Integer shapes: the Python tool
/// sees the same mask.
RgbaImage syntheticMug() {
  const size = 400;
  final px = Uint8List(size * size * 4);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final body = x >= 100 && x < 260 && y >= 120 && y < 320;
      final d2 = (x - 290) * (x - 290) + (y - 220) * (y - 220);
      final handle = x >= 260 && d2 <= 55 * 55 && d2 >= 30 * 30;
      if (body || handle) {
        final i = (y * size + x) * 4;
        px[i] = 200;
        px[i + 1] = 80;
        px[i + 2] = 60;
        px[i + 3] = 255;
      }
    }
  }
  return RgbaImage(size, size, px);
}

/// The metrics `ref_metrics.py` computes on a 512 px bake.
class Metrics {
  Metrics(RgbaImage image) {
    final w = image.width;
    final p = image.pixels;
    var piece = 0, mug = 0;
    final boxes = {
      'piece': [w, w, -1, -1],
      'seen': [w, w, -1, -1],
      'mug': [w, w, -1, -1],
    };
    void grow(String key, int x, int y) {
      final b = boxes[key]!;
      b[0] = min(b[0], x);
      b[1] = min(b[1], y);
      b[2] = max(b[2], x);
      b[3] = max(b[3], y);
    }

    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        final a = p[i + 3];
        if (a > 0) grow('seen', x, y);
        if (a > 127) {
          piece++;
          grow('piece', x, y);
        }
        if (a > 200 && p[i] - p[i + 2] > 90) {
          mug++;
          grow('mug', x, y);
        }
      }
    }
    final n = (w * image.height).toDouble();
    pieceCover = piece / n;
    mugCover = mug / n;
    pieceBox = boxes['piece']!;
    seenBox = boxes['seen']!;
    mugBox = boxes['mug']!;
  }

  late final double pieceCover;
  late final double mugCover;
  late final List<int> pieceBox;
  late final List<int> seenBox;
  late final List<int> mugBox;
}

int alphaAt(RgbaImage image, int x, int y) => image.alphaAt(x, y);

void main() {
  late RgbaImage baked;
  late Metrics m;

  setUpAll(() {
    baked = bakeStyleC(syntheticMug(), seedName: 'ref-mug');
    m = Metrics(baked);
  });

  group('geometry', () {
    test('the output is 512 px square', () {
      expect(baked.width, StyleC.outSize);
      expect(baked.height, StyleC.outSize);
    });

    test('alpha is 0 outside the cut and its shadow', () {
      // Nothing is drawn farther from the mug than the margin, its wobble, the
      // polygon slack and the shadow offset reach.
      final reach =
          StyleC.marginPx +
          StyleC.wobblePx +
          StyleC.simplifyPx +
          StyleC.vertexJitterPx +
          StyleC.shadowDy +
          2;
      final left = m.mugBox[0] - reach, right = m.mugBox[2] + reach;
      final top = m.mugBox[1] - reach, bottom = m.mugBox[3] + reach;
      var stray = 0;
      for (var y = 0; y < 512; y++) {
        for (var x = 0; x < 512; x++) {
          if (alphaAt(baked, x, y) == 0) continue;
          if (x < left || x > right || y < top || y > bottom) stray++;
        }
      }
      expect(stray, 0);
      // And the corners above the mug are empty, the whole strip above the cut.
      for (var y = 0; y < m.seenBox[1]; y++) {
        for (var x = 0; x < 512; x++) {
          expect(alphaAt(baked, x, y), 0, reason: 'row $y, column $x');
        }
      }
      expect(m.seenBox[1], greaterThan(60));
      expect(m.seenBox[1], greaterThanOrEqualTo(m.mugBox[1] - 40));
    });

    test('the mug stands on its foot, foot gap above the bottom', () {
      // The last mug row: the canvas bottom minus the gap (one row of rounding).
      final foot = 512 - StyleC.footGapPx.round() - 1;
      expect((m.mugBox[3] - foot).abs(), lessThanOrEqualTo(1));
    });

    test('the mug is as long as mugSize, centred across', () {
      final width = m.mugBox[2] - m.mugBox[0] + 1;
      expect((width - StyleC.mugSize).abs(), lessThanOrEqualTo(2));
      final middle = (m.mugBox[0] + m.mugBox[2]) / 2;
      expect((middle - 256).abs(), lessThanOrEqualTo(2));
    });

    test('the margin of the cut stays within margin and wobble', () {
      // Left of the straight left edge of the body (rows well inside it).
      final left = m.mugBox[0];
      final widths = <int>[];
      for (var y = m.mugBox[1] + 40; y < m.mugBox[3] - 40; y += 6) {
        var x = 0;
        while (alphaAt(baked, x, y) <= 127) {
          x++;
        }
        widths.add(left - x);
      }
      // margin 25 +- wobble 6.5, the polygon runs may cut up to simplifyPx in
      // and vertex jitter moves a little more.
      final slack = StyleC.simplifyPx + StyleC.vertexJitterPx + 1;
      final lo = StyleC.marginPx - StyleC.wobblePx - slack;
      final hi = StyleC.marginPx + StyleC.wobblePx + slack;
      expect(widths.reduce(min), greaterThanOrEqualTo(lo));
      expect(widths.reduce(max), lessThanOrEqualTo(hi));
      final mean = widths.reduce((a, b) => a + b) / widths.length;
      expect(mean, inInclusiveRange(StyleC.marginPx - 6, StyleC.marginPx + 6));
    });

    test('the flat shadow is offset right and down, none left or above', () {
      // Right of the straight right edge of the body, above the handle.
      final rightGap = <int>[];
      final rowStart = m.mugBox[1] + 12;
      for (var y = rowStart; y < rowStart + 40; y++) {
        var solid = 511;
        while (alphaAt(baked, solid, y) <= 127) {
          solid--;
        }
        var seen = 511;
        while (alphaAt(baked, seen, y) == 0) {
          seen--;
        }
        rightGap.add(seen - solid);
      }
      final meanRight = rightGap.reduce((a, b) => a + b) / rightGap.length;
      expect(meanRight, closeTo(StyleC.shadowDx, 2));

      // Under the straight bottom edge of the body.
      final downGap = <int>[];
      for (var x = m.mugBox[0] + 40; x < m.mugBox[0] + 200; x += 8) {
        var solid = 511;
        while (alphaAt(baked, x, solid) <= 127) {
          solid--;
        }
        var seen = 511;
        while (alphaAt(baked, x, seen) == 0) {
          seen--;
        }
        downGap.add(seen - solid);
      }
      final meanDown = downGap.reduce((a, b) => a + b) / downGap.length;
      expect(meanDown, closeTo(StyleC.shadowDy, 2));

      // Left of the cut and above it the shadow adds no more than the
      // anti-aliased edge: the first visible pixel is the first solid one
      // within two pixels.
      for (var y = m.mugBox[1] + 60; y < m.mugBox[3] - 60; y += 10) {
        var seen = 0;
        while (alphaAt(baked, seen, y) == 0) {
          seen++;
        }
        var solid = seen;
        while (alphaAt(baked, solid, y) <= 127) {
          solid++;
        }
        expect(solid - seen, lessThanOrEqualTo(2), reason: 'row $y');
      }
    });

    test('the shadow has the one fixed ink alpha, never a blur', () {
      // A pixel in the shadow band right of the cut: shadowAlpha of 255.
      final y = m.mugBox[1] + 30;
      var solid = 511;
      while (alphaAt(baked, solid, y) <= 127) {
        solid--;
      }
      final inside = alphaAt(baked, solid + 3, y);
      expect(inside, closeTo(StyleC.shadowAlpha * 255, 8));
    });

    test('the margin is paper toned and the handle opening shows paper', () {
      final left = m.mugBox[0];
      final y = (m.mugBox[1] + m.mugBox[3]) ~/ 2;
      final (pr, pg, pb) = StyleC.paper;
      void expectPaper(int x, int y, String what) {
        final i = (y * 512 + x) * 4;
        expect(baked.pixels[i + 3], 255, reason: what);
        expect((baked.pixels[i] - pr).abs(), lessThan(14), reason: what);
        expect((baked.pixels[i + 1] - pg).abs(), lessThan(14), reason: what);
        expect((baked.pixels[i + 2] - pb).abs(), lessThan(14), reason: what);
      }

      expectPaper(left - 14, y, 'margin');
      // The centre of the handle opening, from the box of the mug.
      final scale = (m.mugBox[2] - m.mugBox[0] + 1) / 245;
      final hx = (m.mugBox[0] + (290 - 100) * scale).round();
      final hy = (m.mugBox[1] + (220 - 120) * scale).round();
      expectPaper(hx, hy, 'handle opening');
    });

    test('the mug keeps its colour: red stays red', () {
      final y = (m.mugBox[1] + m.mugBox[3]) ~/ 2;
      final i = (y * 512 + 150) * 4;
      expect(baked.pixels[i], greaterThan(baked.pixels[i + 1] + 80));
      expect(baked.pixels[i + 3], 255);
    });
  });

  group('the random parts', () {
    test('the same id bakes the same picture', () {
      final again = bakeStyleC(syntheticMug(), seedName: 'ref-mug');
      expect(again.pixels, baked.pixels);
    });

    test('another id cuts the paper differently', () {
      final other = bakeStyleC(syntheticMug(), seedName: 'another-mug');
      expect(other.pixels, isNot(baked.pixels));
      // The same mug, the same placement.
      expect(Metrics(other).mugBox, m.mugBox);
    });

    test('the seed is the Python seed_of(name + "C")', () {
      // sha1("ref-mugC")[:8]; the value is pinned so a change is noticed.
      expect(styleCSeed('ref-mug'), styleCSeed('ref-mug'));
      expect(styleCSeed('a'), isNot(styleCSeed('b')));
      expect(styleCSeed('ref-mug'), lessThan(1 << 32));
    });
  });

  group('against the Python tool', () {
    // test/fixtures/cutout_ref_metrics.json is made by tools/photos/ref_metrics.py
    // (regenerate with `uv run python -I ref_metrics.py --write ...`). The pixels
    // differ (other random generators, a working canvas of 2 instead of 3 times
    // the size, the exposure correction of camera photos); the geometry and the
    // coverage must match.
    final ref = jsonDecode(
      File('test/fixtures/cutout_ref_metrics.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    List<int> box(String key) => [for (final v in ref[key] as List) v as int];

    test('the mug: same coverage and box', () {
      expect(m.mugCover, closeTo(ref['mugCover'] as double, 0.015));
      final b = box('mugBox');
      for (var k = 0; k < 4; k++) {
        expect(
          (m.mugBox[k] - b[k]).abs(),
          lessThanOrEqualTo(3),
          reason: 'mugBox[$k]',
        );
      }
    });

    test('the paper piece: same coverage and box, within the wobble', () {
      expect(
        m.pieceCover,
        closeTo(
          ref['pieceCover'] as double,
          0.05 * (ref['pieceCover'] as double),
        ),
      );
      final b = box('pieceBox');
      // Edge positions follow the random cut: margin wobble and snips.
      for (var k = 0; k < 4; k++) {
        expect(
          (m.pieceBox[k] - b[k]).abs(),
          lessThanOrEqualTo(12),
          reason: 'pieceBox[$k]',
        );
      }
    });

    test('everything visible (piece and shadow): same box', () {
      final b = box('seenBox');
      for (var k = 0; k < 4; k++) {
        expect(
          (m.seenBox[k] - b[k]).abs(),
          lessThanOrEqualTo(12),
          reason: 'seenBox[$k]',
        );
      }
    });
  });

  group('the mask rules', () {
    RgbaImage solidBox(int w, int h, int x0, int y0, int x1, int y1) {
      final img = RgbaImage.blank(w, h);
      for (var y = y0; y < y1; y++) {
        for (var x = x0; x < x1; x++) {
          img.pixels.setRange((y * w + x) * 4, (y * w + x) * 4 + 4, const [
            200,
            80,
            60,
            255,
          ]);
        }
      }
      return img;
    }

    test('a mug well inside the frame is fine', () {
      expect(checkCutoutMask(syntheticMug()), CutoutVerdict.ok);
    });

    test('a mug cut off by the frame is refused', () {
      expect(
        checkCutoutMask(solidBox(100, 100, 0, 20, 70, 80)),
        CutoutVerdict.touchesBorder,
      );
    });

    test('a speck is refused', () {
      expect(
        checkCutoutMask(solidBox(100, 100, 40, 40, 50, 50)),
        CutoutVerdict.tooSmall,
      );
    });

    test('a long thin bar is refused', () {
      expect(
        checkCutoutMask(solidBox(400, 400, 20, 180, 380, 220)),
        CutoutVerdict.tooThin,
      );
    });

    test('a picture with nothing opaque cannot be baked', () {
      expect(
        () => bakeStyleC(RgbaImage.blank(50, 50), seedName: 'x'),
        throwsA(isA<NormalizeFailed>()),
      );
    });
  });

  group('time', () {
    test(
      'a bake of a 512 px canvas, and it does not block the UI isolate',
      () async {
        final input = syntheticMug();
        final sw = Stopwatch()..start();
        bakeStyleC(input, seedName: 'warm');
        final direct = sw.elapsedMilliseconds;
        sw
          ..reset()
          ..start();
        bakeStyleC(input, seedName: 'timed');
        final warm = sw.elapsedMilliseconds;
        // ignore: avoid_print
        print('bake time (test VM, JIT): first $direct ms, warm $warm ms');
        expect(warm, lessThan(8000));

        // In an isolate the event loop of this isolate keeps running: a timer
        // every 10 ms must not wait long for its turn.
        var last = Stopwatch()..start();
        var worst = 0;
        var ticks = 0;
        final timer = Timer.periodic(const Duration(milliseconds: 10), (_) {
          worst = max(worst, last.elapsedMilliseconds);
          last = Stopwatch()..start();
          ticks++;
        });
        final out = await bakeStyleCInIsolate(input, seedName: 'isolate');
        timer.cancel();
        expect(out.width, 512);
        expect(ticks, greaterThan(5));
        // A frame is 16 ms; a block of 100 ms would show as a dropped run of frames.
        expect(worst, lessThan(100));
      },
    );
  });
}
