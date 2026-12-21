part of 'pencil_critters.dart';

/// The pieces of the shelf whimsy: a pot plant, a squirrel and the dressings
/// of the season that lie on a step (style guide, "Whimsy on the shelf").
enum WhimsyKind {
  /// A red squirrel sitting with a nut. Pose 1 has the nut at the mouth.
  squirrel,

  /// A pot plant; the pose is the number of leaves (0 a sprout, 1 to 9
  /// leaves, 10 a flower).
  plant,

  /// Snow lying on the top face of a step, [WhimsyPainter.length] long.
  snow,

  /// Fallen autumn leaves on the top face of a step.
  leaves,

  /// Wood anemones and moss on the top face of a step.
  spring,
}

/// Paints one [WhimsyKind] in the critter recipe (scissor-cut plates, a
/// die-cut margin for the standing pieces, hatching and a pencil line).
class WhimsyPainter extends _CutArtPainter {
  WhimsyPainter(
    super.style, {
    required this.kind,
    this.pose = 0,
    this.length = 200,
    super.seed = 57,
  });

  final WhimsyKind kind;
  final int pose;

  /// Length in design units of the step dressings (snow, leaves, spring).
  final double length;

  /// The height of a step dressing's drawing, in dp: the top face of a
  /// step is `StepPainter.top` tall, and the snow and the leaves lie inside
  /// it (a margin of 1.5 dp each side is added to the box).
  static const double dressHeight = 11;

  /// The spring dressing is taller: the flowers stand up from the face.
  static const double springHeight = 20;

  /// The margin round a step dressing, in dp.
  static const double dressMargin = 1.5;

  /// The box of a dressing [kind] of [length] dp of drawing.
  static Size dressSize(WhimsyKind kind, double length) => Size(
    length + 2 * dressMargin,
    (kind == WhimsyKind.spring ? springHeight : dressHeight) + 2 * dressMargin,
  );

  @override
  Object get cacheKey => (style, kind, pose, length, seed);

  @override
  double get margin => switch (kind) {
    WhimsyKind.snow || WhimsyKind.leaves || WhimsyKind.spring => dressMargin,
    _ => PencilPopUp.dieCutMargin,
  };

  @override
  Rect get design => switch (kind) {
    WhimsyKind.squirrel => const Rect.fromLTRB(4, 0, 74, 80),
    WhimsyKind.plant => const Rect.fromLTRB(0, 0, 60, 96),
    WhimsyKind.snow => Rect.fromLTRB(0, 0, length, dressHeight),
    WhimsyKind.leaves => Rect.fromLTRB(0, 0, length, dressHeight),
    WhimsyKind.spring => Rect.fromLTRB(0, 0, length, springHeight),
  };

  static Path _ov(double cx, double cy, double rx, double ry) =>
      CritterPainter._oval(cx, cy, rx, ry);
  static Path _pg(List<(double, double)> pts) => CritterPainter._poly(pts);
  static Path _un(List<Path> p) => CritterPainter._union(p);
  static Path _rt(Path p, double cx, double cy, double a) =>
      CritterPainter._rot(p, cx, cy, a);

  double _k(Size size) => fit(size).$1;

  List<Offset> _cv(Size size, (double, double) Function(double) f, int n) => [
    for (var i = 0; i <= n; i++)
      () {
        final (x, y) = f(i / n);
        return at(x, y, size);
      }(),
  ];

  @override
  Path? draw(Canvas canvas, Size size) => switch (kind) {
    WhimsyKind.squirrel => _squirrel(canvas, size),
    WhimsyKind.plant => _plant(canvas, size),
    WhimsyKind.snow => _snow(canvas, size),
    WhimsyKind.leaves => _leaves(canvas, size),
    WhimsyKind.spring => _spring(canvas, size),
  };

