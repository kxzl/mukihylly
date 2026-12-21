import 'dart:math' as math;
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../book/paper_shadow.dart';
import 'pencil_cache.dart';
import 'pencil_geometry.dart';
import 'pencil_grain.dart';
import 'pencil_line.dart';
import 'pencil_painters.dart';

part 'pencil_whimsy.dart';
part 'pencil_whimsy_pets.dart';

typedef _T = PencilTokens;

/// Cut-paper pieces of the pop-up book drawn from several plates: the
/// critters and the frame trees. Each is made of coloured plates (scissor
/// cut, off register, hatched on the shade side), a white die-cut margin
/// round the whole piece, and a thin pencil line round the margin. Our own
/// shapes. The piece fits the box it is given, standing on the foot of it.
abstract class _CutArtPainter extends PencilPiecePainter {
  _CutArtPainter(super.style, {required this.seed});

  final int seed;

  @override
  double get bucket => _T.sizeBucket;

  /// The box of the drawing the shapes are made in: every plate, the die-cut
  /// silhouette and the drawn details lie inside it.
  Rect get design;

  /// The die-cut margin of the piece, in dp.
  double get margin => PencilPopUp.dieCutMargin;

  /// Extra room kept under the drawing for a foot (a tab and a slot).
  double get foot => 0;

  /// Where the design box goes in the box of [size]: scaled to fit inside
  /// the margin, centred across, standing on the foot.
  (double, Offset) fit(Size size) {
    final room = Size(size.width - 2 * margin, size.height - 2 * margin - foot);
    final k = math.min(room.width / design.width, room.height / design.height);
    return (
      k,
      Offset(
        (size.width - design.width * k) / 2 - design.left * k,
        size.height - margin - foot - design.bottom * k,
      ),
    );
  }

  /// A path in design units as a path in the box of [size].
  Path place(Path p, Size size) {
    final (k, o) = fit(size);
    return p.transform(
      (Matrix4.identity()
            ..translateByDouble(o.dx, o.dy, 0, 1)
            ..scaleByDouble(k, k, 1, 1))
          .storage,
    );
  }

  /// A point in design units as a point in the box of [size].
  Offset at(double x, double y, Size size) {
    final (k, o) = fit(size);
    return Offset(o.dx + x * k, o.dy + y * k);
  }

  /// The die-cut margin of [silhouette], drawn first: paper, grain and a
  /// thin pencil line. Returns its path.
  Path paintMargin(Canvas canvas, Path silhouette) {
    final c = style.colors;
    final cut = dieCutPath(silhouette, margin, seed + 90);
    canvas.drawPath(cut, Paint()..color = c.card);
    PencilGrain.grainIn(canvas, cut, c.ink, style.grainAlpha);
    for (final ring in contourPolygons(cut, step: 1.4)) {
      outline(
        canvas,
        ring,
        width: 1.2,
        seed: seed + 91,
        amp: 0.35,
        twoPasses: false,
        gaps: false,
        alpha: style.lineAlpha * 0.6,
      );
    }
    return cut;
  }

  /// One plate of coloured paper: scissor cut, shifted off register, hatched
  /// on the shade side, with tooth and a pencil line. Returns the polygon.
  List<Offset> plate(
    Canvas canvas,
    Path path,
    Color color,
    int s, {
    bool hatch = true,
    bool smooth = false,
    double jitter = 0.5,
    double lineAlpha = 1,
  }) {
    // A small round piece keeps its curve: scissors would leave 3 facets.
    final poly = smooth
        ? densify(path, step: 1.2)
        : scissorCut(densify(path), seed + s, jitter: jitter);
    final shift = plateShift(seed + s) * 0.7;
    final moved = shiftPolygon(poly, shift);
    final fill = polygonPath(moved);
    canvas.drawPath(fill, Paint()..color = color);
    if (hatch) {
      pencilHatch(
        canvas,
        region: PencilRegion([moved]),
        color: PencilStyle.under(color),
        alpha: style.hatch(_T.hatchAlpha * 0.8),
        spacing: 3.0,
        seed: seed + s + 3,
        minShade: _T.hatchShadeFrom,
        shadeBox: fill.getBounds(),
      );
    }
    PencilGrain.toothIn(
      canvas,
      fill,
      style.toothOn(color),
      style.plateToothCoverage,
    );
    outline(
      canvas,
      poly,
      width: 1.2,
      seed: seed + s + 5,
      amp: 0.35,
      twoPasses: false,
      gaps: false,
      alpha: style.lineAlpha * lineAlpha,
    );
    return poly;
  }

  /// A short free ink stroke along [pts] (a face, a stripe, a bark mark).
  void stroke(
    Canvas canvas,
    List<Offset> pts,
    int s, {
    double width = 1.3,
    double alpha = 1,
    Color? color,
  }) => canvas.drawPath(
    ribbon(
      pts,
      width,
      seed: seed + s,
      startTaper: 2,
      endTaper: 3,
      minF: 0.4,
      pressure: 0.08,
    ),
    Paint()..color = (color ?? style.colors.ink).withValues(alpha: alpha),
  );

  /// A small solid dot of ink (an eye, a nostril).
  void dot(Canvas canvas, Offset c, double r, int s, {Color? color}) =>
      canvas.drawPath(
        polygonPath(blobPolygon(c, r, seed + s, 7)),
        Paint()..color = color ?? style.colors.inkFixed,
      );
}

/// The critters of the pop-up book (owner decision D8): a sleepy tabby cat,
/// a bird that pops in late on a page change and a dog, in our own shapes.
enum PencilCritterKind {
  /// A tabby curled up asleep in a loaf, tail round the front.
  catSleeping,

  /// A tabby sitting up, tail curled out to the side.
  catSitting,

  /// A round bird with a red breast, black cap and grey back, perched.
  bird,

