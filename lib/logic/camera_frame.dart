import 'dart:math' as math;
import 'dart:typed_data';

import 'rgba_image.dart';

/// A part of a picture as shares of its width and height, from the top left:
/// `0, 0` to `1, 1` is all of it.
class FrameRegion {
  const FrameRegion(this.left, this.top, this.right, this.bottom);

  final double left;
  final double top;
  final double right;
  final double bottom;

  /// The same region grown by [share] of its own size on every side, kept
  /// inside the picture.
  FrameRegion padded(double share) {
    final dx = (right - left) * share;
    final dy = (bottom - top) * share;
    return FrameRegion(
      (left - dx).clamp(0.0, 1.0),
      (top - dy).clamp(0.0, 1.0),
      (right + dx).clamp(0.0, 1.0),
      (bottom + dy).clamp(0.0, 1.0),
    );
  }

  @override
  String toString() => 'FrameRegion($left, $top, $right, $bottom)';
}

/// The square around the middle of [region] with the side of its longer
/// side (in pixels of a [width] x [height] frame), moved inside the frame.
FrameRegion squareAround(FrameRegion region, int width, int height) {
  final w = (region.right - region.left) * width;
  final h = (region.bottom - region.top) * height;
  final side = math.min(math.max(w, h), math.min(width, height).toDouble());
  final cx = (region.left + region.right) / 2 * width;
  final cy = (region.top + region.bottom) / 2 * height;
  final x0 = (cx - side / 2).clamp(0.0, width - side);
  final y0 = (cy - side / 2).clamp(0.0, height - side);
  return FrameRegion(
    x0 / width,
    y0 / height,
    (x0 + side) / width,
    (y0 + side) / height,
  );
}

/// One picture from the camera's live stream, for the quick scan loop. Plain
/// typed data (no plugin type, no `dart:ui`), so it can be sent to a
/// background isolate and built in a test. [atMs] is when it arrived, on the
/// gateway's own clock: the loop's timing (spacing, steadiness, cool-downs)
/// reads only this, so a test drives time by setting it.
///
/// Built from the camera's YUV planes ([CameraFrame.yuv]) or from plain RGBA
/// ([CameraFrame.rgba]). [width] and [height] are the upright picture.
class CameraFrame {
  CameraFrame._({
    required this.atMs,
    required this.width,
    required this.height,
    required this._rotation,
    required this.rgba,
    required this.rawWidth,
    required this.rawHeight,
    required this.y,
    required this.yRowStride,
    required this.u,
    required this.v,
    required this.uvRowStride,
    required this.uvPixelStride,
  });

  /// An upright RGBA picture (a fake source, a test).
  factory CameraFrame.rgba(RgbaImage image, {required int atMs}) =>
      CameraFrame._(
        atMs: atMs,
        width: image.width,
        height: image.height,
        rotation: 0,
        rgba: image,
        rawWidth: image.width,
        rawHeight: image.height,
        y: null,
        yRowStride: 0,
        u: null,
        v: null,
        uvRowStride: 0,
        uvPixelStride: 0,
      );

  /// A YUV 4:2:0 picture as the camera gives it: [rawWidth] by [rawHeight] in
  /// the sensor's direction, to be turned clockwise by [rotation] degrees (0,
  /// 90, 180 or 270) to stand upright. [y] is the luma plane. The chroma
  /// samples are [u] and [v], one per 2x2 pixels, [uvPixelStride] bytes apart
  /// (1 for separate planes; 2 for the interleaved plane of an iPhone, where
  /// [v] starts one byte after [u]).
  factory CameraFrame.yuv({
    required int atMs,
    required int rawWidth,
    required int rawHeight,
    required int rotation,
    required Uint8List y,
    required int yRowStride,
    required Uint8List u,
    required Uint8List v,
    required int uvRowStride,
    required int uvPixelStride,
  }) {
    final turned = rotation % 180 != 0;
    return CameraFrame._(
      atMs: atMs,
      width: turned ? rawHeight : rawWidth,
      height: turned ? rawWidth : rawHeight,
      rotation: rotation % 360,
      rgba: null,
      rawWidth: rawWidth,
      rawHeight: rawHeight,
      y: y,
      yRowStride: yRowStride,
      u: u,
      v: v,
      uvRowStride: uvRowStride,
      uvPixelStride: uvPixelStride,
    );
  }

  final int atMs;

  /// Upright size.
  final int width;
  final int height;

