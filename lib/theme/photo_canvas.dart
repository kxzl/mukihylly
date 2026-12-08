/// The one canvas every normalized mug picture is drawn on: the size, the
/// margins, the exposure target and the soft shadow, as named numbers.
///
/// These are the numbers `lib/logic/normalize_photo.dart` uses for the user's
/// own photos. The maintainer gives the same numbers to the catalog tool for
/// the image pack, so a user photo and a catalog picture look alike (same
/// size, same margin, same shadow). Change a number here and the pack must be
/// rebuilt with it.
abstract final class PhotoCanvas {
  /// Width and height of the saved picture, in pixels.
  static const int size = 384;

  /// Empty border on every side, in pixels. The mug fits in what is left, so a
  /// wide mug and a tall mug have the same margin on the side that limits them.
  /// The shadow is drawn inside the bottom margin.
  static const int margin = 40;

  /// Alpha (0 to 255) above which a pixel counts as part of the mug when the
  /// cutout is cropped to its bounding box.
  static const int alphaThreshold = 32;

  /// A hole in the mug (a glare spot the cutout missed) is filled when it is no
  /// larger than this share of the mug's bounding box. The gap inside the
  /// handle is bigger, so it stays open.
  static const double maxHoleShare = 0.015;

  /// Mean brightness (0 to 1) the mid-tone pixels of the mug move toward.
  static const double targetLuma = 0.55;

  /// The exposure gain stays between these, so a very dark photo is lifted only
  /// so far and a mug is never blown out.
  static const double minExposureGain = 0.7;
  static const double maxExposureGain = 1.6;

  /// A mug that already has real whites (its 95th percentile brightness is at
  /// least this) is never darkened: a white mug stays white.
  static const double keepWhiteAbove = 0.88;

  /// The colour cast correction of each channel stays within this share, so a
  /// red mug stays red.
  static const double maxWhiteBalanceShift = 0.08;

  /// The brightest share of the mug's pixels is ignored when the mid-tones are
  /// measured (glare and clipped highlights).
  static const double glareShare = 0.03;

  /// Pixels darker than this (0 to 1) are not mid-tones either.
  static const double shadowLuma = 0.12;

  /// The soft shadow under the mug: its colour, its strongest opacity (0 to 1),
  /// the half-width as a share of the mug width, the half-height as a share of
  /// the mug width (at most [shadowMaxHalfHeight] pixels), and the share of
  /// the ellipse (from its middle outward) that stays at full strength before
  /// the fade to nothing.
  static const int shadowColor = 0x2A2530;
  static const double shadowOpacity = 0.30;
  static const double shadowHalfWidth = 0.5;
  static const double shadowHalfHeight = 0.1;
  static const double shadowMaxHalfHeight = 28;
  static const double shadowCore = 0.3;
}
