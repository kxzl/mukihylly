import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/frame_analyzer.dart';
import 'package:mukihylly/logic/camera_frame.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';

import '../helpers/fake_segmenter.dart';
import '../helpers/generated_mug.dart';

const all = FrameRegion(0, 0, 1, 1);

/// A camera frame of a drawn mug on white (so there is detail), 640 x 600.
CameraFrame mugFrame() {
  final mug = GeneratedMug(
    canvasWidth: 640,
    canvasHeight: 600,
    left: 120,
    top: 110,
    bodyWidth: 300,
    bodyHeight: 330,
    color: const [0.8, 0.3, 0.2],
  ).build();
  final out = RgbaImage.blank(640, 600);
  for (var i = 0; i < 640 * 600; i++) {
    final a = mug.pixels[i * 4 + 3];
    for (var c = 0; c < 3; c++) {
      out.pixels[i * 4 + c] =
          (mug.pixels[i * 4 + c] * a + 255 * (255 - a)) ~/ 255;
    }
    out.pixels[i * 4 + 3] = 255;
  }
  return CameraFrame.rgba(out, atMs: 0);
}

CameraFrame plainFrame() {
  final out = RgbaImage.blank(320, 320);
  out.pixels.fillRange(0, out.pixels.length, 235);
  return CameraFrame.rgba(out, atMs: 0);
}

class RecordingMatcher implements MugMatcher {
  int calls = 0;
  Uint8List? last;

  @override
  Future<MatchResult> match(Uint8List cutout) async {
    calls++;
    last = cutout;
    return const MatchResult(
      top: [MatchCandidate('alpha', 0.97)],
      autoAdd: true,
    );
  }

  @override
  Future<void> dispose() async {}
}

/// A matcher that takes pixels: the live scan sends no PNG to it.
class PixelRecordingMatcher extends RecordingMatcher
    implements PixelMugMatcher {
  RgbaImage? lastPixels;

  @override
  Future<MatchResult> matchPixels(RgbaImage image) async {
    calls++;
    lastPixels = image;
    return const MatchResult(
      top: [MatchCandidate('alpha', 0.97)],
      autoAdd: true,
    );
  }
}

/// The cut-out of the drawn mug as the real segmenter would give it.
RgbaImage drawnCutout() => GeneratedMug(
  canvasWidth: 400,
  canvasHeight: 400,
  left: 60,
  top: 50,
  bodyWidth: 200,
  bodyHeight: 260,
).build();