  /// The same bird in mid hop: tilted, wing open, tail up.
  birdHop,

  /// A dog curled up asleep in a loaf, nose on its paws, one floppy ear.
  dogSleeping,

  /// A dog sitting up, two floppy ears, tail on the ground.
  dogSitting,

  /// A hedgehog walking left, quills on its back.
  hedgehog,

  /// A fox head that peeks over an edge: the paper stops at the chin.
  fox,
}

/// A critter in cut paper: plates of coloured paper with a white die-cut
/// margin, hatching on the shade side and a pencil line. One cached picture
/// per kind, size bucket and theme.
class CritterPainter extends _CutArtPainter {
  CritterPainter(
    super.style, {
    required this.kind,
    super.seed = 31,
    this.pose = 0,
  });

  final PencilCritterKind kind;

  /// A key frame of a small move (`PetMove`). 0 is the plain still
  /// picture. Cat sleeping: 1 eyes open, 2 tail flick, 3 ear flick. Bird: 1
  /// head tilt, 2 lean to peck, 3 low peck. Dog sleeping: 1 ear twitch, 2
  /// tail up right, 3 tail up left. Dog sitting: 1 tail out, 2 ear twitch,
  /// 3 tail out the other way. Hedgehog: 1 curled in a ball, 2 nose up. Fox:
  /// 1 eyes shut, ears tipped (a smile).
  final int pose;

  @override
  Object get cacheKey => (style, kind, seed, pose);

  @override
  Rect get design => switch (kind) {
    PencilCritterKind.catSleeping => const Rect.fromLTRB(7, 4, 95.5, 59),
    PencilCritterKind.catSitting => const Rect.fromLTRB(9, 5, 67.5, 79.5),
    PencilCritterKind.bird => const Rect.fromLTRB(1, 9, 47.5, 48),
    PencilCritterKind.birdHop => const Rect.fromLTRB(-4.5, -0.5, 49, 48),
    PencilCritterKind.dogSleeping => const Rect.fromLTRB(4, 4, 98, 59),
    PencilCritterKind.dogSitting => const Rect.fromLTRB(2, 2, 78, 80),
    PencilCritterKind.hedgehog => const Rect.fromLTRB(0, 4, 86, 52),
    PencilCritterKind.fox => const Rect.fromLTRB(0, -2, 70, 46),
  };

  @override
  double get margin => switch (kind) {
    PencilCritterKind.catSleeping ||
    PencilCritterKind.dogSleeping ||
    PencilCritterKind.dogSitting ||
    PencilCritterKind.hedgehog ||
    PencilCritterKind.fox ||
    PencilCritterKind.catSitting => PencilPopUp.dieCutMargin,
    PencilCritterKind.bird ||
    PencilCritterKind.birdHop => PencilPopUp.dieCutMargin - 1,
  };

  static Path _oval(double cx, double cy, double rx, double ry) => Path()
    ..addOval(
      Rect.fromCenter(center: Offset(cx, cy), width: 2 * rx, height: 2 * ry),
    );

  static Path _poly(List<(double, double)> pts) =>
      Path()..addPolygon([for (final (x, y) in pts) Offset(x, y)], true);

  static Path _union(List<Path> parts) =>
      parts.reduce((a, b) => Path.combine(PathOperation.union, a, b));

  /// [p] turned by [angle] radians about the design point ([cx], [cy]).
  static Path _rot(Path p, double cx, double cy, double angle) => p.transform(
    (Matrix4.identity()
          ..translateByDouble(cx, cy, 0, 1)
          ..rotateZ(angle)
          ..translateByDouble(-cx, -cy, 0, 1))
        .storage,
  );

  @override
  Path? draw(Canvas canvas, Size size) => switch (kind) {
    PencilCritterKind.catSleeping => _catSleeping(canvas, size),
    PencilCritterKind.catSitting => _catSitting(canvas, size),
    PencilCritterKind.bird => _bird(canvas, size, hop: false),
    PencilCritterKind.birdHop => _bird(canvas, size, hop: true),
    PencilCritterKind.dogSleeping => _dogSleeping(canvas, size),
    PencilCritterKind.dogSitting => _dogSitting(canvas, size),
    PencilCritterKind.hedgehog => _hedgehog(canvas, size),
    PencilCritterKind.fox => _fox(canvas, size),
  };

  /// A quadratic curve through [a], [b] and [c] as a function of 0 to 1.
  static (double, double) Function(double) _bez(
    (double, double) a,
    (double, double) b,
    (double, double) c,
  ) => (t) {
    final u = 1 - t;
    return (
      u * u * a.$1 + 2 * u * t * b.$1 + t * t * c.$1,
      u * u * a.$2 + 2 * u * t * b.$2 + t * t * c.$2,
    );
  };

  /// A line from design points.
  List<Offset> _line(Size size, List<(double, double)> pts) => [
    for (final (x, y) in pts) at(x, y, size),
  ];

  /// [n] points of the curve [f] over 0 to 1, in design units.
  List<Offset> _curve(
    Size size,
    (double, double) Function(double t) f, [
    int n = 10,
  ]) => [
    for (var i = 0; i <= n; i++)
      () {
        final (x, y) = f(i / n);
        return at(x, y, size);
      }(),
  ];

  /// The whiskers of a cat face: two short lines each side of [nose].
  void _whiskers(Canvas canvas, Size size, double nx, double ny, double reach) {
    for (final (i, dy) in const [-1.0, 1.4].indexed) {
      for (final side in const [-1.0, 1.0]) {
        handLine(
          canvas,
          at(nx + side * 4.5, ny + dy, size),
          at(nx + side * reach, ny + dy * 2.4 - 0.5, size),
          style.colors.ink,
          alpha: style.lineAlpha * 0.6,
          width: 0.9,
          seed: seed + 60 + i * 2 + (side > 0 ? 1 : 0),
          bow: 0.2,
          amp: 0.1,
        );
      }
    }
  }

