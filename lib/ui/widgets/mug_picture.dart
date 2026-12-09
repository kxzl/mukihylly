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
/// [PencilMug] instead of the flat placeholder, for a mug that stands on a
/// kit card. Its colour comes from its series (art pass 2, decision O; see
/// [seriesSlot]), its shape and pattern from its id. A row of mugs
/// passes [placeholderSlots] of the row, so two neighbours never share a
/// colour.
class MugPicture extends StatefulWidget {
  const MugPicture({
    super.key,
    required this.mug,
    required this.size,
    this.pencilPlaceholder = false,
    this.placeholderSlot,
  });

  /// How many placeholder colours there are ([placeholderColors]).
  static const int placeholderColorCount = 6;

  /// The placeholder colours of [colors], in slot order. Take [colors] from
  /// `context.pencil.colors` (see [PencilMug]).
  static List<Color> placeholderColors(AppColors colors) => [
    colors.cottage,
    colors.spruce,
    colors.lavender,
    colors.lamp,
    colors.heart,
    colors.pencil,
  ];

  /// The colour slot of [mug] on its own: one per series (by the series
  /// name), so a series reads as one family; by id for a mug with no series.
  static int seriesSlot(Mug mug) {
    final series = mug.series?.trim().toLowerCase();
    final key = series == null || series.isEmpty ? mug.id : 'series:$series';
    return pencilHashText(key) % placeholderColorCount;
  }

  /// The colour slots of [mugs] side by side (one plank, or a list from top
  /// to bottom): each mug's series slot, stepped on to the next colour when
  /// the mug before it has the same one. Pass `slots[i]` as
  /// [placeholderSlot] of mug `i`. Compute it from the whole plank or the
  /// whole sorted list, once per change of that list, never from the rows
  /// a lazy list happens to build: a mug's colour depends on the mug before
  /// it, so a partial window would change colours on scroll.
  static List<int> placeholderSlots(List<Mug> mugs) {
    final slots = <int>[];
    for (final mug in mugs) {
      var slot = seriesSlot(mug);
      if (slots.isNotEmpty && slots.last == slot) {
        slot = (slot + 1) % placeholderColorCount;
      }
      slots.add(slot);
    }
    return slots;
  }

  final Mug mug;

  /// The placeholder colour slot from [placeholderSlots] of the row, or null
  /// for the mug's own series slot.
  final int? placeholderSlot;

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
    return _PlaceholderMug(
      mugId: widget.mug.id,
      slot: widget.placeholderSlot ?? MugPicture.seriesSlot(widget.mug),
      size: widget.size,
    );
  }
}

/// The cut-paper mug of a mug with no picture, in the colour of [slot]; the
/// same mug always gets the same shape and pattern.
class _PlaceholderMug extends StatelessWidget {
  const _PlaceholderMug({
    required this.mugId,
    required this.slot,
    required this.size,
  });

  final String mugId;
  final int slot;
  final double size;

  @override
  Widget build(BuildContext context) {
    // The snapped palette, never `appColors`: that one blends through the
    // theme fade and would record a new picture every frame.
    final colors = MugPicture.placeholderColors(context.pencil.colors);
    final h = pencilHashText(mugId);
    return SizedBox.square(
      dimension: size,
      child: PencilMug(
        color: colors[slot % colors.length],
        shape: PencilMugShape.values[(h ~/ 7) % PencilMugShape.values.length],
        pattern:
            PencilMugPattern.values[(h ~/ 31) % PencilMugPattern.values.length],
      ),
    );
  }
}
