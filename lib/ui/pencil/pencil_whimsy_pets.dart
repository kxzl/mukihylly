part of 'pencil_critters.dart';

// The hedgehog and the fox (owner decision, 2026-12-21): two more critters in
// the recipe of the cat, the bird and the dog. Their key frames are poses of
// one picture each, see [CritterPainter.pose].

Path _ov(double cx, double cy, double rx, double ry) =>
    CritterPainter._oval(cx, cy, rx, ry);

Path _pg(List<(double, double)> pts) => CritterPainter._poly(pts);

Path _un(List<Path> parts) => CritterPainter._union(parts);

Path _rt(Path p, double cx, double cy, double angle) =>
    CritterPainter._rot(p, cx, cy, angle);

/// A ring of quills round (cx, cy) from angle [a0] to [a1]: [n] spikes, the
/// tips at the full radius and the roots a little inside.
Path _spikes(
  double cx,
  double cy,
  double rx,
  double ry,
  double a0,
  double a1,
  int n,
) {
  final pts = <(double, double)>[];
  for (var i = 0; i <= 2 * n; i++) {
    final a = a0 + (a1 - a0) * i / (2 * n);
    final f = i.isEven ? 0.84 : 1.0;
    pts.add((cx + math.cos(a) * rx * f, cy + math.sin(a) * ry * f));
  }
  pts.add((cx, cy));
  return _pg(pts);
}

/// The two new critters, drawn by [CritterPainter].
extension _WhimsyPets on CritterPainter {
  /// A hedgehog walking left. Pose 1 curled in a ball, pose 2 nose up.
  Path? _hedgehog(Canvas canvas, Size size) {
    final c = style.colors;
    final quill = c.plankEdge;
    final face = Color.lerp(c.card, c.lamp, 0.35)!;
    if (pose == 1) {
      final ball = _spikes(44, 30, 24, 22, -math.pi, math.pi, 15);
      final snout = _pg(const [(28, 40), (16, 46), (30, 50)]);
      final cut = paintMargin(canvas, place(_un([ball, snout]), size));
      plate(canvas, place(ball, size), quill, 1);
      plate(canvas, place(_ov(42, 34, 13, 10), size), face, 2, smooth: true);
      plate(canvas, place(snout, size), face, 3, hatch: false);
      dot(canvas, at(17, 46, size), 1.8, 4);
      // A closed eye and pale quill marks.
      stroke(
        canvas,
        _curve(size, (t) => (33 + 5 * t, 38 + math.sin(t * math.pi) * 1.4), 6),
        5,
      );
      for (var i = 0; i < 7; i++) {
        final a = -math.pi * 0.95 + i * 0.32;
        stroke(
          canvas,
          [
            at(44 + math.cos(a) * 12, 30 + math.sin(a) * 11, size),
            at(44 + math.cos(a) * 19, 30 + math.sin(a) * 18, size),
          ],
          10 + i,
          width: 1.1,
          alpha: 0.7,
          color: c.card,
        );
      }
      return cut;
    }
    final lift = pose == 2 ? -0.28 : 0.0;
    final back = _spikes(52, 40, 32, 26, -math.pi * 1.02, 0.08, 13);
    final head0 = Path()
      ..moveTo(36, 30)
      ..cubicTo(26, 26, 12, 32, 3, 40)
      ..cubicTo(12, 46, 28, 48, 38, 46)
      ..close();
    final head = _rt(head0, 34, 40, lift);
    final ear = _rt(_ov(30, 31, 3.6, 3.6), 34, 40, lift);
    final belly = _ov(50, 44, 26, 7);
    final feet = [_ov(28, 50, 4.5, 2.4), _ov(64, 50, 4.5, 2.4)];
    final cut = paintMargin(
      canvas,
      place(_un([back, head, ear, belly, ...feet]), size),
    );
    for (final (i, f) in feet.indexed) {
      plate(
        canvas,
        place(f, size),
        c.inkFixedSoft,
        20 + i,
        hatch: false,
        smooth: true,
      );
    }
    plate(canvas, place(belly, size), face, 1, hatch: false, smooth: true);
    plate(canvas, place(back, size), quill, 2);
    // Pale quill tips.
    for (var i = 0; i < 9; i++) {
      final a = -math.pi * 0.92 + i * 0.36;
      stroke(
        canvas,
        [
          at(52 + math.cos(a) * 16, 40 + math.sin(a) * 13, size),
          at(52 + math.cos(a) * 27, 40 + math.sin(a) * 22, size),
        ],
        30 + i,
        width: 1.1,
        alpha: 0.75,
        color: c.card,
      );
    }
    plate(canvas, place(head, size), face, 3);
    plate(canvas, place(ear, size), face, 4, hatch: false, smooth: true);
    Offset hp(double x, double y) {
      final q = MatrixUtils.transformPoint(
        Matrix4.identity()
          ..translateByDouble(34, 40, 0, 1)
          ..rotateZ(lift)
          ..translateByDouble(-34, -40, 0, 1),
        Offset(x, y),
      );
      return at(q.dx, q.dy, size);
    }

    dot(canvas, hp(4, 40), 2.2, 5);
    dot(canvas, hp(20, 36), 1.6, 6);
    dot(canvas, hp(19.5, 35.4), 0.5, 7, color: c.card);
    return cut;
  }