  Path? _catSleeping(Canvas canvas, Size size) {
    final c = style.colors;
    final fur = c.lamp;
    final loaf = Path()
      ..moveTo(10, 58)
      ..cubicTo(3, 40, 20, 19, 52, 19)
      ..cubicTo(84, 19, 99, 40, 92, 58)
      ..close();
    final tailLine = pose == 2
        ? _curve(size, _bez((86, 50), (97, 46), (92, 30)), 12)
        : _curve(size, _bez((90, 47), (96, 58), (64, 54)), 12);
    final earL0 = _poly(const [(11, 38), (14, 19), (28, 31)]);
    final earL = pose == 3 ? _rot(earL0, 20, 36, -0.5) : earL0;
    final earR = _poly(const [(28, 31), (41, 19), (44, 38)]);
    final head = _oval(27, 44, 17.5, 14);
    final paw = _oval(31, 57, 10, 3.6);
    final bodyPlace = place(loaf, size);
    final tail = ribbon(
      tailLine,
      6.5,
      seed: seed + 4,
      startTaper: 3,
      endTaper: 7,
      minF: 0.5,
      pressure: 0.05,
    );
    final silhouette = _union([
      bodyPlace,
      tail,
      place(earL, size),
      place(earR, size),
      place(head, size),
    ]);
    final cut = paintMargin(canvas, silhouette);
    plate(canvas, bodyPlace, fur, 1);
    // Stripes on the back.
    for (final (i, x) in const [44.0, 55.0, 66.0, 77.0].indexed) {
      stroke(
        canvas,
        _curve(size, (t) => (x + 2 * math.sin(t * math.pi), 21.5 + 8 * t), 6),
        10 + i,
        width: 1.6,
        alpha: 0.8,
        color: PencilStyle.under(fur),
      );
    }
    plate(canvas, tail, fur, 2, hatch: false);
    plate(canvas, place(earL, size), fur, 3, hatch: false);
    plate(canvas, place(earR, size), fur, 4, hatch: false);
    for (final ear in [
      pose == 3
          ? _rot(_poly(const [(15, 35), (16.5, 24), (24, 31)]), 20, 36, -0.5)
          : _poly(const [(15, 35), (16.5, 24), (24, 31)]),
      _poly(const [(31, 31), (38.5, 24), (40.5, 35)]),
    ]) {
      canvas.drawPath(
        place(ear, size),
        Paint()..color = c.heart.withValues(alpha: 0.85),
      );
    }
    plate(canvas, place(head, size), fur, 5);
    plate(canvas, place(paw, size), c.card, 6, hatch: false, smooth: true);
    // Forehead stripes, closed eyes, nose.
    for (final (i, x) in const [24.0, 27.0, 30.0].indexed) {
      stroke(
        canvas,
        _line(size, [(x, 31), (x + 0.3, 35.5)]),
        20 + i,
        width: 1.3,
        alpha: 0.8,
        color: PencilStyle.under(fur),
      );
    }
    for (final (i, cx) in const [20.0, 34.0].indexed) {
      if (pose == 1) {
        // Eyes open: a dark dot with a pale glint.
        dot(canvas, at(cx, 43.5, size), 2.1, 30 + i);
        dot(canvas, at(cx - 0.6, 42.7, size), 0.7, 32 + i, color: c.card);
        continue;
      }
      stroke(
        canvas,
        _curve(
          size,
          (t) => (cx - 3.6 + 7.2 * t, 43.5 + math.sin(t * math.pi) * 2.2),
          8,
        ),
        30 + i,
        width: 1.4,
        alpha: style.lineAlpha,
      );
    }
    canvas.drawPath(
      _poly(const [(24.6, 47.6), (29.4, 47.6), (27, 50)])
          .transform(_asPx(size)),
      Paint()..color = c.heart,
    );
    _whiskers(canvas, size, 27, 49, 12);
    // "z z": the sleep, two small zigzags above the back.
    var zx = 52.0, zy = 12.0;
    for (final (k, s)
        in (pose == 1 ? const <double>[] : const [5.0, 7.0]).indexed) {
      final pts = [(zx, zy - s), (zx + s, zy - s), (zx, zy), (zx + s, zy)];
      for (var j = 0; j < 3; j++) {
        handLine(
          canvas,
          at(pts[j].$1, pts[j].$2, size),
          at(pts[j + 1].$1, pts[j + 1].$2, size),
          c.ink,
          alpha: style.lineAlpha * 0.85,
          width: 1.2,
          seed: seed + 70 + k * 3 + j,
          bow: 0.2,
          amp: 0.15,
        );
      }
      zx += s + 3;
      zy -= 1;
    }
    return cut;
  }

  /// The matrix that places design units in [size] (for tiny shapes drawn
  /// without a plate).
  Float64List _asPx(Size size) {
    final (k, o) = fit(size);
    return (Matrix4.identity()
          ..translateByDouble(o.dx, o.dy, 0, 1)
          ..scaleByDouble(k, k, 1, 1))
        .storage;
  }

