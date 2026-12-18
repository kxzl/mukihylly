import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../logic/camera_frame.dart';
import '../logic/frame_gate.dart';
import '../logic/mask_check.dart';
import '../logic/match_render.dart';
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
  const FrameBlurry(super.timings);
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
  const FrameMatched(super.timings, this.result, this.cutout);

  final MatchResult result;
  final RgbaImage cutout;
}

/// This phone cannot cut a subject out: the live scan cannot work.
class FrameUnavailable extends FrameOutcome {
  const FrameUnavailable(super.timings);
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
  Future<FrameOutcome> analyze(CameraFrame frame, FrameRegion region);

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

class _CropJob {
  const _CropJob(this.frame, this.region, this.side);

  final CameraFrame frame;
  final FrameRegion region;
  final int side;
}

/// The pixel loops of the crop step, run in the worker.
_CropResult _cropJob(_CropJob job) {
  final image = job.frame.crop(job.region, maxSide: job.side);
  final stats = cropStats(image);
  return _CropResult(
    image,
    stats,
    stats.empty || stats.blurry ? null : _bmp(image),
  );
}

/// What the render job gets: the cut-out, and whether to make the fast match
/// picture ([renderMatchInput]) instead of the style C bake.
class _RenderJob {
  const _RenderJob(this.cutout, this.fast);

  final RgbaImage cutout;
  final bool fast;
}

/// The mask check, the match picture and its PNG, run in the worker: a
/// [MaskVerdict] or a String (why there is no cut-out picture) when the mug is
/// no good, else the PNG bytes. The bake is the one the photo flow makes
/// ([bakeOrNormalize]), with a fixed seed, so frames compare with each other.
Object _renderJob(_RenderJob job) {
  final verdict = checkMask(job.cutout);
  if (verdict != MaskVerdict.ok) return verdict;
  if (job.fast) return encodePng(renderMatchInput(job.cutout));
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
    this.fastRender = false,
    this.cutTimeout = const Duration(seconds: 8),
    Directory? temp,
  }) : _temp = temp ?? Directory.systemTemp;

  final SubjectSegmenter segmenter;
  final MugMatcher matcher;

  /// The longest side of the crop that goes to the segmenter.
  final int cropSide;

  /// True to match on the fast picture ([renderMatchInput]) instead of the
  /// style C bake. Off: its scores differ from the bake's by up to 0.02 on real
  /// photos (`test/logic/match_render_test.dart`), more than the 0.01 allowed.
  final bool fastRender;

  final Duration cutTimeout;
  final Directory _temp;
  PixelWorker? _worker;
  bool _disposed = false;

  @override
  Future<FrameOutcome> analyze(CameraFrame frame, FrameRegion region) async {
    if (_disposed) return const FrameFailed(FrameTimings(), 'disposed');
    final worker = _worker ??= PixelWorker();
    final watch = Stopwatch()..start();
    var crop = 0, cut = 0, render = 0;
    FrameTimings timings() =>
        FrameTimings(cropMs: crop, cutMs: cut, renderMs: render);
    try {
      final cropped = await worker.run(
        _cropJob,
        _CropJob(frame, region, cropSide),
      );
      crop = watch.elapsedMilliseconds;
      if (cropped.stats.empty) return FrameEmpty(timings(), 'flat');
      if (cropped.stats.blurry) return FrameBlurry(timings());

      watch.reset();
      final Cutout cutout;
      final dir = await _temp.createTemp('scan-frame');
      try {
        final file = File('${dir.path}/frame.bmp');
        await file.writeAsBytes(cropped.bmp!, flush: true);
        cutout = await segmenter.cut(file).timeout(cutTimeout);
      } finally {
        unawaited(
          dir.delete(recursive: true).then<void>((_) {}, onError: (_) {}),
        );
      }
      cut = watch.elapsedMilliseconds;

      watch.reset();
      final cutImage = cutout.image;
      final rendered = await worker.run(
        _renderJob,
        _RenderJob(cutImage, fastRender),
      );
      render = watch.elapsedMilliseconds;
      if (rendered is MaskVerdict) {
        return FrameEmpty(timings(), 'mask ${rendered.name}');
      }
      if (rendered is String) return FrameEmpty(timings(), rendered);

      watch.reset();
      final result = await matcher.match(rendered as Uint8List);
      return FrameMatched(
        FrameTimings(
          cropMs: crop,
          cutMs: cut,
          renderMs: render,
          matchMs: watch.elapsedMilliseconds,
        ),
        result,
        cutImage,
      );
    } on SegmenterUnavailable {
      return FrameUnavailable(timings());
    } on CutoutFailed catch (e) {
      return FrameEmpty(timings(), 'no subject: ${e.reason}');
    } on TimeoutException {
      return FrameFailed(timings(), 'cut timed out');
    } catch (e) {
      return FrameFailed(timings(), '$e');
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
  final ReceivePort _exit = ReceivePort();
  bool _gone = false;

  Future<SendPort> _start() async {
    final ready = ReceivePort();
    _isolate = await Isolate.spawn(
      _workerMain,
      ready.sendPort,
      debugName: 'scan-pixels',
      onExit: _exit.sendPort,
    );
    final port = await ready.first as SendPort;
    ready.close();
    return port;
  }

  /// Runs [job] on [arg] in the worker and returns its result. Throws what
  /// the job threw, or a [StateError] when the worker is gone.
  Future<R> run<A, R>(R Function(A) job, A arg) async {
    if (_gone) throw StateError('The pixel worker is stopped.');
    final port = await (_port ??= _start());
    final reply = ReceivePort();
    port.send((job, arg, reply.sendPort));
    final Object? answer = await reply.first;
    reply.close();
    if (answer is _Failure) throw StateError(answer.message);
    return answer as R;
  }

  Future<void> dispose() async {
    _gone = true;
    _isolate?.kill(priority: Isolate.immediate);
    _exit.close();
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
Uint8List _bmp(RgbaImage image) {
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