void main() {
  late LiveFrameAnalyzer analyzer;
  late RecordingMatcher matcher;
  late FakeSegmenter segmenter;

  tearDown(() async {
    try {
      await analyzer.dispose();
    } on Error {
      // This test made no analyzer.
    }
  });

  LiveFrameAnalyzer make(FakeSegmenter s) {
    segmenter = s;
    matcher = RecordingMatcher();
    return analyzer = LiveFrameAnalyzer(
      segmentLive: true,
      segmenter: s,
      matcher: matcher,
    );
  }

  test(
    'a frame with a mug goes through the crop, the cut and the match',
    () async {
      make(FakeSegmenter(cutout: drawnCutout()));
      final outcome = await analyzer.analyze(mugFrame(), all);
      expect(outcome, isA<FrameMatched>());
      outcome as FrameMatched;
      expect(outcome.result.top.first.mugId, 'alpha');
      expect(outcome.cutout.width, 400);
      expect(segmenter.cuts, 1);
      expect(matcher.calls, 1);
      // The matcher got a PNG of the baked 512 picture.
      expect(matcher.last!.sublist(1, 4), 'PNG'.codeUnits);
      expect(outcome.timings.totalMs, greaterThanOrEqualTo(0));
    },
  );

  test('a matcher that takes pixels gets the 512 picture, no PNG', () async {
    final pixels = PixelRecordingMatcher();
    analyzer = LiveFrameAnalyzer(
      segmentLive: true,
      segmenter: FakeSegmenter(cutout: drawnCutout()),
      matcher: pixels,
    );
    final out = await analyzer.analyze(mugFrame(), all);
    expect(out, isA<FrameMatched>());
    expect(pixels.calls, 1);
    expect(pixels.last, isNull);
    expect(pixels.lastPixels!.width, 512);
    expect(pixels.lastPixels!.height, 512);
  });

  test('a segmenter that takes pixels gets the crop, no file', () async {
    final pixels = _PixelSegmenter(drawnCutout());
    analyzer = LiveFrameAnalyzer(
      segmentLive: true,
      segmenter: pixels,
      matcher: RecordingMatcher(),
    );
    final out = await analyzer.analyze(mugFrame(), all);
    expect(out, isA<FrameMatched>());
    expect(pixels.pixelCuts, 1);
    expect(pixels.fileCuts, 0);
    expect(pixels.lastSize, isNotNull);
  });

  group('without a cut-out', () {
    test(
      'a look is a box crop though the build cuts live, and back again',
      () async {
        final pixels = PixelRecordingMatcher();
        final seg = FakeSegmenter(cutout: drawnCutout());
        analyzer = LiveFrameAnalyzer(
          segmentLive: true,
          segmenter: seg,
          matcher: pixels,
        )..withoutCutout = true;
        expect(await analyzer.analyze(mugFrame(), all), isA<FrameMatched>());
        expect(seg.cuts, 0);
        expect(pixels.lastPixels!.pixels[3], 255);
        analyzer.withoutCutout = false;
        expect(await analyzer.analyze(mugFrame(), all), isA<FrameMatched>());
        expect(seg.cuts, 1);
      },
    );

    test('the photo is the opaque square, not a cut', () async {
      final seg = FakeSegmenter(cutout: drawnCutout());
      analyzer = LiveFrameAnalyzer(segmenter: seg, matcher: RecordingMatcher())
        ..withoutCutout = true;
      final photo = (await analyzer.cutPhoto(mugFrame(), all))!;
      expect(photo.width, photo.height);
      expect(photo.pixels[3], 255);
      expect(seg.cuts, 0);
    });

    test('a cut that never ends does not hold up the box crops', () async {
      final slow = _Gated(Completer<Cutout>());
      analyzer = LiveFrameAnalyzer(
        segmentLive: true,
        segmenter: slow,
        matcher: RecordingMatcher(),
        cutTimeout: const Duration(milliseconds: 50),
      );
      expect(await analyzer.analyze(mugFrame(), all), isA<FrameFailed>());
      expect(analyzer.readyForNext, isFalse);
      analyzer.withoutCutout = true;
      expect(analyzer.readyForNext, isTrue);
      expect(await analyzer.analyze(mugFrame(), all), isA<FrameMatched>());
    });
  });

  group('box crop (no segmenter, the default)', () {
    test('matches a 512 square box crop, the segmenter never runs', () async {
      final pixels = PixelRecordingMatcher();
      final seg = FakeSegmenter(cutout: drawnCutout());
      analyzer = LiveFrameAnalyzer(segmenter: seg, matcher: pixels);
      expect(analyzer.segmentLive, isFalse);
      final out = await analyzer.analyze(mugFrame(), all);
      expect(out, isA<FrameMatched>());
      expect(seg.cuts, 0);
      final img = pixels.lastPixels!;
      expect((img.width, img.height), (512, 512));
      expect(img.pixels[3], 255, reason: 'opaque: a box, not a cut-out');
      expect((out as FrameMatched).timings.cutMs, 0);
    });

    test('a plain frame is still empty', () async {
      analyzer = LiveFrameAnalyzer(
        segmenter: FakeSegmenter(cutout: drawnCutout()),
        matcher: RecordingMatcher(),
      );
      expect(await analyzer.analyze(plainFrame(), all), isA<FrameEmpty>());
    });

    test('squareAround keeps a square inside the frame', () {
      final r = squareAround(
        const FrameRegion(0.05, 0.2, 0.95, 0.6),
        1080,
        1920,
      );
      final w = (r.right - r.left) * 1080, h = (r.bottom - r.top) * 1920;
      expect(w, closeTo(h, 1e-6));
      expect(w, closeTo(0.9 * 1080, 1e-6));
      final edge = squareAround(
        const FrameRegion(0.0, 0.0, 1.0, 0.9),
        1080,
        1920,
      );
      expect(edge.left, greaterThanOrEqualTo(0));
      expect(edge.right, lessThanOrEqualTo(1.0 + 1e-9));
      expect((edge.right - edge.left) * 1080, closeTo(1080, 1e-6));
    });

    test('scaleSquare makes exactly side x side', () {
      final img = scaleSquare(RgbaImage.blank(300, 280), 512);
      expect((img.width, img.height), (512, 512));
    });
  });

  test('a plain frame is empty and nothing heavy runs', () async {
    make(FakeSegmenter(cutout: drawnCutout()));
    final outcome = await analyzer.analyze(plainFrame(), all);
    expect(outcome, isA<FrameEmpty>());
    expect(segmenter.cuts, 0);
    expect(matcher.calls, 0);
  });

  test('a blurred frame is blurry and nothing heavy runs', () async {
    make(FakeSegmenter(cutout: drawnCutout()));
    // A smooth ramp has contrast but no edges.
    final out = RgbaImage.blank(320, 320);
    for (var y = 0; y < 320; y++) {
      for (var x = 0; x < 320; x++) {
        final i = (y * 320 + x) * 4;
        out.pixels[i] = out.pixels[i + 1] = out.pixels[i + 2] = x * 255 ~/ 319;
        out.pixels[i + 3] = 255;
      }
    }
    final outcome = await analyzer.analyze(CameraFrame.rgba(out, atMs: 0), all);
    expect(outcome, isA<FrameBlurry>());
    expect(segmenter.cuts, 0);
  });

  test('a cut-out that is no mug is empty, not matched', () async {
    make(FakeSegmenter(cutout: RgbaImage.blank(64, 64)));
    final outcome = await analyzer.analyze(mugFrame(), all);
    expect(outcome, isA<FrameEmpty>());
    expect((outcome as FrameEmpty).why, contains('mask'));
    expect(matcher.calls, 0);
  });

  test('"no subject" from the segmenter is an empty outline', () async {
    make(FakeSegmenter.failing());
    expect(await analyzer.analyze(mugFrame(), all), isA<FrameEmpty>());
  });

  test('a phone that cannot cut out says so', () async {
    make(FakeSegmenter.unavailable());
    expect(await analyzer.analyze(mugFrame(), all), isA<FrameUnavailable>());
  });

  test('a matcher that throws is a failed frame, not a crash', () async {
    segmenter = FakeSegmenter(cutout: drawnCutout());
    analyzer = LiveFrameAnalyzer(
      segmentLive: true,
      segmenter: segmenter,
      matcher: _Throwing(),
    );
    expect(await analyzer.analyze(mugFrame(), all), isA<FrameFailed>());
  });

  test(
    'the segmenter gets a readable picture file, which is cleaned up',
    () async {
      final seen = <String>[];
      final probe = _Probe(drawnCutout(), seen);
      analyzer = LiveFrameAnalyzer(
        segmentLive: true,
        segmenter: probe,
        matcher: RecordingMatcher(),
      );
      await analyzer.analyze(mugFrame(), all);
      expect(seen.single, startsWith('BM'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(File(probe.path!).existsSync(), isFalse);
    },
  );

  test(
    'after dispose a frame is a failed one, and dispose is safe twice',
    () async {
      make(FakeSegmenter(cutout: drawnCutout()));
      await analyzer.analyze(mugFrame(), all);
      await analyzer.dispose();
      await analyzer.dispose();
      expect(await analyzer.analyze(mugFrame(), all), isA<FrameFailed>());
    },
  );

  group('the pixel worker', () {
    test(
      'a job that is running when it is stopped ends with a StateError',
      () async {
        final w = PixelWorker();
        final run = w.run(_sleepJob, 3000);
        // Let the job reach the isolate, then stop the worker.
        await Future<void>.delayed(const Duration(milliseconds: 400));
        final clock = Stopwatch()..start();
        final ended = expectLater(run, throwsStateError);
        await w.dispose();
        await ended;
        expect(clock.elapsedMilliseconds, lessThan(1500));
      },
    );

    test(
      'stopped while it is still starting: the job fails, nothing hangs',
      () async {
        final w = PixelWorker();
        final run = w.run(_sleepJob, 1);
        await w.dispose();
        await expectLater(
          run,
          throwsStateError,
        ).timeout(const Duration(seconds: 5));
      },
    );

    test('a job after dispose fails at once', () async {
      final w = PixelWorker();
      await w.dispose();
      await expectLater(w.run(_sleepJob, 1), throwsStateError);
    });

    test(
      'a job that throws comes back as an error and the worker lives',
      () async {
        final w = PixelWorker();
        addTearDown(w.dispose);
        await expectLater(w.run(_throwJob, 1), throwsStateError);
        expect(await w.run(_sleepJob, 1), 1);
      },
    );
  });

  test('own photo during a live cut waits for it instead of giving up '
      '(review of 0b4eb38)', () async {
    final gate = Completer<Cutout>();
    final slow = _Gated(gate);
    analyzer = LiveFrameAnalyzer(
      segmentLive: true,
      segmenter: slow,
      matcher: RecordingMatcher(),
    );
    final look = analyzer.analyze(mugFrame(), all);
    await slow.reached.future.timeout(const Duration(seconds: 10));
    final photo = analyzer.cutPhoto(mugFrame(), all);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(slow.cuts, 1, reason: 'waits for the live cut');
    gate.complete(Cutout(drawnCutout()));
    await look.timeout(const Duration(seconds: 10));
    expect(await photo.timeout(const Duration(seconds: 10)), isNotNull);
    expect(slow.cuts, 2);
  });

  test('dispose during a look ends the look as a failed frame', () async {
    final gate = Completer<Cutout>();
    final slow = _Gated(gate);
    analyzer = LiveFrameAnalyzer(
      segmentLive: true,
      segmenter: slow,
      matcher: RecordingMatcher(),
    );
    final look = analyzer.analyze(mugFrame(), all);
    await slow.reached.future.timeout(const Duration(seconds: 10));
    await analyzer.dispose();
    gate.complete(Cutout(drawnCutout()));
    expect(await look.timeout(const Duration(seconds: 5)), isA<FrameFailed>());
  });

  test(
    'a cut that timed out blocks the next look until it has ended',
    () async {
      final gate = Completer<Cutout>();
      final slow = _Gated(gate);
      analyzer = LiveFrameAnalyzer(
        segmentLive: true,
        segmenter: slow,
        matcher: RecordingMatcher(),
        cutTimeout: const Duration(milliseconds: 100),
      );
      final first = await analyzer.analyze(mugFrame(), all);
      expect((first as FrameFailed).why, contains('timed out'));
      final second = await analyzer.analyze(mugFrame(), all);
      expect((second as FrameFailed).why, contains('still running'));
      expect(slow.cuts, 1);
      gate.complete(Cutout(drawnCutout()));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final third = await analyzer.analyze(mugFrame(), all);
      expect(slow.cuts, 2);
      expect(
        third,
        isNot(
          isA<FrameFailed>().having(
            (f) => f.why,
            'why',
            contains('still running'),
          ),
        ),
      );
    },
  );

  group('encodeBmp', () {
    test('is a top-down 24-bit BMP with BGR pixels and padded rows', () {
      // 5 wide: a row is 15 bytes, padded to 16.
      final image = RgbaImage.blank(5, 2);
      void set(int x, int y, int r, int g, int b) {
        final o = (y * 5 + x) * 4;
        image.pixels[o] = r;
        image.pixels[o + 1] = g;
        image.pixels[o + 2] = b;
        image.pixels[o + 3] = 255;
      }

      for (var y = 0; y < 2; y++) {
        for (var x = 0; x < 5; x++) {
          set(x, y, 0, 0, 0);
        }
      }
      set(0, 0, 255, 10, 20);
      set(4, 0, 1, 2, 3);
      set(0, 1, 7, 8, 9);
      final bmp = encodeBmp(image);
      final d = ByteData.sublistView(bmp);
      expect(String.fromCharCodes(bmp.sublist(0, 2)), 'BM');
      expect(d.getUint32(2, Endian.little), 54 + 16 * 2);
      expect(d.getUint32(10, Endian.little), 54);
      expect(d.getInt32(18, Endian.little), 5);
      expect(d.getInt32(22, Endian.little), -2, reason: 'rows run top down');
      expect(d.getUint16(28, Endian.little), 24);
      expect(bmp.length, 54 + 16 * 2);
      // Row 0, pixel 0: blue, green, red.
      expect(bmp.sublist(54, 57), [20, 10, 255]);
      // Row 0, pixel 4.
      expect(bmp.sublist(54 + 12, 54 + 15), [3, 2, 1]);
      // Row 1 starts after the padded row.
      expect(bmp.sublist(54 + 16, 54 + 19), [9, 8, 7]);
    });
  });
}

int _sleepJob(int ms) {
  sleep(Duration(milliseconds: ms));
  return ms;
}

int _throwJob(int _) => throw ArgumentError('bad job');

/// A segmenter whose cut waits for the test.
class _Gated implements SubjectSegmenter {
  _Gated(this.gate);

  final Completer<Cutout> gate;
  final Completer<void> reached = Completer<void>();
  int cuts = 0;

  @override
  Future<void> warmUp() async {}

  @override
  Future<void> release() async {}

  @override
  Future<Cutout> cut(File photo) {
    cuts++;
    if (!reached.isCompleted) reached.complete();
    return gate.future;
  }
}

class _Throwing implements MugMatcher {
  @override
  Future<MatchResult> match(Uint8List cutout) =>
      Future.error(const MatcherException('boom'));

  @override
  Future<void> dispose() async {}
}

/// A segmenter that records the first bytes of the file it is given.
class _Probe implements SubjectSegmenter {
  _Probe(this.image, this.seen);

  final RgbaImage image;
  final List<String> seen;
  String? path;

  @override
  Future<void> warmUp() async {}

  @override
  Future<void> release() async {}

  @override
  Future<Cutout> cut(File photo) async {
    path = photo.path;
    seen.add(String.fromCharCodes(photo.readAsBytesSync().sublist(0, 2)));
    return Cutout(image);
  }
}

class _PixelSegmenter implements PixelSegmenter {
  _PixelSegmenter(this.cutout);

  final RgbaImage cutout;
  int pixelCuts = 0;
  int fileCuts = 0;
  (int, int)? lastSize;

  @override
  Future<void> warmUp() async {}

  @override
  Future<void> release() async {}

  @override
  Future<Cutout> cut(File photo) async {
    fileCuts++;
    return Cutout(cutout);
  }

  @override
  Future<Cutout> cutPixels(RgbaImage image) async {
    pixelCuts++;
    lastSize = (image.width, image.height);
    return Cutout(cutout);
  }
}