  Path? _catSitting(Canvas canvas, Size size) {
    final c = style.colors;
    final fur = c.lamp;
    final body = Path()
      ..moveTo(12, 78)
      ..cubicTo(3, 58, 14, 35, 30, 35)
      ..cubicTo(46, 35, 57, 58, 48, 78)
      ..close();
    final tailLine = _curve(size, _bez((46, 75), (68, 79), (62, 46)), 12);
    final tail = ribbon(
      tailLine,
      7,
      seed: seed + 4,
      startTaper: 3,
      endTaper: 8,
      minF: 0.5,
      pressure: 0.05,
    );
    final earL = _poly(const [(15, 21), (16, 2), (29, 14)]);
    final earR = _poly(const [(31, 14), (44, 2), (45, 21)]);
    final head = _oval(30, 26, 15.5, 14.5);
    final silhouette = _union([
      place(body, size),
      tail,
      place(earL, size),
      place(earR, size),
      place(head, size),
    ]);
    final cut = paintMargin(canvas, silhouette);
    plate(canvas, tail, fur, 2, hatch: false);
    plate(canvas, place(body, size), fur, 1);
    // Flank stripes.
    for (final (i, y) in const [48.0, 56.0, 64.0].indexed) {
      stroke(
        canvas,
        _line(size, [(10 + (y - 48) * 0.1, y), (16, y + 1.5)]),
        10 + i,
        width: 1.5,
        alpha: 0.8,
        color: PencilStyle.under(fur),
      );
      stroke(
        canvas,
        _line(size, [(50 - (y - 48) * 0.1, y), (44, y + 1.5)]),
        14 + i,
        width: 1.5,
        alpha: 0.8,
        color: PencilStyle.under(fur),
      );
    }
    plate(
      canvas,
      place(_oval(30, 62, 6.5, 11), size),
      c.card,
      6,
      hatch: false,
      smooth: true,
    );
    plate(canvas, place(earL, size), fur, 3, hatch: false);
    plate(canvas, place(earR, size), fur, 4, hatch: false);
    canvas.drawPath(
      place(_poly(const [(18, 18), (18.5, 8), (25, 14)]), size),
      Paint()..color = c.heart.withValues(alpha: 0.85),
    );
    canvas.drawPath(
      place(_poly(const [(35, 14), (41.5, 8), (42, 18)]), size),
      Paint()..color = c.heart.withValues(alpha: 0.85),
    );
    plate(canvas, place(head, size), fur, 5);
    for (final (i, x) in const [27.0, 30.0, 33.0].indexed) {
      stroke(
        canvas,
        _line(size, [(x, 13.5), (x + (x - 30) * 0.15, 19)]),
        20 + i,
        width: 1.3,
        alpha: 0.8,
        color: PencilStyle.under(fur),
      );
    }
    for (final (i, ex) in const [23.0, 37.0].indexed) {
      dot(canvas, at(ex, 27, size), 2.0, 30 + i);
      dot(canvas, at(ex - 0.5, 26.3, size), 0.7, 32 + i, color: c.card);
    }
    canvas.drawPath(
      _poly(const [(28.4, 31.4), (31.6, 31.4), (30, 33.4)])
          .transform(_asPx(size)),
      Paint()..color = c.heart,
    );
    stroke(
      canvas,
      _curve(size, (t) => (26 + 8 * t, 34.6 + math.sin(t * math.pi) * 1.2), 8),
      36,
      width: 1.0,
      alpha: style.lineAlpha * 0.8,
    );
    _whiskers(canvas, size, 30, 32.4, 16);
    for (final (i, x) in const [22.0, 38.0].indexed) {
      plate(
        canvas,
        place(_oval(x, 76.5, 6.5, 3), size),
        c.card,
        40 + i,
        hatch: false,
        smooth: true,
      );
    }
    return cut;
  }

  Path? _bird(Canvas canvas, Size size, {required bool hop}) {
    final c = style.colors;
    final grey = c.pencil;
    final dark = c.inkFixed;
    final red = c.cottage;
    // The hop tilts the whole bird about its feet.
    // Pose 2 and 3 lean the perched bird forward to peck.
    final lean = hop ? -0.28 : (pose == 2 ? -0.4 : (pose == 3 ? -0.62 : 0.0));
    final tilted = lean != 0;
    final rot = Matrix4.identity()
      ..translateByDouble(26, 44, 0, 1)
      ..rotateZ(lean)
      ..translateByDouble(-26, -44, 0, 1);
    Path turn(Path p) => tilted ? p.transform(rot.storage) : p;
    // Pose 1 tips the head about the neck.
    final tip = !hop && pose == 1 ? 0.42 : 0.0;
    Path head2(Path p) => tip == 0 ? p : _rot(p, 20, 26, tip);
    // A design point of the bird, tilted, in the box of [size].
    Offset tp(double x, double y) {
      final q = MatrixUtils.transformPoint(rot, Offset(x, y));
      return at(q.dx, q.dy, size);
    }

    final tail = hop
        ? _poly(const [(34, 28), (48, 22), (49, 28), (36, 35)])
        : _poly(const [(34, 30), (49, 38), (46, 43), (31, 36)]);
    final bodyShape = _oval(26, 28, 18, 15);
    final breast = Path.combine(
      PathOperation.intersect,
      bodyShape,
      _oval(17, 33, 13.5, 13.5),
    );
    final head = head2(_oval(15, 19, 9.5, 9.5));
    final cap = Path.combine(
      PathOperation.intersect,
      head,
      head2(_oval(15, 13, 12, 6.5)),
    );
    final beak = head2(_poly(const [(6, 18), (1.2, 21.2), (6.4, 24)]));
    final wing = hop
        ? (Path()
            ..moveTo(24, 26)
            ..cubicTo(26, 12, 38, 4, 47, 6)
            ..cubicTo(44, 16, 38, 26, 30, 31)
            ..close())
        : (Path()
            ..addOval(
              Rect.fromCenter(
                center: const Offset(30, 27),
                width: 22,
                height: 12,
              ),
            )
            ..transform(
              (Matrix4.identity()
                    ..translateByDouble(30, 27, 0, 1)
                    ..rotateZ(0.35)
                    ..translateByDouble(-30, -27, 0, 1))
                  .storage,
            ));
    final parts = [
      tail,
      bodyShape,
      head,
      beak,
      wing,
    ].map((p) => place(turn(p), size)).toList();
    final cut = paintMargin(canvas, _union(parts));
    // Legs, behind the body.
    final legs = hop
        ? const [
            [(23.0, 41.0), (21.0, 47.0)],
            [(29.0, 40.0), (34.0, 44.0)],
          ]
        : const [
            [(23.0, 41.0), (23.0, 47.0)],
            [(29.0, 41.0), (29.0, 47.0)],
          ];
    for (final (i, leg) in legs.indexed) {
      stroke(
        canvas,
        [for (final (x, y) in leg) tp(x, y)],
        50 + i,
        width: 1.3,
        alpha: style.lineAlpha,
      );
    }
    plate(canvas, place(turn(tail), size), dark, 1, hatch: false);
    plate(canvas, place(turn(bodyShape), size), grey, 2, smooth: true);
    plate(
      canvas,
      place(turn(breast), size),
      red,
      3,
      hatch: false,
      smooth: true,
    );
    plate(canvas, place(turn(head), size), red, 4, hatch: false, smooth: true);
    plate(canvas, place(turn(cap), size), dark, 5, hatch: false, smooth: true);
    plate(canvas, place(turn(beak), size), dark, 6, hatch: false);
    plate(canvas, place(turn(wing), size), dark, 7, hatch: false);
    // The pale bar across the wing, and the eye.
    final bar = hop
        ? const [(29.0, 22.0), (37.0, 16.0), (43.0, 11.0)]
        : const [(23.0, 26.0), (30.0, 29.0), (37.0, 29.0)];
    stroke(
      canvas,
      [for (final (x, y) in bar) tp(x, y)],
      60,
      width: 2.0,
      alpha: 0.95,
      color: c.card,
    );
    Offset ep(double x, double y) {
      final q = tip == 0
          ? Offset(x, y)
          : MatrixUtils.transformPoint(
              (Matrix4.identity()
                ..translateByDouble(20, 26, 0, 1)
                ..rotateZ(tip)
                ..translateByDouble(-20, -26, 0, 1)),
              Offset(x, y),
            );
      return tp(q.dx, q.dy);
    }

    dot(canvas, ep(11.5, 20), 1.3, 61, color: c.inkFixed);
    dot(canvas, ep(11.1, 19.5), 0.5, 62, color: c.card);
    return cut;
  }

