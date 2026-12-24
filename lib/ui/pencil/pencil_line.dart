import 'dart:math' as math;
import 'dart:ui';

import '../../theme/app_theme.dart';
import 'pencil_geometry.dart';

/// A closed polygon walked as a pencil would: it starts at a corner,
/// wobbles in two octaves and runs [overshoot] dp past its start along the
/// last edge. Returns an open polyline.
List<Offset> handLoop(
  List<Offset> poly,
  int seed, {
  double amp = PencilTokens.wobbleFrameMin,
  double overshoot = PencilTokens.overshootMin,
  bool reverse = false,
}) {
  const spacing = PencilTokens.resample;
  const o2 = PencilTokens.wobbleOctave2;
  final rng = PencilRandom(seed);
  var p = reverse ? poly.reversed.toList() : List<Offset>.of(poly);
  final corners = cornerIndices(p);
  final start = corners.isEmpty
      ? rng.next() * p.length
      : corners[(rng.next() * corners.length).floor()].toDouble();
  final s = start.floor() % p.length;
  p = [...p.sublist(s), ...p.sublist(0, s), p[s]];
  final cum = <double>[0];
  for (var i = 1; i < p.length; i++) {
    cum.add(cum.last + (p[i] - p[i - 1]).distance);
  }
  final total = cum.last;
  final n = math.max(8, (total / spacing).round());
  final cells = math.max(
    2,
    (total / rng.range(PencilTokens.wobbleWaveMin, PencilTokens.wobbleWaveMax))
        .round(),
  );
  final n1 = PencilNoise(seed + 1, cells, wrap: true);
  final n2 = PencilNoise(seed + 2, cells * 3, wrap: true);
  double wob(double u) =>
      amp * (n1.at(u * cells) + o2 * n2.at(u * cells * 3)) / (1 + o2);
  final pts = <Offset>[];
  var seg = 0;
  var lastDir = const Offset(1, 0);
  for (var i = 0; i < n; i++) {
    final t = total * i / n;
    while (seg < p.length - 2 && cum[seg + 1] < t) {
      seg++;
    }
    final a = p[seg], b = p[seg + 1];
    final sl = cum[seg + 1] - cum[seg];
    final f = sl == 0 ? 0.0 : (t - cum[seg]) / sl;
    final pos = Offset.lerp(a, b, f)!;
    final dir = sl == 0 ? lastDir : (b - a) / sl;
    lastDir = dir;
    final d = wob(i / n);
    pts.add(Offset(pos.dx - dir.dy * d, pos.dy + dir.dx * d));
  }
  final lastEdge = p[p.length - 1] - p[p.length - 2];
  final le = lastEdge.distance == 0
      ? const Offset(1, 0)
      : lastEdge / lastEdge.distance;
  final d0 = wob(0);
  final startPt = Offset(p.first.dx - le.dy * d0, p.first.dy + le.dx * d0);
  pts.add(startPt);
  if (overshoot > 0) {
    final steps = math.max(1, (overshoot / spacing).ceil());
    for (var k = 1; k <= steps; k++) {
      pts.add(startPt + le * (overshoot * k / steps));
    }
  }
  return pts;
}

