import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../logic/camera_frame.dart';
import '../logic/frame_gate.dart';
import '../logic/mask_check.dart';
import '../logic/match_render.dart';
import '../logic/mug_features.dart';
import '../logic/mug_matcher.dart';
import '../logic/png_encoder.dart';
import '../logic/rgba_image.dart';
import '../logic/subject_segmenter.dart';
import 'photo_pipeline.dart' show bakeOrNormalize;

/// How long each step of one analysed frame took, in milliseconds. For the
/// phone readout and the logs; nothing decides on them.
class FrameTimings {
  const FrameTimings({
    this.cropMs = 0,
    this.cutMs = 0,
    this.renderMs = 0,
    this.matchMs = 0,
  });

  /// Crop, contrast and sharpness gates (a background isolate).
  final int cropMs;

  /// The subject segmenter.
  final int cutMs;

  /// The match input (mask check, render, PNG).
  final int renderMs;

  /// The matcher.
  final int matchMs;

  int get totalMs => cropMs + cutMs + renderMs + matchMs;

  @override
  String toString() =>
      'crop $cropMs, cut $cutMs, render $renderMs, match $matchMs ms';
}

/// What one analysed frame came to.
sealed class FrameOutcome {
  const FrameOutcome(this.timings);

  final FrameTimings timings;
}

/// Too blurry to look at (a cheap gate; no ML ran).
class FrameBlurry extends FrameOutcome {
  const FrameBlurry(super.timings, [this.sharpness]);

  /// The score that was too low ([ScanGates.minSharpness]), for the readout.
  final double? sharpness;
}

/// No mug in the outline: flat picture, no subject, or a mask that is not one
/// mug-sized piece. [why] is for the readout.
class FrameEmpty extends FrameOutcome {
  const FrameEmpty(super.timings, this.why);

  final String why;
}

/// A mug was found and matched. [cutout] is its cut-out from this frame (the
/// user's own picture, to be baked after an add); [result] is the matcher's
/// answer.
class FrameMatched extends FrameOutcome {
  const FrameMatched(
    super.timings,
    this.result,
    this.cutout, {
    this.frame,
    this.region,
  });

  final MatchResult result;
  final RgbaImage cutout;

  /// The frame and the region it was cut from, so the photo can be cut again
  /// at the frame's full resolution ([FrameAnalyzer.cutPhoto]). Null from a
  /// test.
  final CameraFrame? frame;
  final FrameRegion? region;
}

/// This phone cannot cut a subject out: the live scan cannot work.
class FrameUnavailable extends FrameOutcome {
  const FrameUnavailable(super.timings, {this.downloading = false});

  /// Only for now: the model is still on its way ([SegmenterDownloading]).
  final bool downloading;
}

/// The matcher or the cut-out failed on this frame; the next frame may work.
class FrameFailed extends FrameOutcome {
  const FrameFailed(super.timings, this.why);

  final String why;
}

/// Looks at one camera frame for the live scan: crop to the outline, check
/// it is not empty or blurry, cut the mug out, make the match input, match.
/// The screen calls it for one frame at a time and drops the frames that come
/// meanwhile; tests give a fake.
abstract interface class FrameAnalyzer {
  /// Analyses [frame] inside [region] (the outline, padded). Never throws.
  /// May be called again while a look is still being matched, once
  /// [readyForNext] says so.
  Future<FrameOutcome> analyze(CameraFrame frame, FrameRegion region);

  /// True when a new look may start: the crop and the cut of the last one
  /// are done (its match may still run).
  bool get readyForNext;

  /// The mug in [region] of [frame], cut out at the frame's full resolution
  /// (up to the segmenter's own limit), for the photo that is kept. The live
  /// look cuts a smaller crop to be quick. Null when it cannot (the caller
  /// then keeps the live cut-out). Never throws.
  Future<RgbaImage?> cutPhoto(CameraFrame frame, FrameRegion region);

  /// True while this phone has no cut-out to use: every look is then a box
  /// crop, and [cutPhoto] gives the square under the outline, opaque. The
  /// screen turns it on and, when the cut-out arrives after all, off again.
  bool get withoutCutout;
  set withoutCutout(bool value);

