import 'dart:io';

import 'rgba_image.dart';

/// A mug cut out of a photo: its colours with an alpha channel that is the
/// mask. [image] is straight (not premultiplied) RGBA, transparent around the
/// mug. The mask has the size of [image].
class Cutout {
  const Cutout(this.image);

  final RgbaImage image;

  int get maskWidth => image.width;
  int get maskHeight => image.height;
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
