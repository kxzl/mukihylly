import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../logic/mask_rings.dart';
import '../../logic/rgba_image.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil_painters.dart' show paintDashes;

/// The outline of a cut-out picture, in shares of its square ([maskRings]).
typedef PictureRings = List<List<Offset>>;

/// The outline of the cut-out [image] with the hole in its handle, read from
/// every few pixels.
PictureRings ringsOfPixels(RgbaImage image) {
  const most = _PictureRingsBuilderState._pixels;
  final longest = math.max(image.width, image.height);
  if (longest <= most) {
    return maskRings(image.pixels, image.width, image.height);
  }
  final w = math.max(1, image.width * most ~/ longest);
  final h = math.max(1, image.height * most ~/ longest);
  final small = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      small[(y * w + x) * 4 + 3] = image.alphaAt(
        (x + .5) * image.width ~/ w,
        (y + .5) * image.height ~/ h,
      );
    }
  }
  return maskRings(small, w, h);
}

/// Finds the outline of the cut-out [image] and builds with it: null while it
/// is not known yet, empty for a picture that is opaque to its edges, and
/// `failed` for one that cannot be read.
class PictureRingsBuilder extends StatefulWidget {
  const PictureRingsBuilder({
    super.key,
    required this.image,
    this.large = false,
    this.holes = true,
    required this.builder,
  });

  /// Null for nothing to look for: the outline is empty at once.
  final ImageProvider? image;

  /// For a picture drawn large: the outline is read more finely.
  final bool large;

  /// Also the inside of a mug's handle.
  final bool holes;

  final Widget Function(
    BuildContext context,
    PictureRings? rings, {
    required bool failed,
  })
  builder;

  @override
  State<PictureRingsBuilder> createState() => _PictureRingsBuilderState();
}

class _PictureRingsBuilderState extends State<PictureRingsBuilder> {
  /// The outlines read so far, by picture and size. A few points each.
  static final Map<
    (ImageProvider, bool),
    ({PictureRings all, PictureRings outer})
  >
  _known = {};
  static const int _knownMost = 300;

  /// The side the picture is decoded at to find its outline.
  static const int _pixels = 128, _pixelsLarge = 192;

  ImageProvider? _source;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
    _read,
    onError: (_, _) => _finish(null),
  );

  static const ({PictureRings all, PictureRings outer}) _none = (
    all: [],
    outer: [],
  );
  ({PictureRings all, PictureRings outer})? _rings = _none;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(PictureRingsBuilder old) {
    super.didUpdateWidget(old);
    if (old.large != widget.large) _source = null;
    _look();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  void _look() {
    final image = widget.image;
    if (image == _source) return;
    _source = image;
    _failed = false;
    _stream?.removeListener(_listener);
    _stream = null;
    _rings = image == null ? _none : _known[(image, widget.large)];
    if (_rings != null) return;
    final pixels = widget.large ? _pixelsLarge : _pixels;
    _stream = ResizeImage(
      image!,
      width: pixels,
      height: pixels,
      policy: ResizeImagePolicy.fit,
    ).resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  Future<void> _read(ImageInfo info, bool _) async {
    final source = _source;
    final image = info.image;
    final int width = image.width, height = image.height;
    ByteData? data;
    try {
      data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    } finally {
      info.dispose();
    }
    if (!mounted || source != _source) return;
    _finish(
      data == null ? null : maskRings(data.buffer.asUint8List(), width, height),
    );
  }

  void _finish(PictureRings? found) {
    if (!mounted) return;
    final source = _source;
    final rings = found == null ? null : (all: found, outer: outerRings(found));
    if (rings != null && source != null) {
      if (_known.length >= _knownMost) _known.clear();
      _known[(source, widget.large)] = rings;
    }
    setState(() {
      _rings = rings ?? _none;
      _failed = rings == null;
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    widget.holes ? _rings?.all : _rings?.outer,
    failed: _failed,
  );
}

/// The firm line of the Clear look round the cut-out [image], over it in the
/// same square of [side]: white china shows on white paper and a black mug on
/// black. Nothing for a picture with no edge of its own.
class PictureEdge extends StatelessWidget {
  const PictureEdge({
    super.key,
    required this.image,
    required this.side,
    required this.child,
  });

  final ImageProvider image;
  final double side;

  /// The picture.
  final Widget child;

  @override
  Widget build(BuildContext context) => PictureRingsBuilder(
    image: image,
    large: side >= PictureEdgePainter.large,
    builder: (context, rings, {required failed}) => CustomPaint(
      foregroundPainter: PictureEdgePainter(
        rings ?? const [],
        context.pencil.colors.ink,
      ),
      child: child,
    ),
  );
}

/// A whole line along [rings], over the picture they were read from. The box is
/// the picture's own, or a square with the picture in the middle.
class PictureEdgePainter extends CustomPainter {
  const PictureEdgePainter(this.rings, this.color);

  /// From this side on the line is a little thicker.
  static const double large = 120;

  final PictureRings rings;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.longestSide;
    final origin = Offset(size.width - side, size.height - side) / 2;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = side >= large ? 3 : 2.2
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    for (final ring in rings) {
      canvas.drawPath(
        Path()..addPolygon([for (final p in ring) origin + p * side], true),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(PictureEdgePainter old) =>
      old.color != color || !_sameRings(old.rings, rings);
}

/// Dashed pencil lines along the closed [rings].
class DashedRingsPainter extends CustomPainter {
  const DashedRingsPainter(this.rings, this.color, {this.strong = false});

  /// A thick black line in place of the pencil dashes.
  final bool strong;

  final PictureRings rings;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, ring) in rings.indexed) {
      paintDashes(
        canvas,
        ring,
        color,
        alpha: strong ? 1 : HomeBookTokens.missingLine,
        width: strong ? 3 : 1.7,
        seed: 11 + i,
      );
    }
  }

  @override
  bool shouldRepaint(DashedRingsPainter old) =>
      old.color != color ||
      old.strong != strong ||
      !_sameRings(old.rings, rings);
}

bool _sameRings(PictureRings a, PictureRings b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].length != b[i].length || a[i].first != b[i].first) return false;
  }
  return true;
}
