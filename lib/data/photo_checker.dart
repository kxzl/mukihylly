import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import '../logic/photo_checks.dart';
import '../logic/rgba_image.dart';
import '../logic/subject_segmenter.dart';
import 'photo_decode.dart';

/// How long the cut-out may take before the whole-mug checks are left out.
const Duration photoCutLimit = Duration(seconds: 10);

/// Runs [checkPhoto] on the photo in [file] without blocking the UI thread: the
/// engine decodes it scaled down, and the checks run in an isolate. With a
/// [segmenter] the whole-mug checks run too; when it cannot cut (no ML Kit, no
/// model yet, a failure, or longer than [cutLimit]) they are skipped silently
/// and [PhotoReport.mask] is null. The caller owns the segmenter (warm-up and
/// release). Throws if the file is missing or not an image.
Future<PhotoReport> checkPhotoFile(
  File file, {
  SubjectSegmenter? segmenter,
  Duration cutLimit = photoCutLimit,
}) async {
  final (width, height) = await readImageSize(file);
  if (min(width, height) < PhotoCheckLimits.minShortSide) {
    return const PhotoReport(findings: [PhotoFinding.tooSmall]);
  }
  final image = await decodeScaled(file, maxSide: PhotoCheckLimits.workSide);
  final RgbaImage picture;
  try {
    picture = await toRgba(image);
  } finally {
    image.dispose();
  }
  RgbaImage? cutout;
  if (segmenter != null) {
    try {
      cutout = (await segmenter.cut(file).timeout(cutLimit)).image;
    } on TimeoutException {
      // The stuck call cannot be cancelled, so the native client is freed:
      // the next photo starts a clean one.
      unawaited(segmenter.release().then<void>((_) {}, onError: (Object _) {}));
    } catch (_) {
      // Plan 4.2: skipped silently.
    }
  }
  return _inIsolate(width, height, picture, cutout);
}

// Apart from [checkPhotoFile], so the closure holds only what can be sent.
Future<PhotoReport> _inIsolate(
  int width,
  int height,
  RgbaImage picture,
  RgbaImage? cutout,
) => Isolate.run(
  () => checkPhoto(
    width: width,
    height: height,
    picture: picture,
    cutout: cutout,
  ),
);
