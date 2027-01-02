import 'dart:math';
import 'dart:typed_data';

import 'mask_check.dart';
import 'rgba_image.dart';

/// The checks of a mug photo right after the shot, before it may be sent to
/// the catalog. Pure Dart: `data/photo_checker.dart` decodes the file and runs
/// [checkPhoto] off the UI thread.
///
/// The people who use this are not photographers, so a false alarm is worse
/// than a missed fault: each limit sits where the measure is clear. Where the
/// desktop tool (`tools/photos/check_contribution.py`) measures the same thing,
/// the meaning and the number are the same, unless a limit below says why not.
/// The tool and the maintainer stay the gate.
abstract final class PhotoCheckLimits {
  /// The shortest side a photo needs, in px of the file. `MIN_SIDE` of the
  /// desktop tool and the size in `docs/contributing/photos.md`. The only
  /// limit that blocks.
  static const int minShortSide = 1500;

  /// The longest side of the copy the other checks look at (the plan, 4.2).
  /// The desktop tool looks at 1600.
  static const int workSide = 1024;

  // Background: a port of `fit_background` and `check_background`.

  /// The edge band is this share of the short side wide (`BAND_FRAC`).
  static const double bandShare = 0.04;

  /// A band pixel is plain when every channel is within this of the plane
  /// fitted to the band (`BG_TOL`).
  static const double plainTolerance = 28;

  /// Less than this share of plain band pixels is a busy background: a
  /// pattern, clutter, a hard shadow (`BG_MIN_SCORE`).
  static const double minPlainShare = 0.90;

  /// The darkest channel of a light background is at least this
  /// (`BG_MIN_LIGHT`).
  static const double minLight = 150;

  /// The largest channel spread of a white or grey background
  /// (`BG_MAX_CHROMA`). Warm paper passes, a coloured cloth does not.
  static const double maxChroma = 40;

  // Light.

  /// A photo is too dark when 95 % of it is darker than this luma (0 to 255):
  /// not even the paper or the white china reaches mid grey. Judged on the
  /// whole picture, not on the edge band alone, so that a dark table in good
  /// light is not called a dark photo. The desktop tool has no such check.
  static const int darkLuma = 100;

  /// The share of the picture that must be darker than [darkLuma].
  static const double darkShare = 0.95;

  // Whole mug (needs the cut-out).

  /// More than this share of the outermost pixels being mug means it is cut
  /// off by the frame (`max_border_touch_frac` of `cutout.py`).
  static const double maxBorderShare = 0.02;
}

/// The limits of [edgeSharpness]: how much of an edge's whole step happens
/// between two neighbouring pixels, in the [PhotoCheckLimits.workSide] copy.
abstract final class SharpnessLimits {
  /// Below this the photo counts as blurred. Measured on the 226 catalog
  /// pictures put on drawn white, black and light wood backgrounds, with sensor
  /// noise (sigma 1 and 2.5): sharp ones scored 0.29 to 0.51. Blurred ones (a
  /// quarter of the pictures, noise 2.5) by the sigma of the blur in px of the
  /// copy, about 4 of a 12 MP photo each: 1.5 scored 0.22 to 0.28, 2 scored
  /// 0.19 to 0.24, 3 scored 0.16 to 0.24. So a mild blur passes, and so do some
  /// strong ones on light backgrounds: the limit leans to no false alarm. To be
  /// fitted on real photos.
  static const double minSharpness = 0.22;

  /// An edge is a place where the luma spans at least this within
  /// [reach] px. Fainter ones (a white mug on white, a soft shadow) are not
  /// judged: noise would decide.
  static const int minStep = 40;

  /// A step to the neighbour smaller than this is no edge pixel. The flat
  /// pixels beside a crisp edge hold only sensor noise (a sigma of 1 to 2.5),
  /// and counted they make a sharp mug with stripes look blurred. 6 was enough
  /// on drawn pictures with that noise, 4 was not.
  static const int minPixelStep = 8;

  /// How far to each side of a pixel the span of its edge is measured.
  static const int reach = 6;

  /// With fewer edge pixels than this in both directions there is nothing to
  /// judge, and no warning.
  static const int minEdgePixels = 200;

  /// The sharpest edges decide: this share of edge pixels is below the score.
  /// A print has soft parts, and a sharp photo of it still has crisp ones.
  static const double percentile = 0.95;
}

/// One thing to tell the user. Only [tooSmall] blocks; the rest warn.
enum PhotoFinding {
  /// The short side is under [PhotoCheckLimits.minShortSide].
  tooSmall,

  /// Nearly nothing in the picture is lighter than mid grey.
  tooDark,

  /// The picture has edges, and none of them is sharp.
  blurred,