/// A tapered, pressure-varying stroke along [pts], as filled polygons (one
/// per piece between [gaps], which are arc positions where the pencil lifts).
Path ribbon(
  List<Offset> pts,
  double width, {
  int seed = 1,
  double startTaper = PencilTokens.taperStart,
  double endTaper = PencilTokens.taperEnd,
  double minF = PencilTokens.taperMin,
  double pressure = PencilTokens.pressure,
  List<(double, double)> gaps = const [],
}) {
  final n = pts.length;
  final out = Path();
  if (n < 2) return out;
  final cum = List<double>.filled(n, 0);
  for (var i = 1; i < n; i++) {
    cum[i] = cum[i - 1] + (pts[i] - pts[i - 1]).distance;
  }
  final total = cum.last;
  final noise = PencilNoise(seed, math.max(3, (total / 22).ceil() + 1));
  final bounds = <(double, double)>[];
  var from = 0.0;
  for (final g in gaps) {
    bounds.add((from, g.$1));
    from = g.$2;
  }
  bounds.add((from, total));
  for (var pi = 0; pi < bounds.length; pi++) {
    final (a, b) = bounds[pi];
    final idx = [
      for (var i = 0; i < n; i++)
        if (cum[i] >= a - 1e-6 && cum[i] <= b + 1e-6) i,
    ];
    if (idx.length < 2) continue;
    final st = pi == 0 ? startTaper : 2.5;
    final en = pi == bounds.length - 1 ? endTaper : 2.5;
    final left = <Offset>[], right = <Offset>[];
    for (var k = 0; k < idx.length; k++) {
      final i = idx[k];
      final d =
          pts[idx[math.min(idx.length - 1, k + 1)]] -
          pts[idx[math.max(0, k - 1)]];
      final dist = d.distance;
      if (dist == 0) continue;
      final nx = -d.dy / dist, ny = d.dx / dist;
      var f = 1 + pressure * noise.at(cum[i] / 22);
      final fromStart = cum[i] - a, fromEnd = b - cum[i];
      if (fromStart < st) {
        final t = fromStart / st;
        f *= minF + (1 - minF) * t * (2 - t);
      }
      if (fromEnd < en) {
        final t = fromEnd / en;
        f *= minF + (1 - minF) * t * (2 - t);
      }
      final h = width * f / 2;
      left.add(Offset(pts[i].dx + nx * h, pts[i].dy + ny * h));
      right.add(Offset(pts[i].dx - nx * h, pts[i].dy - ny * h));
    }
    if (left.length >= 2) out.addPolygon([...left, ...right.reversed], true);
  }
  return out;
}

/// The one pencil lift of an outline along [line], or none: only on a line
/// of [PencilTokens.gapEvery] or longer, at a seeded place that is not on
/// the bottom of the piece (the sliver shows there, and a lift over it reads
/// as a break in the paper).
List<(double, double)> _gaps(PencilRandom r, List<Offset> line) {
  final total = polylineLength(line, closed: false);
  if (total < PencilTokens.gapEvery || !r.chance(PencilTokens.gapChance)) {
    return const [];
  }
  final box = polygonPath(line).getBounds();
  final floor = box.bottom - box.height * PencilTokens.gapBottomShare;
  final cum = <double>[0];
  for (var i = 1; i < line.length; i++) {
    cum.add(cum.last + (line[i] - line[i - 1]).distance);
  }
  for (var tries = 0; tries < 6; tries++) {
    final a = total * r.range(0.12, 0.85);
    var i = 0;
    while (i < cum.length - 1 && cum[i] < a) {
      i++;
    }
    if (line[i].dy < floor) {
      return [(a, a + r.range(PencilTokens.gapMin, PencilTokens.gapMax))];
    }
  }
  return const [];
}

/// The pencil outline of a closed polygon: one firm tapered line that
/// overshoots one corner, and on pieces of [PencilTokens.twoPassMin] and up
/// a light second pass in the opposite direction with its own seed.
void pencilOutline(
  Canvas canvas,
  List<Offset> poly,
  Color color, {
  required double alpha,
  required double secondAlpha,
  double width = PencilTokens.lineWidth,
  int seed = 1,
  double amp = PencilTokens.wobbleFrameMin,
  bool? twoPasses,
  bool gaps = true,
  double minF = PencilTokens.taperMin,
}) {
  // A piece with no room has no outline: a tiny box leaves no points.
  if (poly.isEmpty) return;
  final rect = polygonPath(poly).getBounds();
  final big = twoPasses ?? rect.shortestSide >= PencilTokens.twoPassMin;
  final rng = PencilRandom(seed + 17);
  final ov = big
      ? rng.range(PencilTokens.overshootMin, PencilTokens.overshootMax)
      : rng.range(PencilTokens.overshootMin, 1.5);
  final paint = Paint()..color = color.withValues(alpha: alpha);
  final line = handLoop(poly, seed, amp: amp, overshoot: ov);
  canvas.drawPath(
    ribbon(
      line,
      width,
      seed: seed,
      minF: minF,
      gaps: gaps ? _gaps(rng, line) : const [],
    ),
    paint,
  );
  if (!big || secondAlpha <= 0) return;
  final second = handLoop(
    poly,
    seed + 91,
    amp: amp * 0.8,
    overshoot: 0,
    reverse: true,
  );
  final nz = PencilNoise(seed + 7, math.max(3, second.length ~/ 8));
  final shifted = <Offset>[
    for (var i = 0; i < second.length; i++)
      () {
        final d =
            second[math.min(second.length - 1, i + 1)] -
            second[math.max(0, i - 1)];
        final dist = d.distance == 0 ? 1.0 : d.distance;
        final k = PencilTokens.secondPassOffset * nz.at(i / 8);
        return Offset(
          second[i].dx - d.dy / dist * k,
          second[i].dy + d.dx / dist * k,
        );
      }(),
  ];
  paint.color = color.withValues(alpha: secondAlpha);
  canvas.drawPath(
    ribbon(
      shifted,
      width * PencilTokens.secondPassWidth,
      seed: seed + 3,
      startTaper: PencilTokens.taperStart + 2,
      endTaper: PencilTokens.taperEnd + 2,
    ),
    paint,
  );
}