  final RgbaImage? rgba;
  final int rawWidth;
  final int rawHeight;
  final Uint8List? y;
  final int yRowStride;
  final Uint8List? u;
  final Uint8List? v;
  final int uvRowStride;
  final int uvPixelStride;
  final int _rotation;

  /// Where the upright pixel [x], [y] sits in the raw (sensor direction)
  /// picture. One mapping for the luma and the colour.
  (int, int) _source(int x, int y) => switch (_rotation) {
    90 => (y, rawHeight - 1 - x),
    180 => (rawWidth - 1 - x, rawHeight - 1 - y),
    270 => (rawWidth - 1 - y, x),
    _ => (x, y),
  };

  /// The luma (0 to 255) of the upright pixel at [x], [y].
  int lumaAt(int x, int y) {
    final image = rgba;
    if (image != null) {
      final i = (y * image.width + x) * 4;
      final p = image.pixels;
      return (p[i] * 77 + p[i + 1] * 150 + p[i + 2] * 29) >> 8;
    }
    final (rx, ry) = _source(x, y);
    return this.y![ry * yRowStride + rx];
  }

  /// A small picture of the luma inside [region]: [cols] by [rows] cells, each
  /// the average of a few samples of its area. For the steadiness check, which
  /// compares two of them.
  Uint8List signature(FrameRegion region, {int cols = 24, int rows = 32}) {
    final out = Uint8List(cols * rows);
    final x0 = region.left * width;
    final y0 = region.top * height;
    final cw = (region.right - region.left) * width / cols;
    final ch = (region.bottom - region.top) * height / rows;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        var sum = 0;
        for (var j = 0; j < 3; j++) {
          for (var i = 0; i < 3; i++) {
            final px = (x0 + (c + (i + 0.5) / 3) * cw).floor().clamp(
              0,
              width - 1,
            );
            final py = (y0 + (r + (j + 0.5) / 3) * ch).floor().clamp(
              0,
              height - 1,
            );
            sum += lumaAt(px, py);
          }
        }
        out[r * cols + c] = sum ~/ 9;
      }
    }
    return out;
  }

  /// The upright pixels inside [region] as RGBA, opaque, scaled (nearest) so
  /// the longer side is [maxSide] (not enlarged beyond the source). Synchronous
  /// and heavy for a big region: call it from an isolate.
  RgbaImage crop(FrameRegion region, {required int maxSide}) {
    final sx0 = (region.left * width).floor().clamp(0, width - 1);
    final sy0 = (region.top * height).floor().clamp(0, height - 1);
    final sx1 = (region.right * width).ceil().clamp(sx0 + 1, width);
    final sy1 = (region.bottom * height).ceil().clamp(sy0 + 1, height);
    final srcW = sx1 - sx0;
    final srcH = sy1 - sy0;
    final scale = srcW > srcH ? maxSide / srcW : maxSide / srcH;
    final k = scale < 1 ? scale : 1.0;
    final outW = (srcW * k).round().clamp(1, srcW);
    final outH = (srcH * k).round().clamp(1, srcH);
    final out = Uint8List(outW * outH * 4);
    final image = rgba;
    for (var oy = 0; oy < outH; oy++) {
      final uy = sy0 + ((oy + 0.5) * srcH / outH).floor();
      for (var ox = 0; ox < outW; ox++) {
        final ux = sx0 + ((ox + 0.5) * srcW / outW).floor();
        final o = (oy * outW + ox) * 4;
        if (image != null) {
          final i = (uy * image.width + ux) * 4;
          out[o] = image.pixels[i];
          out[o + 1] = image.pixels[i + 1];
          out[o + 2] = image.pixels[i + 2];
        } else {
          _yuvPixel(ux, uy, out, o);
        }
        out[o + 3] = 255;
      }
    }
    return RgbaImage(outW, outH, out);
  }

  /// Writes the colour of the upright pixel [x], [y] to `out[o..o+2]`
  /// (BT.601, full range).
  void _yuvPixel(int x, int y, Uint8List out, int o) {
    final (rx, ry) = _source(x, y);
    final luma = this.y![ry * yRowStride + rx];
    final ci = (ry >> 1) * uvRowStride + (rx >> 1) * uvPixelStride;
    final cb = (ci < u!.length ? u![ci] : 128) - 128;
    final cr = (ci < v!.length ? v![ci] : 128) - 128;
    out[o] = (luma + 1.402 * cr).round().clamp(0, 255);
    out[o + 1] = (luma - 0.344136 * cb - 0.714136 * cr).round().clamp(0, 255);
    out[o + 2] = (luma + 1.772 * cb).round().clamp(0, 255);
  }
}