  /// The background is dark. At most one of the three background findings is
  /// given: they have the same cure, white or light grey paper.
  backgroundDark,

  /// The background is a colour.
  backgroundColoured,

  /// The background is patterned, cluttered or deeply shaded.
  backgroundBusy,

  /// The mug reaches the edge of the picture.
  mugCutOff,

  /// A second thing of some size stands beside the mug.
  severalThings;

  bool get blocks => this == tooSmall;
}

/// What the edge band of a picture says about the background.
class BackgroundFit {
  const BackgroundFit({
    required this.plainShare,
    required this.red,
    required this.green,
    required this.blue,
  });

  /// The share of band pixels close to the fitted plane, 0 to 1.
  final double plainShare;

  /// The colour of the fitted plane in the middle of the picture.
  final double red, green, blue;

  double get darkest => min(red, min(green, blue));
  double get chroma => max(red, max(green, blue)) - darkest;

  bool get busy => plainShare < PhotoCheckLimits.minPlainShare;
  bool get dark => darkest < PhotoCheckLimits.minLight;
  bool get coloured => chroma > PhotoCheckLimits.maxChroma;

  /// The verdict of the desktop tool's background check.
  bool get ok => !busy && !dark && !coloured;
}

/// What [checkPhoto] found.
class PhotoReport {
  const PhotoReport({
    required this.findings,
    this.sharpness,
    this.background,
    this.mask,
  });

  /// In the order of [PhotoFinding]; empty for a good photo.
  final List<PhotoFinding> findings;

  /// The [edgeSharpness] of the mug, null when there was no edge to judge.
  final double? sharpness;

  /// Null when the photo is too small to be looked at.
  final BackgroundFit? background;

  /// The verdict on the cut-out, null when there was none (no ML Kit).
  final MaskVerdict? mask;

  /// The photo may not be sent.
  bool get blocked => findings.any((f) => f.blocks);
}

/// Checks a photo of [width] x [height] px. [picture] is the photo scaled to
/// at most [PhotoCheckLimits.workSide]; [cutout] is the segmenter's cut of the
/// same frame at any size, or null. Synchronous and heavy: run it in an
/// isolate. A photo that is too small gets only that finding.
PhotoReport checkPhoto({
  required int width,
  required int height,
  required RgbaImage picture,
  RgbaImage? cutout,
}) {
  if (min(width, height) < PhotoCheckLimits.minShortSide) {
    return const PhotoReport(findings: [PhotoFinding.tooSmall]);
  }
  final findings = <PhotoFinding>{};
  // As the desktop tool does: a transparent photo is a mug on white.
  picture = _onWhite(picture);

  final dark = isTooDark(picture);
  if (dark) findings.add(PhotoFinding.tooDark);

  final verdict = cutout == null ? null : checkMask(cutout);
  // A cut-out of nothing (white on white) or of nearly everything says nothing
  // about the photo, so it is neither a finding nor a place to look.
  final usable = verdict == MaskVerdict.ok || verdict == MaskVerdict.scattered;
  if (verdict == MaskVerdict.scattered) {
    findings.add(PhotoFinding.severalThings);
  }
  if (usable && borderShare(cutout!) > PhotoCheckLimits.maxBorderShare) {
    findings.add(PhotoFinding.mugCutOff);
  }

  final sharpness = edgeSharpness(
    picture,
    region: usable ? _maskBox(cutout!, picture) : null,
  );
  // A dark photo is noisy and flat: say that it is dark, not that it is soft.
  if (!dark && sharpness != null && sharpness < SharpnessLimits.minSharpness) {
    findings.add(PhotoFinding.blurred);
  }

  final background = fitBackground(picture);
  // In a busy picture the mean colour means little, so that is said first.
  if (background.busy) {
    findings.add(PhotoFinding.backgroundBusy);
  } else if (background.dark) {
    findings.add(PhotoFinding.backgroundDark);
  } else if (background.coloured) {
    findings.add(PhotoFinding.backgroundColoured);
  }

  return PhotoReport(
    findings: [
      for (final f in PhotoFinding.values)
        if (findings.contains(f)) f,
    ],
    sharpness: sharpness,
    background: background,
    mask: verdict,
  );
}