  Path? _squirrel(Canvas canvas, Size size) {
    final c = style.colors;
    final fur = Color.lerp(c.plank, c.cottage, 0.45)!;
    final k = _k(size);
    final tailLine =
        _cv(size, (t) {
          final a = CritterPainter._bez((42, 76), (80, 70), (62, 22))(t);
          return a;
        }, 14)..addAll(
          _cv(size, CritterPainter._bez((62, 22), (56, 4), (70, 6)), 6).skip(1),
        );
    final tail = ribbon(
      tailLine,
      15 * k,
      seed: seed + 3,
      startTaper: 6,
      endTaper: 9,
      minF: 0.55,
      pressure: 0.06,
    );
    final body = _ov(32, 56, 15, 21);
    final head = _ov(26, 28, 12.5, 11);
    final earL = _pg(const [(18, 22), (19, 6), (27, 19)]);
    final earR = _pg(const [(27, 19), (33, 5), (35, 22)]);
    final nutY = pose == 1 ? 36.0 : 47.0;
    final nut = _ov(16, nutY, 5, 5.6);
    final feet = _ov(30, 77, 11, 3.2);
    final cut = paintMargin(
      canvas,
      _un([
        tail,
        place(_un([body, head, earL, earR, nut, feet]), size),
      ]),
    );
    plate(canvas, tail, Color.lerp(fur, c.lamp, 0.2)!, 1);
    // Fluff marks on the tail.
    for (var i = 0; i < 5; i++) {
      final p = tailLine[2 + i * 3];
      stroke(
        canvas,
        [p, p + Offset(3 * k, -2 * k)],
        40 + i,
        width: 1.1,
        alpha: 0.6,
        color: PencilStyle.under(fur),
      );
    }
    plate(canvas, place(feet, size), fur, 9, hatch: false, smooth: true);
    plate(canvas, place(body, size), fur, 2);
    plate(
      canvas,
      place(_ov(28, 60, 8, 13), size),
      c.card,
      3,
      hatch: false,
      smooth: true,
    );
    plate(canvas, place(earL, size), fur, 4, hatch: false);
    plate(canvas, place(earR, size), fur, 5, hatch: false);
    plate(canvas, place(head, size), fur, 6);
    plate(
      canvas,
      place(_ov(20, 33, 6, 4.2), size),
      c.card,
      7,
      hatch: false,
      smooth: true,
    );
    plate(canvas, place(nut, size), c.plankEdge, 8, hatch: false, smooth: true);
    plate(
      canvas,
      place(_ov(16, nutY - 4.2, 5.4, 2.4), size),
      c.plank,
      10,
      hatch: false,
      smooth: true,
    );
    // Paws round the nut.
    plate(
      canvas,
      place(_ov(20, nutY + 2, 3.4, 2.6), size),
      fur,
      11,
      hatch: false,
      smooth: true,
    );
    dot(canvas, at(21, 26, size), 2.0, 12);
    dot(canvas, at(20.5, 25.4, size), 0.6, 13, color: c.card);
    dot(canvas, at(14.6, 31, size), 1.4, 14);
    return cut;
  }

