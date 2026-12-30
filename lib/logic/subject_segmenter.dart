import 'dart:io';
import 'dart:typed_data';

import 'rgba_image.dart';

/// A mug cut out of a photo: its colours with an alpha channel that is the
/// mask. [image] is straight (not premultiplied) RGBA, transparent around the
/// mug. The mask has the size of [image].
class Cutout {
  const Cutout(this.image);

  final RgbaImage image;
}

/// This phone cannot cut out a subject: no Google Play services, the model is
/// not downloaded yet, or the platform has no implementation. The caller offers
/// "use the photo as it is".
class SegmenterUnavailable implements Exception {
  const SegmenterUnavailable([this.reason]);

  final String? reason;

  @override
  String toString() => 'SegmenterUnavailable: $reason';
}

/// Not available yet: Google Play is still fetching the model. It works later,
/// with internet.
class SegmenterDownloading extends SegmenterUnavailable {
  const SegmenterDownloading([super.reason]);

  @override
  String toString() => 'SegmenterDownloading: $reason';
}

/// Whether the phone can cut a mug out: now, after a download, or not at all.
enum SegmenterState { ready, downloading, unavailable }

/// A [SubjectSegmenter] whose model is downloaded on demand, so a screen can
/// ask whether it has arrived.
abstract interface class CheckableSegmenter implements SubjectSegmenter {
  /// Never throws.
  Future<SegmenterState> check();
}

/// How long a [CheckableSegmenter.check] may take before it is given up.
const Duration moduleCheckLimit = Duration(seconds: 15);

extension CheckInTime on CheckableSegmenter {
  /// [check], but one that throws or has not answered after [moduleCheckLimit]
  /// counts as still downloading. Its late answer is dropped.
  Future<SegmenterState> checkInTime() async {
    try {
      return await check().timeout(
        moduleCheckLimit,
        onTimeout: () => SegmenterState.downloading,
      );
    } catch (_) {
      return SegmenterState.downloading;
    }
  }
}

/// The cutout ran and failed on this photo (a bad file, no subject found, the
/// model crashed). The caller offers a retake or "use the photo as it is".
class CutoutFailed implements Exception {
  const CutoutFailed([this.reason]);

  final String? reason;

  @override
  String toString() => 'CutoutFailed: $reason';
}

/// Cuts the mug out of a photo, on the device. Callers use only this
/// interface, never a plugin type, so another implementation (Apple Vision, a
/// small model) can plug in later without changing a caller. Nothing here runs
/// before the capture screen is opened.
/// A [SubjectSegmenter] that also cuts a picture already in memory, so the
/// live scan writes no file and decodes no PNG per look.
abstract interface class PixelSegmenter implements SubjectSegmenter {
  /// Cuts the subject out of [image] (straight RGBA, at most a few hundred
  /// pixels a side). The cut-out has the size of [image]. Throws like [cut].
  Future<Cutout> cutPixels(RgbaImage image);
}

/// Puts [mask] (one byte a pixel, 0 to 255, the size of [image]) into a copy of
/// [image] as its alpha. Fully transparent pixels become transparent black.
Cutout applyMask(RgbaImage image, Uint8List mask) {
  if (mask.length != image.width * image.height) {
    throw const CutoutFailed('The mask does not fit the picture.');
  }
  final src = image.pixels;
  final out = Uint8List(src.length);
  for (var i = 0, p = 0; i < mask.length; i++, p += 4) {
    final a = mask[i];
    if (a == 0) continue;
    out[p] = src[p];
    out[p + 1] = src[p + 1];
    out[p + 2] = src[p + 2];
    out[p + 3] = a;
  }
  return Cutout(RgbaImage(image.width, image.height, out));
}

abstract interface class SubjectSegmenter {
  /// Gets the model ready with a dummy run, so the first real cutout is not
  /// slow. Never throws: if the segmenter is unavailable, [cut] says so.
  Future<void> warmUp();

  /// Cuts the subject out of [photo] (a JPEG or PNG file; a huge photo is
  /// scaled down first). Throws [SegmenterUnavailable] or [CutoutFailed].
  Future<Cutout> cut(File photo);

  /// Frees the native segmenter. Safe at any time, also while a [cut] is
  /// stuck; the next [cut] or [warmUp] makes a new one.
  Future<void> release();
}

/// The segmenter of a platform that has none: every cut says unavailable.
class NoSegmenter implements SubjectSegmenter {
  const NoSegmenter();

  @override
  Future<void> warmUp() async {}

  @override
  Future<Cutout> cut(File photo) =>
      Future.error(const SegmenterUnavailable('no implementation'));

  @override
  Future<void> release() async {}
}
