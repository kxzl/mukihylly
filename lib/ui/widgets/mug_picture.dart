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
import '../catalog_scope.dart';
import '../../models/catalog.dart';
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
/// kit card. Its colour is its series' ([seriesSlot]); its pattern and
/// shape come from its place in its series ([patternOf], [shapeOf]; owner
/// decision P), read from the catalog in the [CatalogScope] (it rebuilds
/// when the catalog is loaded or replaced). It looks the same
/// on every screen.
class MugPicture extends StatefulWidget {
  const MugPicture({
    super.key,
    required this.mug,
    required this.size,
    this.pencilPlaceholder = false,
    this.dieCut = false,
    this.placeholder,
    this.colour = false,
  });

  /// How long the drawing takes to change to the picture that just arrived.
  static const Duration arrivalFade = Duration(milliseconds: 300);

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

  /// The place of [mug] among the mugs of its series in [catalog], in name
  /// order (then id), or null for a mug with no series, one not in
  /// [catalog], or no catalog.
  ///
  /// The place gives the look: [patternOf] takes it modulo the four
  /// patterns and [shapeOf] the next digit over the three shapes, so the
  /// first twelve mugs of a series all look different, whatever subset of
  /// them a list shows and in whatever order (year, owned only). The
  /// thirteenth looks like the first. A catalog update that adds a mug
  /// earlier in the name order moves the later mugs of that series on by
  /// one look; the colour never changes.
  static int? seriesRank(Mug mug, Catalog? catalog) =>
      catalog == null ? null : _seriesRanks(catalog)[mug.id];

  /// The shape of [mug]'s placeholder: from its place in its series
  /// ([seriesRank]), or from its id when it has none.
  static PencilMugShape shapeOf(Mug mug, Catalog? catalog) {
    const shapes = PencilMugShape.values;
    final rank = seriesRank(mug, catalog);
    if (rank != null) {
      return shapes[(rank ~/ PencilMugPattern.values.length) % shapes.length];
    }
    return shapes[(pencilHashText(mug.id) ~/ 7) % shapes.length];
  }

  /// The pattern of [mug]'s placeholder: plain, band, dots and stripe in
  /// turn along its series ([seriesRank]), or from its id when it has none.
  static PencilMugPattern patternOf(Mug mug, Catalog? catalog) {
    const patterns = PencilMugPattern.values;
    final rank = seriesRank(mug, catalog);
    if (rank != null) return patterns[rank % patterns.length];
    return patterns[(pencilHashText(mug.id) ~/ 31) % patterns.length];
  }

  static final Expando<Map<String, int>> _ranks = Expando('seriesRanks');

  /// The place of each mug of [catalog] that has a series within it.
  static Map<String, int> _seriesRanks(Catalog catalog) =>
      _ranks[catalog] ??= () {
        final bySeries = <String, List<Mug>>{};
        for (final mug in catalog.mugs) {
          final series = mug.series?.trim().toLowerCase();
          if (series == null || series.isEmpty) continue;
          (bySeries[series] ??= []).add(mug);
        }
        final ranks = <String, int>{};
        for (final mugs in bySeries.values) {
          mugs.sort((a, b) {
            final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
            return byName != 0 ? byName : a.id.compareTo(b.id);
          });
          for (var i = 0; i < mugs.length; i++) {
            ranks[mugs[i].id] = i;
          }
        }
        return ranks;
      }();

  final Mug mug;

  /// True to draw a [PencilMug] where there is no picture.
  final bool pencilPlaceholder;

  /// True for the pop-up look (owner decision D7): the placeholder mug is
  /// cut out along its outline with a white margin, its base in a short slot
  /// line ([PencilMug.dieCut]); a plain picture sits on a small white print
  /// with a 3 dp border, also in a slot line ([PencilMugPrint]). A picture
  /// that is a baked paper cut-out (pack entry or photo flagged `cutout`)
  /// is drawn bare in the footprint of the pencil mug ([MugImage.cutout]),
  /// greyed out unless the mug is owned ([MugImage.greyed]; the wishlist is
  /// not owned).
  /// The whole piece, slot included, fits the square of [size].
  /// It implies [pencilPlaceholder]. In a `StandUp` the die-cut mug or the
  /// print inside hands its outline to the `StandUp`'s flat shadow
  /// (`PaperShadowCast.claim`).
  final bool dieCut;

  /// Drawn in place of the cut-paper placeholder when the mug has no
  /// picture (the Overview keeps its outline mug for a mug not owned).
  /// Only used with [pencilPlaceholder] or [dieCut].
  final WidgetBuilder? placeholder;

  /// True to draw the picture in full colour also for a mug not owned (Not yet
  /// owned, Find and the mug page: people look for a mug by its colour).
  final bool colour;

  /// Width and height of the frame, in logical pixels.
  final double size;

  @override
  State<MugPicture> createState() => _MugPictureState();
}

class _MugPictureState extends State<MugPicture> {
  CollectionStore? _store;
  (String, int, bool)? _photo;
  bool _owned = false;

  /// The last build drew the mug: there was no picture of it.
  bool _drew = false;
  int? _arrivals;