/// A free hand line from [a] to [b] with a little [bow], a taper and an
/// optional light second pass: strings, underlines, the plank front edge.
void handLine(
  Canvas canvas,
  Offset a,
  Offset b,
  Color color, {
  required double alpha,
  double secondAlpha = 0,
  double width = PencilTokens.lineWidth,
  int seed = 1,
  double bow = 1.0,
  double amp = PencilTokens.wobbleSmallMin,
}) {
  final len = (b - a).distance;
  if (len < 1) return;
  final dir = (b - a) / len;
  final nrm = Offset(-dir.dy, dir.dx);
  final n = math.max(4, (len / PencilTokens.resample).ceil());
  final cells = math.max(2, (len / 70).round());
  const o2 = PencilTokens.wobbleOctave2;
  List<Offset> make(double scale, int s) {
    final n1 = PencilNoise(s, cells);
    final n2 = PencilNoise(s + 1, cells * 3);
    return [
      for (var i = 0; i <= n; i++)
        a +
            (b - a) * (i / n) +
            nrm *
                (math.sin(i / n * math.pi) * bow * scale +
                    amp *
                        scale *
                        (n1.at(i / n * cells) + o2 * n2.at(i / n * cells * 3)) /
                        (1 + o2)),
    ];
  }

  final p = Paint()..color = color.withValues(alpha: alpha);
  canvas.drawPath(ribbon(make(1, seed), width, seed: seed), p);
  if (secondAlpha > 0) {
    p.color = color.withValues(alpha: secondAlpha);
    canvas.drawPath(
      ribbon(
        make(-0.8, seed + 5).reversed.toList(),
        width * PencilTokens.secondPassWidth,
        seed: seed + 1,
        startTaper: PencilTokens.taperStart + 2,
      ),
      p,
    );
  }
}

/// Position along the light diagonal (light from the top left), 0 to 1.
double _shadeU(Offset p, Rect b) =>
    ((p.dx - b.left) / b.width + (p.dy - b.top) / b.height) / 2;