  /// A fox head that looks over an edge: the paper stops at the chin. Pose 1
  /// has the eyes shut and the ears tipped (a smile).
  Path? _fox(Canvas canvas, Size size) {
    final c = style.colors;
    final fur = Color.lerp(c.lamp, c.cottage, 0.42)!;
    final tip = pose == 1 ? 0.22 : 0.0;
    final earL = _rt(_pg(const [(10, 26), (14, 0), (30, 16)]), 20, 20, -tip);
    final earR = _rt(_pg(const [(40, 16), (56, 0), (60, 26)]), 50, 20, tip);
    final head = Path()
      ..moveTo(3, 46)
      ..cubicTo(0, 28, 14, 13, 35, 13)
      ..cubicTo(56, 13, 70, 28, 67, 46)
      ..close();
    final cut = paintMargin(canvas, place(_un([head, earL, earR]), size));
    plate(canvas, place(earL, size), fur, 1, hatch: false);
    plate(canvas, place(earR, size), fur, 2, hatch: false);
    for (final e in [
      _rt(_pg(const [(15, 22), (17, 6), (26, 16)]), 20, 20, -tip),
      _rt(_pg(const [(44, 16), (53, 6), (55, 22)]), 50, 20, tip),
    ]) {
      canvas.drawPath(
        place(e, size),
        Paint()..color = c.inkFixed.withValues(alpha: 0.75),
      );
    }
    plate(canvas, place(head, size), fur, 3);
    for (final (i, (cx, rx)) in const [(18.0, 12.0), (52.0, 12.0)].indexed) {
      plate(
        canvas,
        place(_ov(cx, 41, rx, 7), size),
        c.card,
        4 + i,
        hatch: false,
        smooth: true,
      );
    }
    plate(
      canvas,
      place(_ov(35, 40, 9, 7), size),
      c.card,
      6,
      hatch: false,
      smooth: true,
    );
    dot(canvas, at(35, 35, size), 2.6, 7);
    for (final (i, x) in const [25.0, 45.0].indexed) {
      if (pose == 1) {
        stroke(
          canvas,
          _curve(
            size,
            (t) => (x - 4 + 8 * t, 29 - math.sin(t * math.pi) * 2.2),
            8,
          ),
          8 + i,
          width: 1.4,
        );
      } else {
        dot(canvas, at(x, 29, size), 2.1, 8 + i);
        dot(canvas, at(x - 0.6, 28.3, size), 0.7, 10 + i, color: c.card);
      }
    }
    stroke(
      canvas,
      _curve(size, (t) => (31 + 8 * t, 41 + math.sin(t * math.pi) * 1.4), 8),
      12,
      width: 1.0,
      alpha: 0.8,
    );
    return cut;
  }
}
