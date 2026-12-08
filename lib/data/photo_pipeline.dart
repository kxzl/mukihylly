import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../logic/mask_check.dart';
import '../logic/normalize_photo.dart';
import '../logic/png_encoder.dart';
import '../logic/subject_segmenter.dart';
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
  const PhotoPipeline(this.segmenter);

  final SubjectSegmenter segmenter;

  /// Cuts the mug out of [photo], checks the mask and normalizes it.
  Future<PhotoResult> makeStandard(File photo) async {
    final Cutout cutout;
    try {
      cutout = await segmenter.cut(photo);
    } on SegmenterUnavailable {
      return const PhotoUnavailable();
    } on CutoutFailed {
      return const PhotoFailed();
    } catch (_) {
      // A plugin that throws something else must not crash the screen.
      return const PhotoFailed();
    }
    try {
      final image = cutout.image;
      final Object outcome = await Isolate.run(() {
        final verdict = checkMask(image);
        return verdict == MaskVerdict.ok
            ? encodePng(normalizeToCanvas(image))
            : verdict;
      });
      return outcome is MaskVerdict
          ? PhotoRefused(outcome)
          : PhotoReady(outcome as Uint8List);
    } on NormalizeFailed {
      return const PhotoFailed();
    } catch (_) {
      return const PhotoFailed();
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