/// How sharp the sharpest edges of [picture] (or of its [region]) are, 0 to 1,
/// or null when there is no edge to judge. For each edge pixel: the step to its
/// neighbour divided by the span of the luma around it. A crisp edge makes most
/// of its step at once; a blurred one spreads it over many pixels. Colour and
/// contrast of the mug cancel out, so black, white and patterned mugs count the
/// same. Rows and columns are judged apart and the worse one counts, so a
/// camera moved in one direction is caught.
///
/// Not [cropStats] of `frame_gate.dart`: its score depends on how much of the
/// picture is edge, and at its 160 px it hardly sees a blur.
double? edgeSharpness(RgbaImage picture, {Rectangle<int>? region}) {
  final box = region ?? Rectangle<int>(0, 0, picture.width, picture.height);
  final w = box.width;
  final h = box.height;
  if (w < 2 || h < 2) return null;
  final luma = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      luma[y * w + x] = _luma(
        picture.pixels,
        ((box.top + y) * picture.width + box.left + x) * 4,
      );
    }
  }
  final high = _window(luma, w, h, max);
  final low = _window(luma, w, h, min);

  // Histograms of step/span in 1/1000, for steps along x and along y.
  final along = [Int32List(1001), Int32List(1001)];
  final counts = [0, 0];
  for (var y = 0; y < h - 1; y++) {
    for (var x = 0; x < w - 1; x++) {
      final i = y * w + x;
      final span = high[i] - low[i];
      if (span < SharpnessLimits.minStep) continue;
      final dx = (luma[i + 1] - luma[i]).abs();
      final dy = (luma[i + w] - luma[i]).abs();
      final step = max(dx, dy);
      if (step < SharpnessLimits.minPixelStep) continue;
      final axis = dx >= dy ? 0 : 1;
      along[axis][min(1000, step * 1000 ~/ span)]++;
      counts[axis]++;
    }
  }

  double? worst;
  for (var axis = 0; axis < 2; axis++) {
    if (counts[axis] < SharpnessLimits.minEdgePixels) continue;
    final target = (counts[axis] * SharpnessLimits.percentile).ceil();
    var seen = 0;
    var bin = 0;
    while (bin < 1000 && (seen += along[axis][bin]) < target) {
      bin++;
    }
    final score = bin / 1000;
    if (worst == null || score < worst) worst = score;
  }
  return worst;
}

/// The highest or lowest (as [pick] says) value within
/// [SharpnessLimits.reach] of each pixel, a square window.
Uint8List _window(Uint8List src, int w, int h, int Function(int, int) pick) {
  const r = SharpnessLimits.reach;
  final rows = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var v = src[y * w + x];
      for (var i = max(0, x - r); i <= min(w - 1, x + r); i++) {
        v = pick(v, src[y * w + i]);
      }
      rows[y * w + x] = v;
    }
  }
  final out = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var v = rows[y * w + x];
      for (var j = max(0, y - r); j <= min(h - 1, y + r); j++) {
        v = pick(v, rows[j * w + x]);
      }
      out[y * w + x] = v;
    }
  }
  return out;
}

/// [picture] laid on white; itself when no pixel is transparent.
RgbaImage _onWhite(RgbaImage picture) {
  final src = picture.pixels;
  Uint8List? out;
  for (var p = 0; p < src.length; p += 4) {
    final a = src[p + 3];
    if (a == 255) continue;
    out ??= Uint8List.fromList(src);
    for (var c = 0; c < 3; c++) {
      out[p + c] = (src[p + c] * a + 255 * (255 - a)) ~/ 255;
    }
    out[p + 3] = 255;
  }
  return out == null ? picture : RgbaImage(picture.width, picture.height, out);
}

int _luma(Uint8List px, int p) =>
    (px[p] * 77 + px[p + 1] * 150 + px[p + 2] * 29) >> 8;

/// Whether [PhotoCheckLimits.darkShare] of [picture] is darker than
/// [PhotoCheckLimits.darkLuma].
bool isTooDark(RgbaImage picture) {
  final px = picture.pixels;
  var below = 0;
  for (var p = 0; p < px.length; p += 4) {
    if (_luma(px, p) < PhotoCheckLimits.darkLuma) below++;
  }
  return below > PhotoCheckLimits.darkShare * (px.length ~/ 4);
}