  /// Frees what the analyzer holds (its background isolate). Safe twice.
  Future<void> dispose();
}

/// What the pixel worker returns for the crop step.
class _CropResult {
  const _CropResult(this.image, this.stats, this.bmp);

  final RgbaImage image;
  final CropStats stats;

  /// The crop as a BMP for the segmenter; null when a gate said stop.
  final Uint8List? bmp;
}

/// Whether the live look cuts the mug out with the segmenter (ML Kit) before
/// matching. The release build turns it on (`--dart-define=MUKI_LIVE_SEG=true`,
/// `tools/release/build_aab.sh`). Without it the look matches a square box crop
/// inside the outline, about 300 ms faster (top-1 on real photos, benchmark
/// 2026-12-19: 59/49 clean/degraded, against 67/46 cut out). The user's own photo is always cut
/// out with the segmenter.
const bool kLiveSegmentation = bool.fromEnvironment('MUKI_LIVE_SEG');

/// [image] scaled (nearest) to exactly [side] x [side].
RgbaImage scaleSquare(RgbaImage image, int side) {
  if (image.width == side && image.height == side) return image;
  final out = Uint8List(side * side * 4);
  final src = image.pixels;
  for (var y = 0; y < side; y++) {
    final sy = (y + 0.5) * image.height ~/ side;
    for (var x = 0; x < side; x++) {
      final sx = (x + 0.5) * image.width ~/ side;
      final i = (sy * image.width + sx) * 4;
      final o = (y * side + x) * 4;
      out[o] = src[i];
      out[o + 1] = src[i + 1];
      out[o + 2] = src[i + 2];
      out[o + 3] = 255;
    }
  }
  return RgbaImage(side, side, out);
}

/// The box crop of a live look, run in the worker: the square around the
/// outline at the match size, and its gate values.
_CropResult _boxJob(_CropJob job) {
  final square = squareAround(job.region, job.frame.width, job.frame.height);
  final image = scaleSquare(
    job.frame.crop(square, maxSide: MugFeatures.size),
    MugFeatures.size,
  );
  return _CropResult(image, cropStats(image), null);
}

class _CropJob {
  const _CropJob(this.frame, this.region, this.side, {this.bmp = true});

  final CameraFrame frame;
  final FrameRegion region;
  final int side;

  /// False when the segmenter takes pixels: no BMP is made.
  final bool bmp;
}

/// The pixel loops of the crop step, run in the worker.
_CropResult _cropJob(_CropJob job) {
  final image = job.frame.crop(job.region, maxSide: job.side);
  final stats = cropStats(image);
  return _CropResult(
    image,
    stats,
    stats.empty || stats.blurry || !job.bmp ? null : encodeBmp(image),
  );
}

/// The crop for [LiveFrameAnalyzer.cutPhoto], as a BMP, run in the worker.
Uint8List _photoCropJob(_CropJob job) =>
    encodeBmp(job.frame.crop(job.region, maxSide: job.side));

/// [LiveFrameAnalyzer.cutPhoto] without a cut-out, run in the worker.
RgbaImage _photoSquareJob(_CropJob job) => job.frame.crop(
  squareAround(job.region, job.frame.width, job.frame.height),
  maxSide: job.side,
);

/// What the render job gets: the cut-out, and whether to make the fast match
/// picture ([renderMatchInput]) instead of the style C bake.
class _RenderJob {
  const _RenderJob(this.cutout, this.fast, this.pixels);

  final RgbaImage cutout;
  final bool fast;

  /// True to hand back the fast picture as pixels, not PNG.
  final bool pixels;
}

/// The mask check, the match picture and its PNG, run in the worker: a
/// [MaskVerdict] or a String (why there is no cut-out picture) when the mug is
/// no good, else the PNG bytes. The bake is the one the photo flow makes
/// ([bakeOrNormalize]), with a fixed seed, so frames compare with each other.
Object _renderJob(_RenderJob job) {
  final verdict = checkMask(job.cutout);
  if (verdict != MaskVerdict.ok) return verdict;
  if (job.fast) {
    final picture = renderMatchInput(job.cutout);
    return job.pixels ? picture : encodePng(picture);
  }
  final picture = bakeOrNormalize(job.cutout, 'scan-live');
  return picture.cutout ? picture.png : 'print card: ${picture.why}';
}

