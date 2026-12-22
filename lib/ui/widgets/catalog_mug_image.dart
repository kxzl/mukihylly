import 'package:flutter/widgets.dart';

import '../../models/mug.dart';
import '../catalog_images_scope.dart';
import 'mug_image.dart';

/// The picture of [mug] in a square of [size]: [own] (the user's photo) if
/// given, else its pack entry if there is one and catalog pictures are on,
/// else the placeholder. It reads nothing itself:
/// the provider reads the entry only when the image is built, so a list that
/// builds only the visible tiles reads only their pictures.
class CatalogMugImage extends StatelessWidget {
  const CatalogMugImage({
    super.key,
    required this.mug,
    required this.size,
    this.own,
    this.ownCutout = false,
    this.greyed = false,
    this.print = false,
  });

  /// True when the mug is not owned: a catalog cut-out is then greyed out
  /// ([MugImage.greyed]). The own photo is never greyed.
  final bool greyed;

  /// True when [own] is already a baked paper cut-out (drawn bare).
  final bool ownCutout;

  /// True to set the picture on a small white print on a tab (see
  /// [MugImage.print]).
  final bool print;

  final Mug mug;
  final double size;

  /// The user's own photo of the mug, shown instead of the catalog picture.
  final ImageProvider? own;

  @override
  Widget build(BuildContext context) {
    final source = mugSourceOf(context, mug, own: own, ownCutout: ownCutout);
    return MugImage(
      image: source.image,
      cutout: source.cutout,
      foot: source.foot,
      greyed: greyed && own == null,
      size: size,
      print: print,
    );
  }
}