/// Fits a plane (a + b*x + c*y) per channel to the edge band of [picture],
/// twice, the second time without the pixels far from the first fit, so a bit
/// of mug or shadow at the edge does not drag it.
BackgroundFit fitBackground(RgbaImage picture) {
  final w = picture.width;
  final h = picture.height;
  final t = max(2, (PhotoCheckLimits.bandShare * min(w, h)).round());
  final at = <int>[];
  for (var y = 0; y < h; y++) {
    final whole = y < t || y >= h - t;
    for (var x = 0; x < w; x++) {
      if (whole || x < t || x >= w - t) at.add(y * w + x);
    }
  }
  final n = at.length;
  final xs = Float64List(n);
  final ys = Float64List(n);
  for (var i = 0; i < n; i++) {
    xs[i] = (at[i] % w) / w;
    ys[i] = (at[i] ~/ w) / h;
  }
  final px = picture.pixels;
  final use = Uint8List(n)..fillRange(0, n, 1);
  final err = Float64List(n);
  var coef = <List<double>>[];

  void fit() {
    final m = Float64List(9);
    final v = [Float64List(3), Float64List(3), Float64List(3)];
    for (var i = 0; i < n; i++) {
      if (use[i] == 0) continue;
      final row = [1.0, xs[i], ys[i]];
      for (var r = 0; r < 3; r++) {
        for (var c = 0; c < 3; c++) {
          m[r * 3 + c] += row[r] * row[c];
        }
        for (var ch = 0; ch < 3; ch++) {
          v[ch][r] += row[r] * px[at[i] * 4 + ch];
        }
      }
    }
    coef = [for (var ch = 0; ch < 3; ch++) _solve3(m, v[ch])];
    for (var i = 0; i < n; i++) {
      var worst = 0.0;
      for (var ch = 0; ch < 3; ch++) {
        final k = coef[ch];
        final d = (k[0] + k[1] * xs[i] + k[2] * ys[i] - px[at[i] * 4 + ch])
            .abs();
        if (d > worst) worst = d;
      }
      err[i] = worst;
    }
  }

  for (var round = 0; round < 2; round++) {
    fit();
    final sorted = Float64List.fromList(err)..sort();
    final median = (sorted[(n - 1) ~/ 2] + sorted[n ~/ 2]) / 2;
    final limit = max(PhotoCheckLimits.plainTolerance, median * 2);
    var kept = 0;
    for (var i = 0; i < n; i++) {
      use[i] = err[i] <= limit ? 1 : 0;
      kept += use[i];
    }
    if (kept < 50) break;
  }
  var plain = 0;
  for (final e in err) {
    if (e <= PhotoCheckLimits.plainTolerance) plain++;
  }
  double mid(List<double> k) => k[0] + k[1] * 0.5 + k[2] * 0.5;
  return BackgroundFit(
    plainShare: plain / n,
    red: mid(coef[0]),
    green: mid(coef[1]),
    blue: mid(coef[2]),
  );
}

/// Solves the 3 x 3 normal equations [m] * k = [v] (Gauss, the matrix of a
/// plane fit is positive definite).
List<double> _solve3(Float64List m, Float64List v) {
  final a = [
    for (var r = 0; r < 3; r++) [m[r * 3], m[r * 3 + 1], m[r * 3 + 2], v[r]],
  ];
  for (var c = 0; c < 3; c++) {
    for (var r = c + 1; r < 3; r++) {
      final f = a[r][c] / a[c][c];
      for (var j = c; j < 4; j++) {
        a[r][j] -= f * a[c][j];
      }
    }
  }
  final k = [0.0, 0.0, 0.0];
  for (var r = 2; r >= 0; r--) {
    var s = a[r][3];
    for (var j = r + 1; j < 3; j++) {
      s -= a[r][j] * k[j];
    }
    k[r] = s / a[r][r];
  }
  return k;
}

/// The share of the outermost pixels of [cutout] that are mug.
double borderShare(RgbaImage cutout) {
  final w = cutout.width;
  final h = cutout.height;
  var solid = 0;
  for (var x = 0; x < w; x++) {
    if (cutout.alphaAt(x, 0) > MaskLimits.solid) solid++;
    if (cutout.alphaAt(x, h - 1) > MaskLimits.solid) solid++;
  }
  for (var y = 0; y < h; y++) {
    if (cutout.alphaAt(0, y) > MaskLimits.solid) solid++;
    if (cutout.alphaAt(w - 1, y) > MaskLimits.solid) solid++;
  }
  return solid / (2 * (w + h));
}

/// The box of the mug in [cutout], with a little air, in px of [picture].
Rectangle<int> _maskBox(RgbaImage cutout, RgbaImage picture) {
  var left = cutout.width, top = cutout.height, right = 0, bottom = 0;
  for (var y = 0; y < cutout.height; y++) {
    for (var x = 0; x < cutout.width; x++) {
      if (cutout.alphaAt(x, y) <= MaskLimits.solid) continue;
      left = min(left, x);
      right = max(right, x + 1);
      top = min(top, y);
      bottom = max(bottom, y + 1);
    }
  }
  final air = (0.05 * max(right - left, bottom - top)).round();
  final sx = picture.width / cutout.width;
  final sy = picture.height / cutout.height;
  final l = max(0, ((left - air) * sx).floor());
  final t = max(0, ((top - air) * sy).floor());
  final r = min(picture.width, ((right + air) * sx).ceil());
  final b = min(picture.height, ((bottom + air) * sy).ceil());
  return Rectangle(l, t, r - l, b - t);
}
