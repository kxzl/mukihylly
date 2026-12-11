import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../logic/mask_check.dart';
import '../logic/normalize_photo.dart';
import '../logic/png_encoder.dart';
import '../logic/subject_segmenter.dart';
import 'capture_diagnostics.dart';
import 'photo_decode.dart';

/// What came of turning a camera photo into a standard mug picture.
sealed class PhotoResult {
  const PhotoResult();
}

/// The cutout worked and passed the mask check: [png] is the normalized
/// picture (transparent background, soft shadow baked in).
class PhotoReady extends PhotoResult {
  const PhotoReady(this.png);

  final Uint8List png;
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
  const PhotoUnavailable();
}

/// The cutout failed on this photo (see [CutoutFailed]).
class PhotoFailed extends PhotoResult {
  const PhotoFailed();
}

/// Cutout, mask check and normalized canvas in one go, and the "as it is"
/// fallback. Every pixel loop runs in a background isolate; the file reading
/// and image decoding are async work on the engine's threads. It never throws
/// for a segmenter problem: those come back as a [PhotoResult].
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

  /// Cuts the mug out of [photo], checks the mask and normalizes it.
  Future<PhotoResult> makeStandard(File photo) async {
    final d = diagnostics;
    if (d != null) await _describe(d, photo);
    final Cutout cutout;
    final watch = Stopwatch()..start();
    try {
      cutout = await segmenter.cut(photo).timeout(cutTimeout);
    } on SegmenterUnavailable catch (e) {
      d?.set('cutout', 'unavailable: ${e.reason}');
      return const PhotoUnavailable();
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
    try {
      final image = cutout.image;
      final Object outcome = await Isolate.run(() {
        final verdict = checkMask(image);
        return verdict == MaskVerdict.ok
            ? encodePng(normalizeToCanvas(image))
            : verdict;
      });
      d?.set(
        'cutout',
        outcome is MaskVerdict
            ? 'mask refused: ${outcome.name}'
            : 'ok ${image.width}x${image.height}',
      );
      d?.set('pipeline time', '${watch.elapsedMilliseconds} ms');
      return outcome is MaskVerdict
          ? PhotoRefused(outcome)
          : PhotoReady(outcome as Uint8List);
    } on NormalizeFailed {
      d?.set('cutout', 'normalize failed');
      return const PhotoFailed();
    } catch (e) {
      d?.set('cutout', 'failed: $e');
      return const PhotoFailed();
    }
  }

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
