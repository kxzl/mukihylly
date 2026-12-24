import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../logic/camera_frame.dart';
import '../logic/cutout_bake.dart';
import '../logic/mask_check.dart';
import '../logic/mug_features.dart';
import '../logic/normalize_photo.dart';
import '../logic/png_encoder.dart';
import '../logic/rgba_image.dart';
import '../logic/subject_segmenter.dart';
import 'capture_diagnostics.dart';
import 'photo_decode.dart';

/// What came of turning a camera photo into a standard mug picture.
sealed class PhotoResult {
  const PhotoResult();
}

/// The cutout worked and passed the mask check: [png] is the picture to keep.
/// With [cutout] it is the style C paper cut-out (the mug with its paper
/// margin, pencil edge and flat shadow, drawn bare); without, the normalized
/// print-card picture (transparent background, soft shadow baked in), which is
/// the fallback when the cut-out could not be baked.
class PhotoReady extends PhotoResult {
  const PhotoReady(this.png, {this.cutout = false});

  final Uint8List png;
  final bool cutout;
}

/// The cutout ran, but the mask is not one solid mug ([verdict]). The user
/// retakes the photo or uses it as it is.
class PhotoRefused extends PhotoResult {
  const PhotoRefused(this.verdict);

  final MaskVerdict verdict;
}

/// The cutout took longer than the limit (see [PhotoPipeline.cutTimeout]):
/// most likely the model is still downloading. The user retakes, waits for a
/// better connection, or uses the photo as it is.
class PhotoTimedOut extends PhotoResult {
  const PhotoTimedOut();
}

/// This phone cannot cut out a subject (see [SegmenterUnavailable]).
class PhotoUnavailable extends PhotoResult {
  const PhotoUnavailable({this.downloading = false});

  /// Only for now: the model is still on its way ([SegmenterDownloading]).
  final bool downloading;
}

/// The cutout failed on this photo (see [CutoutFailed]).
class PhotoFailed extends PhotoResult {
  const PhotoFailed();
}

/// The picture [bakeOrNormalize] made: PNG bytes, and whether it is the paper
/// cut-out. A print card says in [why] why there is no cut-out.
class StandardPicture {
  const StandardPicture(this.png, this.cutout, {this.why});

  final Uint8List png;
  final bool cutout;

  /// Null for a cut-out; else the verdict of the mask rules or the error of the
  /// bake, for the phone readout.
  final String? why;
}

/// The style C paper cut-out of [image] as PNG, when its mask passes the
/// cut-out rules ([checkCutoutMask]) and the bake works; else the normalized
/// print-card canvas, with the reason in [StandardPicture.why]. [bake] is the
/// baker (a seam for tests). Synchronous: runs in an isolate. Throws
/// [NormalizeFailed] only when even the print card cannot be made.
StandardPicture bakeOrNormalize(
  RgbaImage image,
  String seedName, {
  RgbaImage Function(RgbaImage image, String seedName) bake = _bake,
}) {
  String why;
  final verdict = checkCutoutMask(image);
  if (verdict == CutoutVerdict.ok) {
    try {
      return StandardPicture(encodePng(bake(image, seedName)), true);
    } catch (e) {
      // Any trouble in the bake: keep the print card, and say what it was.
      why = 'bake failed: $e';
    }
  } else {
    why = 'mask: ${verdict.name}';
  }
  return StandardPicture(encodePng(normalizeToCanvas(image)), false, why: why);
}

RgbaImage _bake(RgbaImage image, String seedName) =>
    bakeStyleC(image, seedName: seedName);

// ---------------------------------------------------------------- the isolate

/// What the bake isolate gets.
class _BakeJob {
  const _BakeJob(this.reply, this.image, this.seedName);

  final SendPort reply;
  final RgbaImage image;
  final String seedName;
}

/// The bake isolate failed with [message].
class _BakeError {
  const _BakeError(this.message, {this.normalize = false});

  final String message;

  /// The print card could not be made either (nothing opaque).
  final bool normalize;
}

/// The bake isolate was killed ([PhotoPipeline.cancelBake]).
class _BakeCancelled {
  const _BakeCancelled();
}

/// The mask check and the bake, in the isolate. Answers a [MaskVerdict], a
/// [StandardPicture] or a [_BakeError], never throws.
void _bakeMain(_BakeJob job) {
  Object answer;
  try {
    final verdict = checkMask(job.image);
    answer = verdict != MaskVerdict.ok
        ? verdict
        : bakeOrNormalize(job.image, job.seedName);
  } on NormalizeFailed {
    answer = const _BakeError('normalize failed', normalize: true);
  } catch (e) {
    answer = _BakeError('$e');
  }
  Isolate.exit(job.reply, answer);
}

