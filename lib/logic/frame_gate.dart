import 'dart:math';
import 'dart:typed_data';

import 'camera_frame.dart';
import 'rgba_image.dart';

/// The cheap checks that run before any ML in the live scan: is the picture
/// steady, is the outline area empty, is it sharp. Plain numbers, so a test
/// can pin each limit.
abstract final class ScanGates {
  /// Mean luma change (0 to 255) between two small pictures of the outline
  /// area, [steadySpacingMs] apart, at or above which the picture is moving:
  /// no look starts, the run of matches breaks and a look under way is about
  /// the past. The change of the mean brightness (the camera adjusting its
  /// exposure) is taken out first. The scan does not wait for the user to
  /// hold still (owner, 2026-12-19): this only skips frames of a mug being
  /// moved. On the owner's phone (2x zoom) a hand-held mug measured 3 to 7, a
  /// mug being moved 10 to 70. The old limit of 4 dropped most looks.
  static const double maxMotion = 12.0;

  /// The gap between the two pictures the steadiness check compares.
  static const int steadySpacingMs = 120;

  /// Luma spread (standard deviation) of the outline area below which it is
  /// empty: a flat wall, a lens cap, a blank gap.
  static const double minContrast = 9.0;

  /// Sharpness ([cropStats]) below which the picture is too blurry to match.
  /// Measured on product photos: sharp ones score 0.22 to 0.34, the same
  /// photos blurred with a 17 px box 0.12 to 0.16, so this only stops frames
  /// that are badly smeared. Lowered from 0.10: a camera frame of a mug on a
  /// plain table has fewer edges per unit of contrast than a product photo, so
  /// a sharp frame can score near 0.10. Not tuned on a phone camera yet; the
  /// diagnostics build logs each frame's score ("scan gate").
  static const double minSharpness = 0.07;

  /// Mean luma change (0 to 255) between the small picture of the outline area
  /// now and the one when the last look found nothing new (no mug, or the mug
  /// that was just dealt with), at or above which the scene counts as changed
  /// and looking resumes at once.
  static const double sceneChange = 6.0;

  /// While the scene is unchanged since such a look, the app only looks again
  /// this often (a still desk or a mug left standing costs almost nothing).
  static const int idleRecheckMs = 3000;

  /// The longest side of the picture the sharpness is measured on.
  static const int statsSide = 160;
}

/// Tells whether the picture is steady: compares a small picture of the
/// outline area with the one [ScanGates.steadySpacingMs] earlier. One gate per
/// scan session; [reset] forgets the past (after a pause).
class FrameGate {
  FrameGate({this.cols = 24, this.rows = 32});

  final int cols;
  final int rows;

  Uint8List? _prev;
  int _prevAt = 0;
  bool _steady = false;
  bool _flat = false;
  Uint8List? _ref;
  double _motion = 0;
  double _spread = 0;

  /// The motion ([ScanGates.maxMotion]) and the luma spread
  /// ([ScanGates.minContrast]) the last look measured. For the diagnostics
  /// readout only.
  double get lastMotion => _motion;
  double get lastSpread => _spread;

  /// True when [frame] (arriving at its own `atMs`) is steady. Looks at the
  /// area at most every [ScanGates.steadySpacingMs]; between looks the last
  /// answer holds. The first frame after a [reset] is not steady yet.
  bool isSteady(CameraFrame frame, FrameRegion region) {
    final prev = _prev;
    if (prev != null && frame.atMs - _prevAt < ScanGates.steadySpacingMs) {
      return _steady;
    }
    final now = frame.signature(region, cols: cols, rows: rows);
    _spread = _spreadOf(now);
    _flat = _spread < ScanGates.minContrast;
    // An empty outline forgets what was marked: whatever comes next is new.
    if (_flat) _ref = null;
    if (prev == null) {
      _steady = false;
      _motion = 0;
    } else {
      _motion = motionBetween(prev, now);
      _steady = _motion < ScanGates.maxMotion;
    }
    _prev = now;
    _prevAt = frame.atMs;
    return _steady;
  }

  /// Remembers the outline area as it is now: a look found nothing new in it.
  void mark() => _ref = _prev;

