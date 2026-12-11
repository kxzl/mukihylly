import 'dart:io';

import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';

/// A segmenter that cuts nothing: it returns [cutout], or throws [error]. It
/// counts its calls.
class FakeSegmenter implements SubjectSegmenter {
  FakeSegmenter({this.cutout, this.error});

  /// A segmenter that is unavailable on this phone.
  FakeSegmenter.unavailable() : this(error: const SegmenterUnavailable('fake'));

  /// A segmenter whose cutout fails.
  FakeSegmenter.failing() : this(error: const CutoutFailed('fake'));

  final RgbaImage? cutout;
  final Object? error;

  int cuts = 0;
  int warmUps = 0;
  int releases = 0;

  @override
  Future<void> warmUp() async => warmUps++;

  @override
  Future<void> release() async => releases++;

  @override
  Future<Cutout> cut(File photo) async {
    cuts++;
    final failure = error;
    if (failure != null) throw failure;
    return Cutout(cutout!);
  }
}