  /// The fur of the dogs: warm tan between the plank wood and lamp yellow.
  Color get _dogFur => Color.lerp(style.colors.plank, style.colors.lamp, 0.35)!;

  /// "z z" over a sleeper, at design point ([x], [y]).
  void _zz(Canvas canvas, Size size, double x, double y) {
    final c = style.colors;
    var zx = x, zy = y;
    for (final (k, s) in const [5.0, 7.0].indexed) {
      final pts = [(zx, zy - s), (zx + s, zy - s), (zx, zy), (zx + s, zy)];
      for (var j = 0; j < 3; j++) {
        handLine(
          canvas,
          at(pts[j].$1, pts[j].$2, size),
          at(pts[j + 1].$1, pts[j + 1].$2, size),
          c.ink,
          alpha: style.lineAlpha * 0.85,
          width: 1.2,
          seed: seed + 70 + k * 3 + j,
          bow: 0.2,
          amp: 0.15,
        );
      }
      zx += s + 3;
      zy -= 1;
    }
  }

  Path? _dogSleeping(Canvas canvas, Size size) {
    final c = style.colors;
    final fur = _dogFur;
    final dark = PencilStyle.under(fur);
    final loaf = Path()
      ..moveTo(14, 58)
      ..cubicTo(5, 42, 22, 25, 54, 25)
      ..cubicTo(86, 25, 99, 42, 92, 58)
      ..close();
    // The tail lies over the back end, or (poses 2 and 3) lifts to wag.
    final tailPts = switch (pose) {
      2 => _bez((88, 44), (100, 42), (97, 26)),
      3 => _bez((88, 44), (92, 38), (82, 24)),
      _ => _bez((90, 46), (98, 58), (70, 55)),
    };
    final tail = ribbon(
      _curve(size, tailPts, 12),
      6.5,
      seed: seed + 4,
      startTaper: 3,
      endTaper: 6,
      minF: 0.5,
      pressure: 0.05,
    );
    final head = _oval(27, 45, 16.5, 13);
    final snout = _oval(12.5, 50, 8.5, 6);
    final ear0 = Path()
      ..moveTo(25, 35)
      ..cubicTo(36, 33, 44, 44, 39, 58)
      ..cubicTo(32, 61, 24, 55, 23, 40)
      ..close();
    final ear = pose == 1 ? _rot(ear0, 26, 36, -0.55) : ear0;
    final silhouette = _union([
      place(loaf, size),
      tail,
      place(head, size),
      place(snout, size),
      place(ear, size),
    ]);
    final cut = paintMargin(canvas, silhouette);
    plate(canvas, place(loaf, size), fur, 1);
    final saddle = Path.combine(
      PathOperation.intersect,
      loaf,
      _oval(68, 34, 22, 11),
    );
    plate(canvas, place(saddle, size), dark, 2, hatch: false);
    plate(canvas, tail, fur, 3, hatch: false);
    plate(canvas, place(head, size), fur, 4);
    plate(canvas, place(snout, size), c.card, 5, hatch: false, smooth: true);
    plate(canvas, place(ear, size), dark, 6, hatch: false);
    plate(
      canvas,
      place(_oval(19, 58, 9, 3.4), size),
      c.card,
      7,
      hatch: false,
      smooth: true,
    );
    // Closed eye, nose, mouth line.
    stroke(
      canvas,
      _curve(size, (t) => (19 + 7 * t, 43.5 + math.sin(t * math.pi) * 2.2), 8),
      30,
      width: 1.5,
      alpha: style.lineAlpha,
    );
    dot(canvas, at(5.6, 47.6, size), 2.1, 31);
    stroke(
      canvas,
      _curve(size, (t) => (7 + 9 * t, 53 + math.sin(t * math.pi) * 1.4), 8),
      32,
      width: 1.0,
      alpha: style.lineAlpha * 0.8,
    );
    if (pose == 0 || pose == 1) _zz(canvas, size, 52, 14);
    return cut;
  }