  Path? _plant(Canvas canvas, Size size) {
    final c = style.colors;
    final n = pose.clamp(0, 10);
    final terra = Color.lerp(c.cottage, c.plank, 0.45)!;
    final k = _k(size);
    final top = 64 - (n == 0 ? 6.0 : 8 + n * 4.6);
    final pot = _pg(const [(14, 72), (46, 72), (41, 96), (19, 96)]);
    final rim = _pg(const [(11, 66), (49, 66), (48, 74), (12, 74)]);
    final stemPts = _cv(
      size,
      (t) => (30 + math.sin(t * 2.4) * 2.2, 66 - (66 - top) * t),
      12,
    );
    final stem = ribbon(
      stemPts,
      2.6 * k,
      seed: seed + 2,
      startTaper: 1,
      endTaper: 2,
      minF: 0.6,
      pressure: 0.05,
    );
    final leaves = <Path>[];
    final count = n == 0 ? 2 : n;
    for (var i = 0; i < count; i++) {
      final f = n == 0 ? 1.0 : (i + 1) / (n + 1);
      final y = 66 - (66 - top) * f;
      final x = 30 + math.sin(f * 2.4) * 2.2;
      final side = i.isEven ? -1.0 : 1.0;
      final len = n == 0 ? 5.0 : 8.5 + (i < 3 ? 2 : 0);
      leaves.add(
        _rt(_ov(x + side * len, y, len, len * 0.46), x, y, side * -0.45),
      );
    }
    final flower = <Path>[];
    if (n >= 10) {
      for (var p = 0; p < 5; p++) {
        final a = -math.pi / 2 + p * 2 * math.pi / 5;
        flower.add(
          _ov(30 + math.cos(a) * 6.5, top - 2 + math.sin(a) * 6.5, 5, 5),
        );
      }
    }
    final cut = paintMargin(
      canvas,
      _un([
        place(_un([pot, rim, ...leaves, ...flower]), size),
        stem,
      ]),
    );
    plate(canvas, place(pot, size), terra, 1);
    plate(
      canvas,
      place(rim, size),
      Color.lerp(terra, c.card, 0.12)!,
      2,
      hatch: false,
    );
    // Soil and moss on top of the pot.
    canvas.drawPath(
      place(_ov(30, 67, 16, 2.4), size),
      Paint()..color = c.plankEdge,
    );
    plate(canvas, stem, c.spruce, 3, hatch: false);
    for (final (i, l) in leaves.indexed) {
      plate(
        canvas,
        place(l, size),
        i.isEven ? c.spruce : Color.lerp(c.spruce, c.lamp, 0.3)!,
        10 + i,
        hatch: i < 4,
        smooth: true,
      );
    }
    for (final (i, p) in flower.indexed) {
      plate(
        canvas,
        place(p, size),
        c.heart,
        30 + i,
        hatch: false,
        smooth: true,
      );
    }
    if (flower.isNotEmpty) {
      plate(
        canvas,
        place(_ov(30, top - 2, 3.6, 3.6), size),
        c.lamp,
        40,
        hatch: false,
        smooth: true,
      );
    }
    // A painted ring on the pot.
    stroke(
      canvas,
      _cv(size, (t) => (17 + 26 * t, 84 + math.sin(t * math.pi) * 0.8), 8),
      50,
      width: 1.6,
      alpha: 0.7,
      color: c.card,
    );
    return cut;
  }

  /// Snow on the top face: a drift with a wavy top edge and a straight foot
  /// on the crease. It never reaches over the front lip.
  Path? _snow(Canvas canvas, Size size) {
    final c = style.colors;
    final rng = math.Random(seed);
    final h = dressHeight;
    final pts = <(double, double)>[(0, h)];
    var x = 0.0;
    pts.add((0, h - 2));
    while (x < length) {
      x = math.min(length, x + 9 + rng.nextDouble() * 16);
      pts.add((x, 0.6 + rng.nextDouble() * 4.2));
    }
    pts.add((length, h - 2));
    pts.add((length, h));
    final cap = _pg(pts);
    final placed = place(cap, size);
    canvas.drawPath(placed, Paint()..color = c.card);
    plate(canvas, placed, c.cream, 1, hatch: true, lineAlpha: 0.55);
    return null;
  }

  void _leaf(
    Canvas canvas,
    Size size,
    double x,
    double y,
    double a,
    Color col,
    int s, {
    double len = 6,
  }) {
    final leaf = _rt(_ov(x, y, len, len * 0.5), x, y, a);
    plate(canvas, place(leaf, size), col, s, hatch: false, smooth: true);
    stroke(
      canvas,
      [
        at(x - math.cos(a) * len, y - math.sin(a) * len, size),
        at(x + math.cos(a) * len, y + math.sin(a) * len, size),
      ],
      s + 1,
      width: 0.8,
      alpha: 0.6,
      color: PencilStyle.under(col),
    );
  }

  /// Fallen leaves and two lingonberries lying on the top face.
  Path? _leaves(Canvas canvas, Size size) {
    final c = style.colors;
    final rng = math.Random(seed + 4);
    final cols = [
      c.lamp,
      c.cottage,
      Color.lerp(c.lamp, c.cottage, 0.5)!,
      c.plank,
    ];
    var x = 6.0;
    var i = 0;
    while (x < length - 6) {
      if (rng.nextDouble() < 0.6) {
        final a = (rng.nextDouble() - 0.5) * 1.2;
        _leaf(
          canvas,
          size,
          x,
          5.5 + rng.nextDouble() * 3,
          a,
          cols[i % cols.length],
          10 + i * 2,
          len: 4.5 + rng.nextDouble() * 1.5,
        );
        i++;
      }
      x += 10 + rng.nextDouble() * 22;
    }
    for (final (j, bx) in [length * 0.36, length * 0.37 + 4].indexed) {
      plate(
        canvas,
        place(_ov(bx, 8, 2.2, 2.2), size),
        c.cottage,
        80 + j,
        hatch: false,
        smooth: true,
      );
    }
    return null;
  }