/// The real analyzer. The pixel loops run in one long-lived background isolate
/// (a new isolate per frame would pay its start-up, and in a debug build its
/// compile time, on every look); the segmenter and the matcher are the ones
/// the manual scan uses.
class LiveFrameAnalyzer implements FrameAnalyzer {
  LiveFrameAnalyzer({
    required this.segmenter,
    required this.matcher,
    this.cropSide = 640,
    this.fastRender = true,
    this.cutTimeout = const Duration(seconds: 8),
    this.segmentLive = kLiveSegmentation,
    Directory? temp,
  }) : _temp = temp ?? Directory.systemTemp;

  final SubjectSegmenter segmenter;
  final MugMatcher matcher;

  /// The longest side of the crop that goes to the segmenter.
  final int cropSide;

  /// True (the default) to match on the fast picture ([renderMatchInput])
  /// instead of the style C bake. Its scores are up to 0.02 lower than the
  /// bake's on real photos, with the same top-1 mug and the same auto-add
  /// decision on all of them (`test/logic/match_render_test.dart`). That is
  /// enough for a question the user answers ("Is this the right mug?"); an
  /// automatic add re-matches on the bake first (the scan screen does it).
  final bool fastRender;

  final Duration cutTimeout;

  /// See [kLiveSegmentation]. False: the look matches a box crop.
  final bool segmentLive;

  @override
  bool withoutCutout = false;

  final Directory _temp;
  PixelWorker? _worker;
  bool _disposed = false;

  /// The cut that runs now, if any. A cut that timed out is not cancelled in
  /// the segmenter, so no new look starts until it has really ended.
  Future<void>? _cutRunning;

  /// True from the start of a look until its cut is done.
  bool _cropping = false;

  @override
  bool get readyForNext => !_cropping && !_cutBlocks;

  /// A cut that never ended holds up the next cut, but no box crop.
  bool get _cutBlocks => _cutRunning != null && !withoutCutout;

