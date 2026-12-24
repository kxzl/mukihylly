import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../logic/mask_rings.dart';
import '../../models/mug.dart';
import '../../theme/app_theme.dart';
import '../catalog_images_scope.dart';
import '../catalog_scope.dart';
import '../pencil/pencil.dart';
import '../pencil/pencil_geometry.dart' show contourPolygons;
import '../pencil/pencil_painters.dart' show MugPainter, paintDashes;
import 'mug_picture.dart';

/// A mug the user does not have, in its own place on the page of its series:
/// the catalog picture, pale, with a dashed line round it (owner decision
/// 2026-12-22). The line follows the mug; round a plain photo it follows the
/// print card. A mug with no picture is only the dashed line of its pencil mug.
///
/// It takes the room of a [MugPicture] of the same [size], so nothing moves
/// when the mug is marked. Decoration: the caller says the name.
class MissingMug extends StatefulWidget {
  const MissingMug({
    super.key,
    required this.mug,
    required this.size,
    this.slotRoom = PencilPopUp.mugSlotRoom,
  }) : edge = false;

  /// Only a firm line round the picture of a mug the user has, to lay over it
  /// (the clear look: white china on white paper).
  const MissingMug.edge({
    super.key,
    required this.mug,
    required this.size,
    this.slotRoom = PencilPopUp.mugSlotRoom,
  }) : edge = true;

  final bool edge;

  /// Room under a cut-out for its slot line. 0 on a plank whose mugs stand
  /// in no slot (Overview), so the missing ones stand like the others.
  final double slotRoom;

  final Mug mug;

  /// Width and height of the frame.
  final double size;

  @override
  State<MissingMug> createState() => _MissingMugState();
}

/// The outline of a picture, in shares of its square ([maskRings]).
typedef _Rings = List<List<Offset>>;

class _MissingMugState extends State<MissingMug> {
  /// The outlines read so far, by picture. A few points each.
  static final Map<ImageProvider, _Rings> _known = {};
  static const int _knownMost = 300;

  /// The side the picture is decoded at to find its outline.
  static const int _pixels = 128;

  ImageProvider? _source;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
    _read,
    onError: (_, _) => _finish(null),
  );

  /// Null until the outline is known.
  _Rings? _rings;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(MissingMug old) {
    super.didUpdateWidget(old);
    if (old.mug != widget.mug) _look();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  void _look() {
    final source = mugSourceOf(context, widget.mug);
    final image = source.image;
    if (image == _source) return;
    _source = image;
    _failed = false;
    _stream?.removeListener(_listener);
    _stream = null;
    // A plain photo is opaque to its edges: nothing to look for.
    _rings = image == null || !source.cutout ? const [] : _known[image];
    if (_rings != null) return;
    _stream = ResizeImage(
      image!,
      width: _pixels,
      height: _pixels,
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
      data == null
          ? null
          : outerRings(maskRings(data.buffer.asUint8List(), width, height)),
    );
  }

  void _finish(_Rings? rings) {
    if (!mounted) return;
    final source = _source;
    if (rings != null && source != null) {
      if (_known.length >= _knownMost) _known.clear();
      _known[source] = rings;
    }
    setState(() {
      _rings = rings ?? const [];
      _failed = rings == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final source = mugSourceOf(context, widget.mug);
    final image = _failed ? null : source.image;
    if (widget.edge && (image == null || !source.cutout)) {
      return const SizedBox.shrink();
    }
    if (image == null) {
      final catalog = CatalogScope.of(context).catalog;
      return _dashed(
        contourPolygons(
          MugPainter.edgeOf(
            MugPicture.shapeOf(widget.mug, catalog),
            Size.square(size),
          ),
          step: 1.2,
        ),
      );
    }
    // Where the same picture is on a mug the user has (`MugImage`).
    final rings = _rings;
    final Rect box;
    final List<List<Offset>> lines;
    if (source.cutout) {
      final side = size - widget.slotRoom;
      box = Rect.fromLTWH((size - side) / 2, 0, side, side);
      lines = [
        for (final ring in rings ?? const <List<Offset>>[])
          [for (final p in ring) box.topLeft + p * side],
      ];
    } else {
      box = PencilMugPrint.photoRect(size);
      lines = [];
    }
    if (widget.edge) return _dashed(lines);
    final pixels = (box.longestSide * MediaQuery.devicePixelRatioOf(context))
        .ceil();
    return _dashed(
      // A picture with no edge of its own gets the dashed line of a card.
      lines.isEmpty && rings != null
          ? contourPolygons(
              Path()..addRRect(
                RRect.fromRectAndRadius(
                  box.inflate(2),
                  const Radius.circular(4),
                ),
              ),
              step: 1.2,
            )
          : lines,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          box.left,
          box.top,
          size - box.right,
          size - box.bottom,
        ),
        child: Image(
          image: ResizeImage(
            image,
            width: pixels,
            height: pixels,
            policy: ResizeImagePolicy.fit,
          ),
          // On the image paint itself: no layer.
          opacity: AlwaysStoppedAnimation(
            context.pencil.clear.on ? .5 : HomeBookTokens.missingPale,
          ),
          fit: BoxFit.contain,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    );
  }

  Widget _dashed(List<List<Offset>> lines, {Widget? child}) => RepaintBoundary(
    child: SizedBox.square(
      dimension: widget.size,
      child: CustomPaint(
        foregroundPainter: DashedRingsPainter(
          lines,
          context.pencil.colors.ink,
          strong: context.pencil.clear.on,
          solid: widget.edge,
        ),
        child: child,
      ),
    ),
  );
}

/// Dashed pencil lines along the closed [rings].
class DashedRingsPainter extends CustomPainter {
  const DashedRingsPainter(
    this.rings,
    this.color, {
    this.strong = false,
    this.solid = false,
  });

  /// A whole line in place of dashes.
  final bool solid;

  /// A thick black line in place of the pencil dashes.
  final bool strong;

  final List<List<Offset>> rings;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (solid) {
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round
        ..color = color;
      for (final ring in rings) {
        canvas.drawPath(Path()..addPolygon(ring, true), line);
      }
      return;
    }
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
      old.solid != solid ||
      !_same(old.rings, rings);

  static bool _same(List<List<Offset>> a, List<List<Offset>> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].length != b[i].length || a[i].first != b[i].first) return false;
    }
    return true;
  }
}
