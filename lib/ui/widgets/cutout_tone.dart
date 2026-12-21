import 'dart:ui' show ColorFilter;

import '../../theme/app_theme.dart';

/// The colour matrix (4 by 5, 0 to 255 scale, as [ColorFilter.matrix]) of a
/// baked mug cut-out, or null for none (a mug the user owns, by day).
///
/// A mug that is not owned (the wishlist too) is greyed: [BookTokens.cutoutGrey]
/// of its colour is taken out (towards its luminance) and [BookTokens.cutoutFade]
/// of the result is faded toward the paper tone. At [dark] the whole picture is
/// then multiplied by [BookTokens.cutoutNightTint], so the pale paper does not
/// glow on the night page; with [china] (cut close, no paper) by the lighter and
/// warmer [BookTokens.chinaNightTint]. The alpha row is the identity: the cut stays as
/// baked.
List<double>? cutoutMatrix({
  required bool owned,
  required bool dark,
  bool china = false,
}) {
  if (owned && !dark) return null;
  const lum = [0.2126, 0.7152, 0.0722];
  final grey = owned ? 0.0 : BookTokens.cutoutGrey;
  final fade = owned ? 0.0 : BookTokens.cutoutFade;
  final tone = BookTokens.cutoutFadeTone;
  final fadeTone = [tone.r * 255, tone.g * 255, tone.b * 255];
  final night = china ? BookTokens.chinaNightTint : BookTokens.cutoutNightTint;
  final tint = dark ? [night.r, night.g, night.b] : const [1.0, 1.0, 1.0];
  final m = <double>[];
  for (var row = 0; row < 3; row++) {
    final k = (1 - fade) * tint[row];
    for (var col = 0; col < 3; col++) {
      final mix = grey * lum[col] + (row == col ? 1 - grey : 0);
      m.add(mix * k);
    }
    m
      ..add(0)
      ..add(fade * fadeTone[row] * tint[row]);
  }
  return [...m, 0, 0, 0, 1, 0];
}

final Map<(bool, bool, bool), ColorFilter?> _filters = {};

/// The [ColorFilter] for [cutoutMatrix], made once for each case.
/// One filter on the image paint: no layer.
ColorFilter? cutoutFilter({
  required bool owned,
  required bool dark,
  bool china = false,
}) => _filters.putIfAbsent((owned, dark, china), () {
  final m = cutoutMatrix(owned: owned, dark: dark, china: china);
  return m == null ? null : ColorFilter.matrix(m);
});