  @override
  Future<FrameOutcome> analyze(CameraFrame frame, FrameRegion region) async {
    if (_disposed) return const FrameFailed(FrameTimings(), 'disposed');
    if (_cutBlocks || _cropping) {
      return const FrameFailed(FrameTimings(), 'the last cut is still running');
    }
    final worker = _worker ??= PixelWorker();
    final watch = Stopwatch()..start();
    var crop = 0, cut = 0, render = 0;
    FrameTimings timings() =>
        FrameTimings(cropMs: crop, cutMs: cut, renderMs: render);
    _cropping = true;
    if (!segmentLive || withoutCutout) {
      try {
        final box = await worker.run(
          _boxJob,
          _CropJob(frame, region, MugFeatures.size),
        );
        crop = watch.elapsedMilliseconds;
        _cropping = false;
        if (box.stats.empty) return FrameEmpty(timings(), 'flat');
        if (box.stats.blurry) {
          return FrameBlurry(timings(), box.stats.sharpness);
        }
        watch.reset();
        final m = matcher;
        final result = m is PixelMugMatcher
            ? await m.matchPixels(box.image)
            : await matcher.match(encodePng(box.image));
        return FrameMatched(
          FrameTimings(cropMs: crop, matchMs: watch.elapsedMilliseconds),
          result,
          box.image,
          frame: frame,
          region: region,
        );
      } catch (e) {
        return FrameFailed(timings(), '$e');
      } finally {
        _cropping = false;
      }
    }
    try {
      final cropped = await worker.run(
        _cropJob,
        _CropJob(frame, region, cropSide, bmp: segmenter is! PixelSegmenter),
      );
      crop = watch.elapsedMilliseconds;
      if (cropped.stats.empty) return FrameEmpty(timings(), 'flat');
      if (cropped.stats.blurry) {
        return FrameBlurry(timings(), cropped.stats.sharpness);
      }

      watch.reset();
      final Cutout cutout;
      Future<Cutout> track(Future<Cutout> job) {
        final ended = job.then<void>((_) {}, onError: (Object _) {});
        _cutRunning = ended;
        unawaited(
          ended.whenComplete(() {
            if (identical(_cutRunning, ended)) _cutRunning = null;
          }),
        );
        return job.timeout(cutTimeout);
      }

      final s = segmenter;
      if (s is PixelSegmenter) {
        cutout = await track(s.cutPixels(cropped.image));
      } else {
        final dir = await _temp.createTemp('scan-frame');
        try {
          final file = File('${dir.path}/frame.bmp');
          // Not flushed to flash: a closed file is readable, and it is
          // deleted a moment later.
          await file.writeAsBytes(cropped.bmp!);
          cutout = await track(segmenter.cut(file));
        } finally {
          unawaited(
            dir.delete(recursive: true).then<void>((_) {}, onError: (_) {}),
          );
        }
      }
      cut = watch.elapsedMilliseconds;
      _cropping = false;

      watch.reset();
      final cutImage = cutout.image;
      final rendered = await worker.run(
        _renderJob,
        _RenderJob(cutImage, fastRender, matcher is PixelMugMatcher),
      );
      render = watch.elapsedMilliseconds;
      if (rendered is MaskVerdict) {
        return FrameEmpty(timings(), 'mask ${rendered.name}');
      }
      if (rendered is String) return FrameEmpty(timings(), rendered);

      watch.reset();
      final m = matcher;
      final result = rendered is RgbaImage && m is PixelMugMatcher
          ? await m.matchPixels(rendered)
          : await matcher.match(rendered as Uint8List);
      return FrameMatched(
        FrameTimings(
          cropMs: crop,
          cutMs: cut,
          renderMs: render,
          matchMs: watch.elapsedMilliseconds,
        ),
        result,
        cutImage,
        frame: frame,
        region: region,
      );
    } on SegmenterUnavailable catch (e) {
      return FrameUnavailable(
        timings(),
        downloading: e is SegmenterDownloading,
      );
    } on CutoutFailed catch (e) {
      return FrameEmpty(timings(), 'no subject: ${e.reason}');
    } on TimeoutException {
      return FrameFailed(timings(), 'cut timed out');
    } catch (e) {
      return FrameFailed(timings(), '$e');
    } finally {
      _cropping = false;
    }
  }

  /// The longest side of the crop [cutPhoto] makes. The segmenter scales its
  /// input to at most 1024 anyway; a 1080p frame's outline area is smaller.
  static const int photoSide = 1024;

  @override
  Future<RgbaImage?> cutPhoto(CameraFrame frame, FrameRegion region) async {
    if (withoutCutout) {
      if (_disposed) return null;
      try {
        return await (_worker ??= PixelWorker()).run(
          _photoSquareJob,
          _CropJob(frame, region, photoSide),
        );
      } catch (_) {
        return null;
      }
    }
    // A live look's cut still running is waited for, not a reason to give
    // up: the user asked for their own photo.
    while (_cutRunning != null && !_disposed) {
      await _cutRunning;
    }
    if (_disposed) return null;
    final worker = _worker ??= PixelWorker();
    try {
      final bmp = await worker.run(
        _photoCropJob,
        _CropJob(frame, region, photoSide),
      );
      final dir = await _temp.createTemp('scan-photo');
      try {
        final file = File('${dir.path}/frame.bmp');
        await file.writeAsBytes(bmp);
        final job = segmenter.cut(file);
        final ended = job.then<void>((_) {}, onError: (Object _) {});
        _cutRunning = ended;
        unawaited(
          ended.whenComplete(() {
            if (identical(_cutRunning, ended)) _cutRunning = null;
          }),
        );
        final cut = await job.timeout(cutTimeout);
        final verdict = await worker.run(checkMask, cut.image);
        return verdict == MaskVerdict.ok ? cut.image : null;
      } finally {
        unawaited(
          dir.delete(recursive: true).then<void>((_) {}, onError: (_) {}),
        );
      }
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    final w = _worker;
    _worker = null;
    await w?.dispose();
  }
}

/// One long-lived isolate that runs top-level functions on request, one after
/// another. A job that throws comes back as an error, not a dead worker.
class PixelWorker {
  PixelWorker();