/// Parallel hatch strokes inside [region] (experiment 01): one direction,
/// each stroke in 1 to [maxPieces] pieces, some ends stopping short, three
/// pressures batched into three draw calls. With [minShade] only the part of
/// [shadeBox] whose diagonal position is past it gets strokes (the shade
/// side). Cut against the rings, so no clip is needed.
void pencilHatch(
  Canvas canvas, {
  required PencilRegion region,
  required Color color,
  required double alpha,
  double angle = PencilTokens.hatchAngle,
  double spacing = PencilTokens.hatchSpacing,
  double width = PencilTokens.hatchWidth,
  int seed = 1,
  double minShade = 0,
  Rect? shadeBox,
  double waveAmp = 0,
  double waveLen = PencilTokens.plankGrainWave,
  int maxPieces = 3,
  double endShort = PencilTokens.hatchEndShort,
  double inset = 0.8,
}) {
  if (alpha <= 0) return;
  final rng = PencilRandom(seed);
  final a = angle * math.pi / 180;
  final d = Offset(math.cos(a), math.sin(a));
  final nrm = Offset(-d.dy, d.dx);
  final box = shadeBox ?? region.bounds;
  final rt = <List<Offset>>[];
  var kMin = double.infinity, kMax = -double.infinity;
  for (final ring in region.rings) {
    final q = [
      for (final p in ring)
        Offset(p.dx * d.dx + p.dy * d.dy, p.dx * nrm.dx + p.dy * nrm.dy),
    ];
    for (final p in q) {
      kMin = math.min(kMin, p.dy);
      kMax = math.max(kMax, p.dy);
    }
    rt.add(q);
  }
  if (kMin >= kMax) return;
  final buckets = [Path(), Path(), Path()];
  final phase = rng.range(0, 2 * math.pi);
  final wl = waveLen * rng.range(0.92, 1.08);
  var k = kMin + rng.range(0.5, spacing);
  while (k < kMax) {
    final xs = <double>[];
    for (final q in rt) {
      for (var i = 0; i < q.length; i++) {
        final p0 = q[i], p1 = q[(i + 1) % q.length];
        if ((p0.dy <= k && p1.dy > k) || (p1.dy <= k && p0.dy > k)) {
          xs.add(p0.dx + (p1.dx - p0.dx) * (k - p0.dy) / (p1.dy - p0.dy));
        }
      }
    }
    xs.sort();
    for (var i = 0; i + 1 < xs.length; i += 2) {
      var t0 = xs[i] + inset, t1 = xs[i + 1] - inset;
      if (minShade > 0) {
        final ua = _shadeU(d * t0 + nrm * k, box);
        final ub = _shadeU(d * t1 + nrm * k, box);
        if (ua < minShade && ub < minShade) continue;
        if (ua < minShade) t0 += (t1 - t0) * (minShade - ua) / (ub - ua);
        if (ub < minShade) t1 = t0 + (t1 - t0) * (minShade - ua) / (ub - ua);
      }
      if (rng.chance(endShort)) t0 += rng.range(1, 3);
      if (rng.chance(endShort)) t1 -= rng.range(1, 3);
      final span = t1 - t0;
      if (span < 3) continue;
      final pieces = math.min(
        maxPieces,
        1 + (rng.next() * (span > 40 ? 2.4 : 1.4)).floor(),
      );
      var t = t0;
      for (var pc = 0; pc < pieces; pc++) {
        final remaining = t1 - t;
        if (remaining < 3) break;
        final len = pc == pieces - 1
            ? remaining
            : (span / pieces) * rng.range(0.6, 0.95);
        if (len < 3) break;
        final wob = rng.signed() * 0.35;
        final steps = math.max(3, (len / 8).ceil());
        final pts = <Offset>[
          for (var s = 0; s <= steps; s++)
            d * (t + len * s / steps) +
                nrm *
                    (k +
                        wob * math.sin(s / steps * math.pi) +
                        (waveAmp > 0
                            ? waveAmp *
                                  math.sin(
                                    (t + len * s / steps) * 2 * math.pi / wl +
                                        phase,
                                  )
                            : 0)),
        ];
        buckets[(rng.next() * 3).floor()].addPath(
          ribbon(
            pts,
            width * rng.range(0.9, 1.1),
            seed: seed + pc + k.floor(),
            startTaper: 4,
            endTaper: 4,
            minF: 0.3,
            pressure: 0.1,
          ),
          Offset.zero,
        );
        t += len + rng.range(1, 8);
      }
    }
    k += spacing * rng.range(0.9, 1.1);
  }
  const mult = [0.62, 0.85, 1.0];
  for (var i = 0; i < 3; i++) {
    canvas.drawPath(
      buckets[i],
      Paint()
        ..color = color.withValues(
          alpha: (color.a * alpha * mult[i]).clamp(0.0, 1.0),
        ),
    );
  }
}

/// The flat paper-edge sliver: [piece] shifted by [offset], one flat fill,
/// no blur. Used at rest and, with a growing offset, under a pressed piece.
void paintSliver(Canvas canvas, Path piece, Offset offset, Color color) {
  if (offset == Offset.zero) return;
  canvas.drawPath(piece.shift(offset), Paint()..color = color);
}