/// Runs the bakes. One at a time: a bake for another photo waits for the one
/// before it (two bakes would double the memory peak on a small phone), and
/// [cancel] kills the running isolate and drops the waiting ones. A bake costs
/// well under a second on a phone, so the wait is short.
abstract final class _Bakes {
  /// True while a bake holds the turn; [_waiting] are the callers in line.
  static bool _busy = false;
  static final List<Completer<void>> _waiting = [];
  static Isolate? _current;
  static int _epoch = 0;
  static int running = 0;
  static int peak = 0;

  static void cancel() {
    _epoch++;
    _current?.kill(priority: Isolate.immediate);
  }

  static int get epoch => _epoch;

  static Future<Object> run(RgbaImage image, String seedName, int epoch) async {
    if (_busy) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    _busy = true;
    try {
      if (epoch != _epoch) return const _BakeCancelled();
      running++;
      peak = running > peak ? running : peak;
      try {
        return await _spawn(image, seedName, epoch);
      } finally {
        running--;
      }
    } finally {
      // The turn goes to the next in line, or is free.
      if (_waiting.isEmpty) {
        _busy = false;
      } else {
        _waiting.removeAt(0).complete();
      }
    }
  }

  static Future<Object> _spawn(
    RgbaImage image,
    String seedName,
    int epoch,
  ) async {
    final reply = ReceivePort();
    final exit = ReceivePort();
    final error = ReceivePort();
    final answer = Completer<Object>();
    void settle(Object value) {
      if (!answer.isCompleted) answer.complete(value);
    }

    reply.listen((Object? m) => settle(m ?? const _BakeCancelled()));
    // A kill ends the isolate without an answer; let a sent answer arrive first.
    exit.listen((_) => Future<void>(() => settle(const _BakeCancelled())));
    error.listen((e) => settle(_BakeError('$e')));
    try {
      final isolate = await Isolate.spawn(
        _bakeMain,
        _BakeJob(reply.sendPort, image, seedName),
        onExit: exit.sendPort,
        onError: error.sendPort,
        errorsAreFatal: true,
      );
      _current = isolate;
      if (epoch != _epoch) isolate.kill(priority: Isolate.immediate);
      return await answer.future;
    } catch (e) {
      return _BakeError('$e');
    } finally {
      _current = null;
      reply.close();
      exit.close();
      error.close();
    }
  }
}

/// Cutout, mask check, style C bake (or the normalized print-card canvas as its
/// fallback) in one go, and the "as it is" fallback. Every pixel loop runs in a
/// background isolate; the file reading and image decoding are async work on
/// the engine's threads. It never throws for a segmenter problem: those come
/// back as a [PhotoResult].
class PhotoPipeline {
  const PhotoPipeline(
    this.segmenter, {
    this.cutTimeout = defaultCutTimeout,
    this.diagnostics,
  });

  final SubjectSegmenter segmenter;

  /// How long the cutout may take before the user is offered the photo as it
  /// is. The first cutout on a phone may wait for Google Play services to
  /// download the model; without this limit a stalled download would leave
  /// "Making your picture" on screen for good.
  final Duration cutTimeout;

  /// Gets the timings and the outcome (a phone test build only; else null).
  final CaptureDiagnostics? diagnostics;

  static const Duration defaultCutTimeout = Duration(seconds: 45);

  /// Cuts the mug out of [photo], checks the mask and bakes the paper cut-out
  /// (style C). [seedName] (the mug id) seeds its random parts: the same id
  /// gives the same paper with one Dart SDK (Dart does not promise its
  /// generator stays the same across versions). The quick scan does not know
  /// the mug yet and passes a scan counter instead. When the mask is not fit for
  /// the cut-out (it touches the frame, is too thin) or the bake fails, the
  /// result is the normalized print-card picture with `cutout` false, and the
  /// readout says why. The bake runs in its own isolate, one at a time;
  /// [cancelBake] stops it (the result then is a [PhotoFailed], which a caller
  /// that went away ignores).
  Future<PhotoResult> makeStandard(
    File photo, {
    required String seedName,
  }) async {
    final d = diagnostics;
    // A cancel from now on (the screen left) also stops the bake that follows.
    final epoch = _Bakes.epoch;
    if (d != null) await _describe(d, photo);
    final Cutout cutout;
    final watch = Stopwatch()..start();
    try {
      cutout = await segmenter.cut(photo).timeout(cutTimeout);
    } on SegmenterUnavailable catch (e) {
      d?.set('cutout', 'unavailable: ${e.reason}');
      return PhotoUnavailable(downloading: e is SegmenterDownloading);
    } on TimeoutException {
      // The model is most likely still downloading. The stuck call cannot be
      // cancelled, so the native client is freed: a retake starts a clean one.
      d?.set('cutout', 'timed out after ${cutTimeout.inSeconds} s');
      unawaited(segmenter.release().then<void>((_) {}, onError: (Object _) {}));
      return const PhotoTimedOut();
    } on CutoutFailed catch (e) {
      d?.set('cutout', 'failed: ${e.reason}');
      return const PhotoFailed();
    } catch (e) {
      // A plugin that throws something else must not crash the screen.
      d?.set('cutout', 'failed: $e');
      return const PhotoFailed();
    }
    d?.set('cutout time', '${watch.elapsedMilliseconds} ms');
    return _bakeCut(cutout.image, seedName, epoch, watch);
  }