  /// The picture arrived while the drawing stood here.
  bool _arrived = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = CollectionScope.storeOf(context);
    if (!identical(store, _store)) {
      _store?.removeListener(_changed);
      _store = store..addListener(_changed);
    }
    final entry = store.value.entryOf(widget.mug.id);
    _photo = _read(entry);
    _owned = entry?.mark == Mark.owned;
  }

  @override
  void didUpdateWidget(MugPicture old) {
    super.didUpdateWidget(old);
    if (old.mug.id != widget.mug.id) {
      _drew = false;
      _arrived = false;
      final entry = _store?.value.entryOf(widget.mug.id);
      _photo = _read(entry);
      _owned = entry?.mark == Mark.owned;
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_changed);
    super.dispose();
  }

  /// The photo path, revision and cut-out flag that count, or null: only an
  /// owned mug shows its photo.
  (String, int, bool)? _read(CollectionEntry? entry) {
    final path = entry?.photo;
    if (entry == null || path == null || entry.mark != Mark.owned) return null;
    return (path, entry.photoAt ?? 0, entry.photoCutout);
  }

  void _changed() {
    final entry = _store!.value.entryOf(widget.mug.id);
    final next = _read(entry);
    final owned = entry?.mark == Mark.owned;
    if (next != _photo || owned != _owned) {
      setState(() {
        _photo = next;
        _owned = owned;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    final services = CaptureScope.of(context);
    final ImageProvider? own = photo == null || services == null
        ? null
        : PhotoFileImage(services.photos.file(photo.$1), photo.$2);
    final ownCutout = photo?.$3 ?? false;
    if (!widget.pencilPlaceholder && !widget.dieCut) {
      return CatalogMugImage(
        mug: widget.mug,
        size: widget.size,
        own: own,
        ownCutout: ownCutout,
        greyed: !_owned && !widget.colour,
      );
    }
    final source = mugSourceOf(
      context,
      widget.mug,
      own: own,
      ownCutout: ownCutout,
    );
    final image = source.image;
    final arrivals = CatalogImagesScope.maybeOf(context)?.arrivals;
    if (image == null) {
      _arrived = false;
    } else if (_drew && arrivals != _arrivals) {
      _arrived = true;
    }
    _drew = image == null;
    _arrivals = arrivals;
    if (image != null) {
      final picture = MugImage(
        image: image,
        cutout: source.cutout,
        foot: source.foot,
        greyed: !_owned && own == null && !widget.colour,
        size: widget.size,
        print: widget.dieCut,
      );
      if (!_arrived) return picture;
      return _Arrival(
        key: ValueKey(widget.mug.id),
        drawing: _drawing(context),
        picture: picture,
        provider: MugImage.providerFor(
          image,
          size: widget.size,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
          cutout: source.cutout,
          print: widget.dieCut,
          foot: source.foot,
        ),
      );
    }
    return _drawing(context);
  }

  Widget _drawing(BuildContext context) {
    final custom = widget.placeholder;
    if (custom != null) return custom(context);
    return _PlaceholderMug(
      mug: widget.mug,
      slot: MugPicture.seriesSlot(widget.mug),
      size: widget.size,
      dieCut: widget.dieCut,
    );
  }
}

/// The picture coming in over the drawing, once: a short cross-fade on
/// opacity only, started when the picture is decoded. A mug that is not on the
/// screen, and every mug under reduced motion, changes at once.
class _Arrival extends StatefulWidget {
  const _Arrival({
    super.key,
    required this.drawing,
    required this.picture,
    required this.provider,
  });

  final Widget drawing;
  final Widget picture;

  /// What [picture] loads.
  final ImageProvider provider;

  @override
  State<_Arrival> createState() => _ArrivalState();
}

class _ArrivalState extends State<_Arrival>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: MugPicture.arrivalFade,
  );
  late final Animation<double> _out = ReverseAnimation(_fade);
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener((info, _) {
    info.dispose();
    _decoded();
  }, onError: (_, _) => _decoded());
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _fade.addStatusListener((status) {
      if (status.isCompleted && mounted) setState(() => _done = true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    if (!mounted) return;
    final box = context.findRenderObject();
    final seen =
        box is RenderBox &&
        box.hasSize &&
        (box.localToGlobal(Offset.zero) & box.size).overlaps(
          Offset.zero & MediaQuery.sizeOf(context),
        );
    if (!seen ||
        !TickerMode.valuesOf(context).enabled ||
        AppMotion.of(context).reduced) {
      setState(() => _done = true);
      return;
    }
    _stream = widget.provider.resolve(createLocalImageConfiguration(context))
      ..addListener(_listener);
  }

  void _decoded() {
    _stream?.removeListener(_listener);
    _stream = null;
    if (mounted) _fade.forward();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    clipBehavior: Clip.none,
    children: [
      if (!_done)
        FadeTransition(
          key: const ValueKey('arrival-drawing'),
          opacity: _out,
          child: widget.drawing,
        ),
      FadeTransition(
        key: const ValueKey('arrival-picture'),
        opacity: _done ? kAlwaysCompleteAnimation : _fade,
        child: widget.picture,
      ),
    ],
  );
}

/// The cut-paper mug of a mug with no picture: the same colour, shape and
/// pattern on every screen.
class _PlaceholderMug extends StatelessWidget {
  const _PlaceholderMug({
    required this.mug,
    required this.slot,
    required this.size,
    required this.dieCut,
  });

  final Mug mug;
  final int slot;
  final double size;
  final bool dieCut;

  @override
  Widget build(BuildContext context) {
    // The snapped palette, never `appColors`: that one blends through the
    // theme fade and would record a new picture every frame.
    final colors = MugPicture.placeholderColors(context.pencil.colors);
    final catalog = context
        .dependOnInheritedWidgetOfExactType<CatalogScope>()
        ?.notifier
        ?.value
        .catalog;
    return SizedBox.square(
      dimension: size,
      child: PencilMug(
        color: colors[slot % colors.length],
        shape: MugPicture.shapeOf(mug, catalog),
        pattern: MugPicture.patternOf(mug, catalog),
        dieCut: dieCut,
      ),
    );
  }
}
