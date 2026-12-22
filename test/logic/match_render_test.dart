// The bake is heavy: on a busy machine the default 30 s was too close.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_litert/flutter_litert.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/fake_subject_segmenter.dart';
import 'package:mukihylly/data/vector_file.dart';
import 'package:mukihylly/logic/cutout_bake.dart';
import 'package:mukihylly/logic/mug_features.dart';
import 'package:mukihylly/logic/mug_index.dart';
import 'package:mukihylly/logic/match_render.dart';
import 'package:mukihylly/logic/normalize_photo.dart';
import 'package:mukihylly/logic/rgba_image.dart';

import '../helpers/generated_mug.dart';

/// Raw mug cut-outs on a transparent canvas, drawn in code: three colours, so
/// the colour part of the match vector is tried too.
List<RgbaImage> _mugs() => [
  for (final (i, color) in const [
    [0.85, 0.25, 0.2],
    [0.2, 0.55, 0.85],
    [0.9, 0.8, 0.3],
  ].indexed)
    GeneratedMug(
      canvasWidth: 640,
      canvasHeight: 600,
      left: 120 + i * 15,
      top: 110,
      bodyWidth: 300,
      bodyHeight: 330 - i * 30,
      color: color,
    ).build(),
];

/// The match vector without the network: the histogram part only (the network
/// part needs the model).
double _histCosine(RgbaImage a, RgbaImage b) {
  Float32List h(RgbaImage x) => MugFeatures.hsvHistogram(
    MugFeatures.compositeWhite(x),
    MugFeatures.mugMask(x),
  );
  final ha = h(a), hb = h(b);
  var dot = 0.0;
  for (var i = 0; i < ha.length; i++) {
    dot += ha[i] * hb[i];
  }
  return dot;
}

/// Mean absolute difference of the two network inputs (values of about -2 to
/// 2): how far apart the pictures are after the resize to 224.
double _tensorDiff(RgbaImage a, RgbaImage b) {
  final ta = MugFeatures.tensor(MugFeatures.compositeWhite(a));
  final tb = MugFeatures.tensor(MugFeatures.compositeWhite(b));
  var sum = 0.0;
  for (var i = 0; i < ta.length; i++) {
    sum += (ta[i] - tb[i]).abs();
  }
  return sum / ta.length;
}

Float32List _vector(Interpreter interp, RgbaImage image) {
  final rgb = MugFeatures.compositeWhite(image);
  final out = Float32List(MugFeatures.clsDims);
  interp.run(MugFeatures.tensor(rgb).buffer.asUint8List(), out);
  return MugFeatures.combine(
    out,
    MugFeatures.hsvHistogram(rgb, MugFeatures.mugMask(image)),
  );
}

void main() {
  final dir =
      Platform.environment['MUKI_RECOGNITION_DIR'] ?? 'tools/recognition/out';
  final model = File('$dir/model.tflite');
  final vectors = File('$dir/catalog.vec');
  final photos = Platform.environment['MUKI_SCAN_PHOTOS'];
  const noModel =
      'No model.tflite and catalog.vec: set MUKI_RECOGNITION_DIR to the '
      'folder of tools/recognition/out, then this test runs.';

  group('the fast match picture', () {
    // Both pictures of each mug, made once for the two tests that compare them.
    late final renders = [
      for (final mug in _mugs())
        (renderMatchInput(mug), bakeStyleC(mug, seedName: 'x')),
    ];

    test('is 512 px square, with the mug where the bake puts it', () {
      for (final (fast, baked) in renders) {
        expect(fast.width, 512);
        expect(fast.height, 512);
        // The same mug box: both stand on the same foot line, centred.
        final a = alphaBox(fast)!;
        final b = alphaBox(baked)!;
        for (final (x, y) in [
          (a.$1, b.$1),
          (a.$2, b.$2),
          (a.$3, b.$3),
          (a.$4, b.$4),
        ]) {
          expect((x - y).abs(), lessThanOrEqualTo(60));
        }
        // Paper margin of about the same reach: the opaque area within 15 %.
        int solid(RgbaImage x) {
          var n = 0;
          for (var i = 3; i < x.pixels.length; i += 4) {
            if (x.pixels[i] > 200) n++;
          }
          return n;
        }

        expect(solid(fast) / solid(baked), inInclusiveRange(0.85, 1.15));
      }
    });

    test('has the colours and the look of the bake at network size', () {
      for (final (fast, baked) in renders) {
        expect(_histCosine(fast, baked), greaterThan(0.99));
        expect(_tensorDiff(fast, baked), lessThan(0.12));
      }
    });

    test('an empty cut-out fails like the bake', () {
      expect(
        () => renderMatchInput(RgbaImage.blank(64, 64)),
        throwsA(isA<NormalizeFailed>()),
      );
    });

    test('measures the score gap to the bake (needs the model; the live loop uses the bake because the gap is over 0.01)', () async {
      final interp = Interpreter.fromFile(model);
      addTearDown(interp.close);
      final index = MugIndex(VectorFile.parse(vectors.readAsBytesSync()));
      final cuts = <String, RgbaImage>{
        for (final (i, m) in _mugs().indexed) 'drawn $i': m,
      };
      if (photos != null) {
        final files =
            Directory(photos)
                .listSync()
                .whereType<File>()
                .where(
                  (f) => f.path.endsWith('.png') || f.path.endsWith('.jpg'),
                )
                .toList()
              ..sort((a, b) => a.path.compareTo(b.path));
        for (final f in files) {
          cuts[f.uri.pathSegments.last] =
              (await const FakeSubjectSegmenter().cut(f)).image;
        }
      }
      // Only real photos count: the drawn mugs match nothing, so their scores
      // (around 0.3) say nothing. Measured on 11 phone photos: worst gap
      // 0.0227, same top-1 mug and same auto-add decision on all 11. The
      // task rule was a gap of at most 0.01, so the fast render stays off.
      var worst = 0.0;
      var sameTop = 0;
      var real = 0;
      for (final e in cuts.entries) {
        final fast = index.search(_vector(interp, renderMatchInput(e.value)));
        final baked = index.search(
          _vector(interp, bakeStyleC(e.value, seedName: e.key)),
        );
        final diff = (fast.top.first.score - baked.top.first.score).abs();
        if (e.key.startsWith('drawn')) continue;
        real++;
        worst = max(worst, diff);
        if (fast.top.first.mugId == baked.top.first.mugId) sameTop++;
        // ignore: avoid_print
        print(
          'render parity ${e.key}: baked ${baked.top.first.mugId} '
          '${baked.top.first.score.toStringAsFixed(4)} auto ${baked.autoAdd}'
          ' | fast ${fast.top.first.mugId} '
          '${fast.top.first.score.toStringAsFixed(4)} auto ${fast.autoAdd}'
          ' | diff ${diff.toStringAsFixed(4)}',
        );
      }
      // ignore: avoid_print
      print(
        'render parity: worst top-1 score diff ${worst.toStringAsFixed(4)},'
        ' same top-1 mug on $sameTop of $real real photos',
      );
      expect(sameTop, real);
      expect(worst, lessThan(0.05));
    }, skip: model.existsSync() && vectors.existsSync() ? false : noModel);
  });
}
