/// Every number of the style C paper cut-out look, as the Dart bake
/// ([bakeStyleC]) reads them.
///
/// The master table is `StyleC` in `tools/photos/cutout.py`, with its table in
/// `tools/photos/README.md`. This class carries the same values under the same
/// names (snake_case there, camelCase here); change a number in all three
/// places together. `test/logic/cutout_style_test.dart` reads the Python file
/// and fails when a value differs. Lengths are in output (512 px) units.
///
/// Not carried over: the Python background removal (`white_thresh`,
/// `hole_*`, `min_background_frac`, `alpha_present_frac`, `matte_*`,
/// `crop_pad_px`) and `webp_quality`. On the phone the subject segmenter gives
/// the mask, and the file is a PNG.
abstract final class StyleC {
  /// Output size in px, always square.
  static const int outSize = 512;

  // Mask sanity: a cut that cannot be a whole mug is not baked (the flow keeps
  // the print-card photo). Same limits as `check_mask` in the Python tool.
  static const double maxBorderTouchFrac = 0.02;
  static const double minAreaFrac = 0.03;
  static const double maxAreaFrac = 0.90;
  static const double maxAspect = 4.0;

  // Placement.
  static const int mugSize = 436;
  static const double footGapPx = 35.0;

  // Loose scissor cut.
  static const double marginPx = 25.0;
  static const double wobblePx = 6.5;
  static const double simplifyPx = 5.5;
  static const double vertexJitterPx = 1.3;
  static const int snips = 6;
  static const double snipLenPx = 80.0;
  static const double fibreJitterPx = 0.7;
  static const double closePx = 7.0;
  static const double keepRimPx = 3.0;

  // Paper.
  static const (int, int, int) paper = (233, 225, 207);
  static const double grain = 3.4;
  static const int fibres = 40;

  // Edges.
  static const double rimPx = 3.2;
  static const (int, int, int) rimColour = (248, 244, 233);
  static const double rimGap = 0.55;
  static const double linePx = 1.3;
  static const (int, int, int) lineColour = (92, 90, 98);
  static const double lineAlpha = 0.6;

  // Shadow: flat, never blurred, one fixed ink alpha (owner decision D4).
  static const double shadowDx = 5.0;
  static const double shadowDy = 7.0;
  static const (int, int, int) shadowColour = (46, 40, 56);
  static const double shadowAlpha = 0.38;
}
