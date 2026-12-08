import 'dart:typed_data';

/// A picture as plain pixels: 4 bytes per pixel in the order red, green, blue,
/// alpha, not premultiplied, row by row. No `dart:ui`, so it can be built and
/// processed in a background isolate and in a unit test.
class RgbaImage {
  RgbaImage(this.width, this.height, this.pixels)
    : assert(width > 0 && height > 0),
      assert(pixels.length == width * height * 4);

  /// A fully transparent picture.
  RgbaImage.blank(int width, int height)
    : this(width, height, Uint8List(width * height * 4));

  final int width;
  final int height;
  final Uint8List pixels;

  /// The alpha byte of the pixel at [x], [y].
  int alphaAt(int x, int y) => pixels[(y * width + x) * 4 + 3];
}
