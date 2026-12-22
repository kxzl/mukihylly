import 'package:flutter/widgets.dart';

import '../data/catalog_images.dart';
import '../data/pack_file.dart' show MugFoot;
import '../models/mug.dart';

/// Gives every screen the source of mug pictures. A widget that reads [maybeOf]
/// rebuilds only when the pack is opened or closed or the kill switch changes,
/// never while a download progresses.
class CatalogImagesScope extends InheritedNotifier<CatalogImages> {
  const CatalogImagesScope({
    super.key,
    required CatalogImages images,
    required super.child,
  }) : super(notifier: images);

  /// The pictures, or null when there is no scope above [context], which
  /// means every mug shows the placeholder.
  static CatalogImages? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<CatalogImagesScope>()
      ?.notifier;
}

/// What a mug picture draws: [image] (null for the placeholder) and whether it
/// is a baked cut-out, drawn bare. [foot] is set when it is cut close to the
/// china: the app then draws the shadow under it.
typedef MugSource = ({ImageProvider? image, bool cutout, MugFoot? foot});

/// Picks the source of [mug]'s picture: [own] (the user's photo) if given, else
/// the catalog picture, else none. [ownCutout] says the photo is already a
/// cut-out (the collection entry's flag); the catalog picture says so in its
/// pack entry ([CatalogImages.isCutout]). Reads nothing from disk.
MugSource mugSourceOf(
  BuildContext context,
  Mug mug, {
  ImageProvider? own,
  bool ownCutout = false,
}) {
  final images = CatalogImagesScope.maybeOf(context);
  final image = images?.forMug(mug, own: own) ?? own;
  if (image == null) return (image: null, cutout: false, foot: null);
  return (
    image: image,
    cutout: own != null ? ownCutout : (images?.isCutout(mug) ?? false),
    foot: own != null ? null : images?.footOf(mug),
  );
}