  Path? _dogSitting(Canvas canvas, Size size) {
    final c = style.colors;
    final fur = _dogFur;
    final dark = PencilStyle.under(fur);
    final body = Path()
      ..moveTo(14, 80)
      ..cubicTo(4, 58, 16, 36, 34, 36)
      ..cubicTo(52, 36, 64, 58, 54, 80)
      ..close();
    final tailPts = switch (pose) {
      1 => _bez((53, 76), (68, 76), (74, 62)),
      3 => _bez((53, 75), (68, 77), (77, 71)),
      _ => _bez((53, 75), (66, 77), (72, 71)),
    };
    final tail = ribbon(
      _curve(size, tailPts, 12),
      6.5,
      seed: seed + 4,
      startTaper: 3,
      endTaper: 6,
      minF: 0.5,
      pressure: 0.05,
    );
    final head = _oval(34, 26, 15.5, 14);
    final earL0 = Path()
      ..moveTo(23, 14)
      ..cubicTo(10, 14, 6, 32, 13, 42)
      ..cubicTo(21, 41, 26, 30, 25, 20)
      ..close();
    final earL = pose == 2 ? _rot(earL0, 23, 15, 0.6) : earL0;
    final earR = Path()
      ..moveTo(45, 14)
      ..cubicTo(58, 14, 62, 32, 55, 42)
      ..cubicTo(47, 41, 42, 30, 43, 20)
      ..close();
    final silhouette = _union([
      place(body, size),
      tail,
      place(head, size),
      place(earL, size),
      place(earR, size),
    ]);
    final cut = paintMargin(canvas, silhouette);
    plate(canvas, tail, fur, 2, hatch: false);
    plate(canvas, place(body, size), fur, 1);
    plate(
      canvas,
      place(_oval(34, 62, 8, 14), size),
      c.card,
      6,
      hatch: false,
      smooth: true,
    );
    plate(canvas, place(earL, size), dark, 3, hatch: false);
    plate(canvas, place(earR, size), dark, 4, hatch: false);
    plate(canvas, place(head, size), fur, 5);
    // A dark patch round one eye, the muzzle, nose, eyes, mouth.
    plate(
      canvas,
      place(_oval(41.5, 23, 5.6, 5.6), size),
      dark,
      8,
      hatch: false,
      smooth: true,
    );
    plate(
      canvas,
      place(_oval(34, 32, 8, 6), size),
      c.card,
      9,
      hatch: false,
      smooth: true,
    );
    for (final (i, ex) in const [27.0, 41.5].indexed) {
      dot(canvas, at(ex, 23, size), 2.0, 30 + i);
      dot(canvas, at(ex - 0.5, 22.3, size), 0.7, 32 + i, color: c.card);
    }
    dot(canvas, at(34, 29.4, size), 2.4, 34);
    stroke(
      canvas,
      _curve(
        size,
        (t) => (29.5 + 9 * t, 34.4 + math.sin(t * math.pi) * 1.8),
        8,
      ),
      36,
      width: 1.1,
      alpha: style.lineAlpha * 0.85,
    );
    for (final (i, x) in const [26.0, 42.0].indexed) {
      plate(
        canvas,
        place(_oval(x, 77, 6.5, 3), size),
        c.card,
        40 + i,
        hatch: false,
        smooth: true,
      );
    }
    return cut;
  }
}

/// A critter of the pop-up book (owner decision D8): a sleepy tabby cat or a
/// bullfinch-like bird, cut from paper with a white margin, in our own
/// shapes. Decoration only: it takes no semantics. It stands on the foot of
/// its box; put it in a `StandUp` for the flat cast shadow (the silhouette
/// comes from [PencilPiecePainter.silhouetteAt] of its [CritterPainter]).
/// A page shows at most one of them at a time, and about one page change in
/// three.
class PencilCritter extends StatelessWidget implements PaperSilhouette {
  const PencilCritter(
    this.kind, {
    super.key,
    this.size,
    this.seed = 31,
    this.pose = 0,
  });

  final PencilCritterKind kind;

  /// A key frame of a small move, see [CritterPainter.pose]. 0 is still.
  final int pose;

  /// The size of the box, or null for [defaultSize].
  final Size? size;

  /// The cut of the shapes.
  final int seed;

  /// The size of the critter [kind] when none is given.
  static Size defaultSize(PencilCritterKind kind) => switch (kind) {
    PencilCritterKind.catSleeping => const Size(88, 58),
    PencilCritterKind.catSitting => const Size(58, 78),
    PencilCritterKind.bird => const Size(48, 48),
    PencilCritterKind.birdHop => const Size(52, 52),
    PencilCritterKind.dogSleeping => const Size(92, 60),
    PencilCritterKind.dogSitting => const Size(62, 78),
    PencilCritterKind.hedgehog => const Size(84, 52),
    PencilCritterKind.fox => const Size(84, 56),
  };

  @override
  Path? silhouetteFor(Size size, PencilStyle style) => CritterPainter(
    style,
    kind: kind,
    seed: seed,
    pose: pose,
  ).silhouetteAt(size);

  @override
  Widget build(BuildContext context) {
    PaperShadowCast.claim(context, this);
    return ExcludeSemantics(
      child: SizedBox.fromSize(
        size: size ?? defaultSize(kind),
        child: CustomPaint(
          painter: CritterPainter(
            context.pencil,
            kind: kind,
            seed: seed,
            pose: pose,
          ).tiered(context),
        ),
      ),
    );
  }
}

/// The two trees that frame the Mug spread.
enum PencilTreeKind {
  /// A birch: a white trunk with dark bark marks, one tall pointed crown.
  birch,