  /// The mask check and the style C bake of a cut-out that is already made (the
  /// live scan keeps the cut-out of the frame that matched), as
  /// [makeStandard] does after its own cut. Same results, same one-at-a-time
  /// bake and the same [cancelBake].
  Future<PhotoResult> bakeCutout(
    RgbaImage cutout, {
    required String seedName,
  }) => _bakeCut(cutout, seedName, _Bakes.epoch, Stopwatch()..start());

  Future<PhotoResult> _bakeCut(
    RgbaImage image,
    String seedName,
    int epoch,
    Stopwatch watch,
  ) async {
    final d = diagnostics;
    try {
      final outcome = await _Bakes.run(image, seedName, epoch);
      if (outcome is _BakeError) {
        d?.set(
          'cutout',
          outcome.normalize ? 'normalize failed' : 'failed: ${outcome.message}',
        );
        return const PhotoFailed();
      }
      if (outcome is _BakeCancelled) {
        d?.set('cutout', 'cancelled');
        return const PhotoFailed();
      }
      d?.set(
        'cutout',
        outcome is MaskVerdict
            ? 'mask refused: ${outcome.name}'
            : 'ok ${image.width}x${image.height}',
      );
      if (outcome is StandardPicture) {
        d?.set(
          'picture',
          outcome.cutout ? 'style C cut-out' : 'print card (${outcome.why})',
        );
      }
      d?.set('pipeline time', '${watch.elapsedMilliseconds} ms');
      return outcome is MaskVerdict
          ? PhotoRefused(outcome)
          : PhotoReady(
              (outcome as StandardPicture).png,
              cutout: outcome.cutout,
            );
    } catch (e) {
      d?.set('cutout', 'failed: $e');
      return const PhotoFailed();
    }
  }

  /// The screen that uses the camera and the segmenter now ([enter]).
  static Object? _visit;

  /// A screen that cuts and bakes photos opened. Gives what [leave] needs.
  Object enter() => _visit = Object();

  /// The screen of [visit] closed: stops the bakes and frees the segmenter.
  /// Nothing happens when another such screen opened meanwhile (the page still
  /// turns): its cut must not be stopped, and it frees them itself.
  void leave(Object visit) {
    if (!identical(_visit, visit)) return;
    _visit = null;
    unawaited(segmenter.release());
    cancelBake();
  }

  /// Stops the bake that runs now, and drops the ones waiting (the photo flow
  /// left the screen). Nothing happens when none runs.
  void cancelBake() => _Bakes.cancel();

  /// The most bakes that ran at the same time since the start (a test checks
  /// it stays 1).
  @visibleForTesting
  static int get peakConcurrentBakes => _Bakes.peak;

  /// Notes the size of the camera photo, in bytes and pixels.
  Future<void> _describe(CaptureDiagnostics d, File photo) async {
    try {
      final bytes = await photo.length();
      final size = await readImageSize(photo);
      d.set('photo', '${size.$1}x${size.$2}, ${(bytes / 1024).round()} KB');
    } catch (e) {
      d.set('photo', 'unreadable: $e');
    }
  }

  /// Without a cut-out: the square of [photo] the matcher looks at, opaque, as
  /// PNG bytes of the matcher's size. [region] gives the outline on a photo of
  /// that width-to-height ratio (a shot); null takes the middle (a gallery
  /// photo). Throws if the file cannot be read as an image.
  Future<Uint8List> squareCrop(
    File photo, {
    FrameRegion Function(double aspect)? region,
  }) async {
    final image = await decodeScaled(photo, maxSide: 1600);
    final RgbaImage pixels;
    try {
      pixels = await toRgba(image);
    } finally {
      image.dispose();
    }
    final at =
        region?.call(pixels.width / pixels.height) ??
        const FrameRegion(0, 0, 1, 1);
    return _squareOf(pixels, at);
  }

  /// An opaque square from the live view as the photo to keep: PNG bytes of
  /// the canvas size.
  Future<Uint8List> squarePng(RgbaImage square) => squarePhoto(square);

  static Future<Uint8List> _squareOf(RgbaImage photo, FrameRegion at) =>
      Isolate.run(() {
        final square = squareAround(at, photo.width, photo.height);
        final frame = CameraFrame.rgba(photo, atMs: 0);
        return encodePng(
          squareToCanvas(
            frame.crop(square, maxSide: 1600),
            size: MugFeatures.size,
          ),
        );
      });

  /// The photo as it is: centre-cropped to a square and scaled to the canvas
  /// size, no cutout and no shadow. PNG bytes. Throws if the file cannot be
  /// read as an image.
  Future<Uint8List> useAsItIs(File photo) async {
    final image = await decodeScaled(photo, maxSide: 1024);
    try {
      return await squarePhoto(await toRgba(image));
    } finally {
      image.dispose();
    }
  }
}