  /// Moss and a few white anemones standing on the top face.
  Path? _spring(Canvas canvas, Size size) {
    final c = style.colors;
    final rng = math.Random(seed + 9);
    // Moss along the back edge.
    var x = 2.0;
    var s = 0;
    while (x < length - 4) {
      final w = 8 + rng.nextDouble() * 14;
      plate(
        canvas,
        place(_ov(x + w / 2, 17, w / 2, 2.6), size),
        Color.lerp(c.spruce, c.lamp, 0.35)!,
        10 + s++,
        hatch: false,
        smooth: true,
      );
      x += w + 10 + rng.nextDouble() * 40;
    }
    // A few white anemones.
    for (final f in [0.08, 0.2, 0.27, 0.44, 0.6, 0.72, 0.9]) {
      final fx = length * f;
      final h = 8 + rng.nextDouble() * 4;
      stroke(
        canvas,
        [at(fx, 17.5, size), at(fx + 0.6, 17.5 - h, size)],
        40 + s,
        width: 1.0,
        color: c.spruce,
      );
      for (var p = 0; p < 5; p++) {
        final a = p * 2 * math.pi / 5;
        plate(
          canvas,
          place(
            _ov(
              fx + 0.6 + math.cos(a) * 2.4,
              17.5 - h + math.sin(a) * 2.4,
              2.1,
              2.1,
            ),
            size,
          ),
          c.outline,
          50 + s * 5 + p,
          hatch: false,
          smooth: true,
        );
      }
      dot(canvas, at(fx + 0.6, 17.5 - h, size), 1.0, 90 + s, color: c.lamp);
      s++;
    }
    return null;
  }
}

/// A shelf piece in its box: standing pieces claim a flat shadow like the
/// critters do.
class PencilWhimsy extends StatelessWidget implements PaperSilhouette {
  const PencilWhimsy(
    this.kind, {
    super.key,
    required this.size,
    this.pose = 0,
    this.shadow = true,
  });

  final WhimsyKind kind;
  final Size size;

  /// See [WhimsyPainter.pose].
  final int pose;

  /// True to claim the flat floor shadow of the enclosing `StandUp`.
  final bool shadow;

  @override
  Path? silhouetteFor(Size size, PencilStyle style) =>
      WhimsyPainter(style, kind: kind, pose: pose).silhouetteAt(size);

  @override
  Widget build(BuildContext context) {
    if (shadow) PaperShadowCast.claim(context, this);
    return ExcludeSemantics(
      child: SizedBox.fromSize(
        size: size,
        child: CustomPaint(
          painter: WhimsyPainter(
            context.pencil,
            kind: kind,
            pose: pose,
          ).tiered(context),
        ),
      ),
    );
  }
}

/// The dressing of the season that lies on the top face of a step, as wide
/// as its box less the margin. It paints no shadow and takes no tap.
class PencilStepDress extends StatelessWidget {
  const PencilStepDress(
    this.kind, {
    super.key,
    required this.width,
    this.seed = 57,
  });

  /// [WhimsyKind.snow], [WhimsyKind.leaves] or [WhimsyKind.spring].
  final WhimsyKind kind;

  /// The width of the dressing's box, margin included.
  final double width;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final length = (width - 2 * WhimsyPainter.dressMargin).roundToDouble();
    return ExcludeSemantics(
      child: IgnorePointer(
        child: SizedBox.fromSize(
          size: WhimsyPainter.dressSize(kind, length),
          child: CustomPaint(
            painter: WhimsyPainter(
              context.pencil,
              kind: kind,
              length: length,
              seed: seed,
            ).tiered(context),
          ),
        ),
      ),
    );
  }
}