  /// A spruce: four jagged tiers on a short trunk.
  spruce,
}

/// A tall framing cut-out tree: plates of paper with a white die-cut
/// margin, a small tab at the foot and the slot line it stands in. Its
/// silhouette is the margin and the tab.
class TreePainter extends _CutArtPainter {
  TreePainter(super.style, {required this.kind, super.seed = 41});

  final PencilTreeKind kind;

  @override
  Object get cacheKey => (style, kind, seed);

  @override
  Rect get design => kind == PencilTreeKind.birch
      ? const Rect.fromLTWH(0, 0, 34, 100)
      : const Rect.fromLTWH(0, 0, 22, 100);

  @override
  double get foot => PencilPopUp.mugSlotRoom - 2;

  @override
  Path? draw(Canvas canvas, Size size) {
    final c = style.colors;
    final slotY = size.height - 1.5;
    final (k, _) = fit(size);
    Path p(List<(double, double)> pts) => place(
      Path()..addPolygon([for (final (x, y) in pts) Offset(x, y)], true),
      size,
    );
    final trunk = kind == PencilTreeKind.birch
        ? p(const [(15.9, 36), (18.3, 36), (19.6, 100), (15.4, 100)])
        : p(const [(9, 88), (13, 88), (13.5, 100), (8.5, 100)]);
    final tiers = <Path>[];
    if (kind == PencilTreeKind.birch) {
      // Five overlapping leaf clumps, back to front.
      for (final (i, (cx, cy, rx, ry)) in _birchClumps.indexed) {
        tiers.add(place(_birchClump(i, cx, cy, rx, ry), size));
      }
    } else {
      for (final (y0, y1, w) in const [
        (0.0, 32.0, 6.5),
        (20.0, 54.0, 9.0),
        (40.0, 74.0, 10.5),
        (58.0, 92.0, 11.0),
      ]) {
        final h = y1 - y0;
        tiers.add(
          p([
            (11, y0),
            (11 + w * 0.55, y0 + h * 0.5),
            (11 + w, y1 - 3),
            (11 + w * 0.62, y1 - 5),
            (11 + w * 0.3, y1),
            (11, y1 - 4),
            (11 - w * 0.3, y1),
            (11 - w * 0.62, y1 - 5),
            (11 - w, y1 - 3),
            (11 - w * 0.55, y0 + h * 0.5),
          ]),
        );
      }
    }
    final tab = Path()
      ..addRect(
        Rect.fromLTRB(
          size.width / 2 - 5,
          size.height - PencilPopUp.dieCutMargin - foot - 2,
          size.width / 2 + 5,
          size.height - PencilPopUp.dieCutMargin - 1,
        ),
      );
    final silhouette = _union2([trunk, ...tiers, tab]);
    final cut = paintMargin(canvas, silhouette);
    if (kind == PencilTreeKind.birch) {
      plate(canvas, trunk, c.card, 1, hatch: false, lineAlpha: 0.9);
      // Bark marks on the white trunk: irregular black dashes of any length
      // along it, on either side, following its lean.
      for (var i = 0, y = 54.0; y < 96; i++) {
        final side = (i * 5 + i ~/ 3) % 3 == 0 ? 1.0 : -1.0;
        final len = 1.1 + (i * 7 % 5) * 0.55;
        final x = _birchTrunkX(y);
        final from = at(x + (side < 0 ? -2.1 : 2.1 - len), y, size);
        stroke(
          canvas,
          [from, from + Offset(len * k, 0.5)],
          10 + i,
          width: 1.3 + (i * 3 % 4) * 0.25,
          alpha: 0.9,
        );
        y += 4.4 + (i * 5 % 4) * 1.9;
      }
      // The clumps: the last one is drawn over the others; every second one
      // is a shade lighter, so the crown reads as separate leaves.
      for (final (i, clump) in tiers.indexed) {
        plate(
          canvas,
          clump,
          switch (i % 3) {
            0 => Color.lerp(c.spruce, c.card, 0.12)!,
            1 => Color.lerp(c.spruce, c.card, 0.4)!,
            _ => Color.lerp(c.spruce, c.lamp, 0.35)!,
          },
          2 + i,
          jitter: 0.8,
        );
      }
      // One short vein on each clump.
      final under = PencilStyle.under(c.spruce);
      for (final (i, (cx, cy, rx, ry)) in _birchClumps.indexed) {
        stroke(
          canvas,
          [
            at(cx, cy - ry * 0.55, size),
            at(cx + rx * 0.1, cy + ry * 0.5, size),
          ],
          30 + i,
          width: 1.0,
          alpha: 0.5,
          color: under,
        );
      }
    } else {
      plate(canvas, trunk, c.plankEdge, 1);
      for (final (i, tier) in tiers.indexed.toList().reversed) {
        plate(canvas, tier, c.spruce, 2 + i, jitter: 0.7);
      }
    }
    handLine(
      canvas,
      Offset(size.width / 2 - 9, slotY),
      Offset(size.width / 2 + 9, slotY),
      c.ink,
      alpha: style.lineAlpha,
      width: 1.6,
      seed: seed + 92,
      bow: 0.3,
      amp: 0.2,
    );
    return cut;
  }

  /// The leaf clumps of the birch crown as (centre x, centre y, half width,
  /// half height), back to front, in the birch's 34 wide design: many small
  /// clumps spread over the width, so the crown is wider than the trunk and
  /// reads as leaves, not as one round head.
  static const List<(double, double, double, double)> _birchClumps = [
    (7.0, 27, 6.2, 6.4),
    (27.0, 28, 6.2, 6.4),
    (9.6, 15.5, 6.6, 6.6),
    (24.4, 16.5, 6.6, 6.6),
    (10.0, 40, 6.2, 5.6),
    (24.0, 41, 6.2, 5.6),
    (17.0, 21, 7.4, 7.4),
    (13.0, 33, 6.8, 6.2),
    (21.6, 34, 6.8, 6.2),
    (17.0, 9, 6.6, 6.8),
    (17.0, 44, 6.2, 5.2),
  ];