  Future<SendPort>? _port;
  Isolate? _isolate;
  ReceivePort? _ready;
  final ReceivePort _exit = ReceivePort();
  final Set<Completer<Object?>> _pending = {};
  bool _gone = false;

  Future<SendPort> _start() async {
    final ready = _ready = ReceivePort();
    final isolate = await Isolate.spawn(
      _workerMain,
      ready.sendPort,
      debugName: 'scan-pixels',
      onExit: _exit.sendPort,
    );
    if (_gone) {
      // Stopped while it was starting: do not leave it running.
      isolate.kill(priority: Isolate.immediate);
      throw StateError('The pixel worker is stopped.');
    }
    _isolate = isolate;
    final SendPort port;
    try {
      port = await ready.first as SendPort;
    } on StateError {
      // The port was closed by [dispose].
      throw StateError('The pixel worker is stopped.');
    }
    ready.close();
    return port;
  }

  /// Runs [job] on [arg] in the worker and returns its result. Throws what
  /// the job threw, or a [StateError] when the worker is, or gets, stopped.
  Future<R> run<A, R>(R Function(A) job, A arg) async {
    if (_gone) throw StateError('The pixel worker is stopped.');
    final port = await (_port ??= _start());
    if (_gone) throw StateError('The pixel worker is stopped.');
    final reply = ReceivePort();
    final done = Completer<Object?>();
    _pending.add(done);
    reply.listen((Object? m) {
      if (!done.isCompleted) done.complete(m);
      reply.close();
    });
    port.send((job, arg, reply.sendPort));
    final Object? answer;
    try {
      answer = await done.future;
    } finally {
      _pending.remove(done);
      reply.close();
    }
    if (answer is _Failure) throw StateError(answer.message);
    return answer as R;
  }

  /// Stops the isolate; every job still waiting ends with a [StateError].
  Future<void> dispose() async {
    if (_gone) return;
    _gone = true;
    _isolate?.kill(priority: Isolate.immediate);
    _ready?.close();
    _exit.close();
    for (final p in _pending.toList()) {
      if (!p.isCompleted) {
        p.completeError(StateError('The pixel worker is stopped.'));
      }
    }
    _pending.clear();
  }
}

class _Failure {
  const _Failure(this.message);

  final String message;
}

void _workerMain(SendPort ready) {
  final inbox = ReceivePort();
  ready.send(inbox.sendPort);
  inbox.listen((Object? m) {
    final (job, arg, reply) = m as (Function, Object?, SendPort);
    Object? answer;
    try {
      answer = Function.apply(job, [arg]);
    } catch (e) {
      answer = _Failure('$e');
    }
    reply.send(answer);
  });
}

/// [image] as an uncompressed 24-bit BMP: the segmenter's input costs no
/// compression time. Alpha is dropped (a camera crop is opaque).
Uint8List encodeBmp(RgbaImage image) {
  final w = image.width;
  final h = image.height;
  final row = (w * 3 + 3) & ~3;
  final size = 54 + row * h;
  final out = Uint8List(size);
  final d = ByteData.view(out.buffer);
  out[0] = 0x42;
  out[1] = 0x4D;
  d.setUint32(2, size, Endian.little);
  d.setUint32(10, 54, Endian.little);
  d.setUint32(14, 40, Endian.little);
  d.setInt32(18, w, Endian.little);
  // A negative height: rows run top down.
  d.setInt32(22, -h, Endian.little);
  d.setUint16(26, 1, Endian.little);
  d.setUint16(28, 24, Endian.little);
  d.setUint32(34, row * h, Endian.little);
  final px = image.pixels;
  for (var y = 0; y < h; y++) {
    var o = 54 + y * row;
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      out[o++] = px[i + 2];
      out[o++] = px[i + 1];
      out[o++] = px[i];
    }
  }
  return out;
}