  /// True when the outline area differs from the one at the last [mark] by
  /// [ScanGates.sceneChange] or more, or when nothing is marked (or the
  /// outline was empty since).
  bool get changed {
    final ref = _ref;
    final now = _prev;
    if (ref == null || now == null) return true;
    var sum = 0;
    for (var i = 0; i < now.length; i++) {
      sum += (now[i] - ref[i]).abs();
    }
    return sum / now.length >= ScanGates.sceneChange;
  }

  /// True when the last look found the outline area flat (no mug, no detail):
  /// the same cheap test as [CropStats.empty], on the small picture.
  bool get flat => _flat;

  /// The mean luma change between two small pictures of the same size, with
  /// the change of their mean brightness taken out: an exposure step alone is
  /// not motion.
  static double motionBetween(Uint8List a, Uint8List b) {
    var shift = 0;
    for (var i = 0; i < a.length; i++) {
      shift += b[i] - a[i];
    }
    final mean = shift / a.length;
    var sum = 0.0;
    for (var i = 0; i < a.length; i++) {
      sum += (b[i] - a[i] - mean).abs();
    }
    return sum / a.length;
  }

  static double _spreadOf(Uint8List v) {
    var mean = 0.0;
    for (final x in v) {
      mean += x;
    }
    mean /= v.length;
    var sum = 0.0;
    for (final x in v) {
      sum += (x - mean) * (x - mean);
    }
    return sqrt(sum / v.length);
  }

  /// Forgets the last picture: the next frame is not steady yet.
  void reset() {
    _prev = null;
    _steady = false;
    _flat = false;
    _ref = null;
    _motion = 0;
    _spread = 0;
  }
}

/// What [cropStats] found out about a cropped picture.
class CropStats {
  const CropStats({required this.contrast, required this.sharpness});

  /// Standard deviation of the luma, 0 to about 128.
  final double contrast;

  /// Root mean square edge step divided by [contrast]: a sharp picture of a
  /// printed mug scores well above [ScanGates.minSharpness], a blurred one
  /// far below.
  final double sharpness;

  bool get empty => contrast < ScanGates.minContrast;
  bool get blurry => sharpness < ScanGates.minSharpness;
}

/// Contrast and sharpness of [image], measured on a copy shrunk to
/// [ScanGates.statsSide] by averaging boxes. Sharpness is the root mean square
/// of the luma step between neighbours divided by the contrast, so a plain
/// light picture and a dark one count the same. (A plain mean of the steps
/// would not do: blurring an edge leaves its total step unchanged, only the
/// squares fall.)
CropStats cropStats(RgbaImage image) {
  final k = max(
    1,
    (max(image.width, image.height) / ScanGates.statsSide).ceil(),
  );
  final w = image.width ~/ k;
  final h = image.height ~/ k;
  if (w < 2 || h < 2) return const CropStats(contrast: 0, sharpness: 0);
  final luma = Float64List(w * h);
  final px = image.pixels;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var sum = 0;
      for (var j = 0; j < k; j++) {
        for (var i = 0; i < k; i++) {
          final p = (((y * k + j) * image.width) + x * k + i) * 4;
          sum += (px[p] * 77 + px[p + 1] * 150 + px[p + 2] * 29) >> 8;
        }
      }
      luma[y * w + x] = sum / (k * k);
    }
  }
  var mean = 0.0;
  for (final v in luma) {
    mean += v;
  }
  mean /= luma.length;
  var variance = 0.0;
  for (final v in luma) {
    variance += (v - mean) * (v - mean);
  }
  final contrast = sqrt(variance / luma.length);
  var energy = 0.0;
  var count = 0;
  for (var y = 0; y < h - 1; y++) {
    for (var x = 0; x < w - 1; x++) {
      final v = luma[y * w + x];
      final dx = luma[y * w + x + 1] - v;
      final dy = luma[(y + 1) * w + x] - v;
      energy += dx * dx + dy * dy;
      count += 2;
    }
  }
  final edge = sqrt(energy / count);
  return CropStats(
    contrast: contrast,
    sharpness: contrast < 1 ? 0 : edge / contrast,
  );
}