  /// The x of the birch trunk's centre at design height [y]: it leans a
  /// little, the top about a unit to the left of the foot.
  static double _birchTrunkX(double y) => 17.1 + (y - 38) / 62 * 0.5;

  /// A leaf clump: a drop with a ragged leafy edge (the radius swings
  /// between full and about 70 percent round the rim), in design units. [i]
  /// turns the pattern so no two clumps share one.
  static Path _birchClump(int i, double cx, double cy, double rx, double ry) {
    const n = 16;
    const ragged = [1.0, 0.7, 0.96, 0.72, 1.0, 0.76, 0.92, 0.7];
    return Path()..addPolygon([
      for (var k = 0; k < n; k++)
        () {
          final a = (k + i * 0.35) / n * math.pi * 2;
          final f = ragged[(k + i) % ragged.length];
          return Offset(cx + math.cos(a) * rx * f, cy + math.sin(a) * ry * f);
        }(),
    ], true);
  }

  static Path _union2(List<Path> parts) =>
      parts.reduce((a, b) => Path.combine(PathOperation.union, a, b));
}

/// A tall framing cut-out tree for the Mug spread (the plan: two birches for
/// pencil scenes, two spruces for ink scenes): paper plates with a white
/// margin, standing on a small tab in a slot. [height] is the whole piece;
/// its width follows ([widthOf]). Decoration only: it takes
/// no semantics. Put it in a `StandUp` for the flat cast shadow.
class PencilFrameTree extends StatelessWidget implements PaperSilhouette {
  const PencilFrameTree({
    super.key,
    this.kind = PencilTreeKind.birch,
    required this.height,
    this.seed = 41,
  }) : assert(height > 0);

  final PencilTreeKind kind;
  final double height;

  /// The cut of the shapes.
  final int seed;

  /// The width of a tree of [height]: a spruce is [PencilPopUp.treeAspect]
  /// as wide as it is high, a birch with its wide crown [birchAspect], and
  /// the die-cut margin and the room for the slot line come on top.
  static double widthOf(
    double height, {
    PencilTreeKind kind = PencilTreeKind.birch,
  }) =>
      (height - 2 * PencilPopUp.dieCutMargin - PencilPopUp.mugSlotRoom + 2) *
          (kind == PencilTreeKind.birch
              ? birchAspect
              : PencilPopUp.treeAspect) +
      2 * PencilPopUp.dieCutMargin;

  /// A birch is this much as wide as it is high.
  static const double birchAspect = 0.34;

  @override
  Path? silhouetteFor(Size size, PencilStyle style) =>
      TreePainter(style, kind: kind, seed: seed).silhouetteAt(size);

  @override
  Widget build(BuildContext context) {
    PaperShadowCast.claim(context, this);
    return ExcludeSemantics(
      child: SizedBox(
        width: widthOf(height, kind: kind),
        height: height,
        child: CustomPaint(
          painter: TreePainter(
            context.pencil,
            kind: kind,
            seed: seed,
          ).tiered(context),
        ),
      ),
    );
  }
}

/// One of the eight note doodles (`PencilDoodleKind.notes`) as a pop-up
/// piece: bigger than the tiny label doodle (56 to 72 dp), with a white
/// die-cut margin and a pencil line round it. It stands on the foot of its
/// box; put it in a `StandUp` for the flat cast shadow (its silhouette is
/// the margin). Decoration only: it takes no semantics.
class PencilDoodleSticker extends StatelessWidget implements PaperSilhouette {
  PencilDoodleSticker(this.kind, {super.key, this.size = defaultSize})
    : assert(PencilDoodleKind.notes.contains(kind), 'not a note doodle');

  final PencilDoodleKind kind;

  /// The side of the box, the margin included.
  final double size;

  /// The size on a Settings group.
  static const double defaultSize = 60;

  @override
  Path? silhouetteFor(Size size, PencilStyle style) =>
      DoodlePainter(style, kind: kind, dieCut: true).silhouetteAt(size);

  @override
  Widget build(BuildContext context) {
    PaperShadowCast.claim(context, this);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: DoodlePainter(
            context.pencil,
            kind: kind,
            dieCut: true,
          ).tiered(context),
        ),
      ),
    );
  }
}

/// A printed arrow in pencil: a loose shaft with a two-stroke head at its
/// lower end, pointing down. It is part of the print (it never moves) and
/// takes no semantics. Put it above the thing it points at.
class PencilPrintedArrow extends StatelessWidget {
  const PencilPrintedArrow({super.key, this.size = const Size(36, 96)});

  final Size size;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: size,
          painter: _ArrowPainter(
            ink: style.colors.ink.withValues(alpha: style.lineAlpha),
          ),
        ),
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter({required this.ink});

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final paint = Paint()..color = ink;
    final tip = Offset(w / 2, h - 2);
    final shaft = [
      for (var i = 0; i <= 16; i++)
        Offset(
          w / 2 + math.sin(i / 16 * math.pi * 2) * w * 0.16,
          2 + (h - 4) * i / 16,
        ),
    ];
    canvas.drawPath(
      ribbon(shaft, 2.2, seed: 3, startTaper: 2, endTaper: 2, pressure: 0.1),
      paint,
    );
    for (final (i, side) in const [-1.0, 1.0].indexed) {
      canvas.drawPath(
        ribbon(
          [Offset(tip.dx + side * w * 0.3, tip.dy - 11), tip],
          2.2,
          seed: 5 + i,
          startTaper: 2,
          endTaper: 2,
          pressure: 0.1,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.ink != ink;
}
