import 'package:flutter/foundation.dart';

/// The icons of the pencil set (Set B2 of the icon prototypes).
enum PencilGlyph {
  overview,
  settings,
  wishlistOutline,
  wishlistFilled,
  owned,
  back,
  forward,
  search,
  sort,
  filter,
  mug,
  lock,
  shuffle,
  plus,
  minus,

  /// The empty circle: the off state that pairs with [owned] as a radio on.
  radioOff,

  /// A fingertip pressing down, with two ripple arcs under it: press and hold.
  touch,

  /// A camera: a body with a viewfinder bump and a round lens.
  camera,
}

/// A colour slot of a pencil icon. The painter maps each slot to a theme colour.
enum PencilHue { ink, cottage, lavender, lamp, heart, cream }

/// One stroked path layer of an icon on the 24 by 24 grid.
///
/// [ops] is flat path data: an opcode (0 move, 1 line, 2 quadratic, 3 cubic,
/// 4 close) followed by its coordinates. It is made by
/// `tools/icons/gen_icons.py` and never parsed from text.
@immutable
class PencilStroke {
  const PencilStroke(this.hue, this.width, this.alpha, this.ops);

  final PencilHue hue;

  /// Stroke width on the 24 by 24 grid.
  final double width;

  /// Opacity from 0 to 1.
  final double alpha;
  final List<double> ops;
}

/// The two drawings of one icon: [small] for sizes under 40 logical pixels
/// (a bold outline and a few bold hatch strokes) and [rich] from 40 up (a
/// finer hatch and a second hue layered on top).
@immutable
class PencilDrawing {
  const PencilDrawing({required this.small, required this.rich});

  final List<PencilStroke> small;
  final List<PencilStroke> rich;
}
