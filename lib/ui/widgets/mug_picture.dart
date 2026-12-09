// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../data/photo_store.dart';
import '../../models/collection_entry.dart';
import '../capture_scope.dart';
import '../collection_scope.dart';
import '../../models/mug.dart';
import '../../theme/app_theme.dart';
import '../catalog_images_scope.dart';
import '../pencil/pencil.dart';
import 'catalog_mug_image.dart';
import 'mug_image.dart';

/// The picture of one mug in a square frame: the user's own photo when the mug
/// is owned and has one, else the catalog picture, else the placeholder (see
/// [CatalogMugImage]).
/// A wishlist mug keeps its photo file, but shows the catalog picture.
///
/// It listens to the collection itself and rebuilds only when the photo of its
/// own mug changes, so one new photo does not rebuild the other tiles. The
/// photo is decoded at the size it is drawn ([MugImage] resizes it).
///
/// With [pencilPlaceholder] a mug that has no picture shows a cut-paper
/// [PencilMug] (colour, shape and pattern from its id) instead of the flat
/// placeholder, for a mug that stands on a kit card.
class MugPicture extends StatefulWidget {
  const MugPicture({
    super.key,
    required this.mug,
    required this.size,
    this.pencilPlaceholder = false,
  });

  final Mug mug;

  /// True to draw a [PencilMug] where there is no picture.
  final bool pencilPlaceholder;

  /// Width and height of the frame, in logical pixels.
  final double size;

  @override
  State<MugPicture> createState() => _MugPictureState();
}

class _MugPictureState extends State<MugPicture> {
  CollectionStore? _store;
  (String, int)? _photo;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = CollectionScope.storeOf(context);
    if (!identical(store, _store)) {
      _store?.removeListener(_changed);
      _store = store..addListener(_changed);
    }
    _photo = _read(store.value.entryOf(widget.mug.id));
  }

  @override
  void didUpdateWidget(MugPicture old) {
    super.didUpdateWidget(old);
    if (old.mug.id != widget.mug.id) {
      _photo = _read(_store?.value.entryOf(widget.mug.id));
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_changed);
    super.dispose();
  }

  /// The photo path and revision that count, or null: only an owned mug shows
  /// its photo.
  (String, int)? _read(CollectionEntry? entry) {
    final path = entry?.photo;
    if (entry == null || path == null || entry.mark != Mark.owned) return null;
    return (path, entry.photoAt ?? 0);
  }

  void _changed() {
    final next = _read(_store!.value.entryOf(widget.mug.id));
    if (next != _photo) setState(() => _photo = next);
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    final services = CaptureScope.of(context);
    final ImageProvider? own = photo == null || services == null
        ? null
        : PhotoFileImage(services.photos.file(photo.$1), photo.$2);
    if (!widget.pencilPlaceholder) {
      return CatalogMugImage(mug: widget.mug, size: widget.size, own: own);
    }
    final image =
        CatalogImagesScope.maybeOf(context)?.forMug(widget.mug, own: own) ??
        own;
    if (image != null) return MugImage(image: image, size: widget.size);
    return _PlaceholderMug(mugId: widget.mug.id, size: widget.size);
  }
}

/// The cut-paper mug of a mug with no picture: the same mug always gets the
/// same colour, shape and pattern, so a shelf of them reads as different mugs.
class _PlaceholderMug extends StatelessWidget {
  const _PlaceholderMug({required this.mugId, required this.size});

  final String mugId;
  final double size;

  @override
  Widget build(BuildContext context) {
    // The snapped palette, never `appColors`: that one blends through the
    // theme fade and would record a new picture every frame.
    final c = context.pencil.colors;
    final colors = [c.cottage, c.spruce, c.lavender, c.lamp, c.heart, c.pencil];
    final h = pencilHashText(mugId);
    return SizedBox.square(
      dimension: size,
      child: PencilMug(
        color: colors[h % colors.length],
        shape: PencilMugShape.values[(h ~/ 7) % PencilMugShape.values.length],
        pattern:
            PencilMugPattern.values[(h ~/ 31) % PencilMugPattern.values.length],
      ),
    );
  }
}
