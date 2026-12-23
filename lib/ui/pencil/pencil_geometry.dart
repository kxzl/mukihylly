import 'dart:math' as math;
import 'dart:ui';

import '../../theme/app_theme.dart';

/// Small seeded random generator (xorshift32): the same seed gives the same
/// drawing on every platform, so nothing is re-wobbled per frame.
class PencilRandom {
  PencilRandom(int seed)
    : _s = ((seed & 0xFFFFF) * 0x9E3779B1 + 0x7F4A7C15) & 0xFFFFFFFF {
    if (_s == 0) _s = 0x1234567;
    for (var i = 0; i < 4; i++) {
      next();
    }
  }

  int _s;

  /// Uniform in [0, 1).
  double next() {
    _s ^= (_s << 13) & 0xFFFFFFFF;
    _s ^= _s >> 17;
    _s ^= (_s << 5) & 0xFFFFFFFF;
    return _s / 4294967296.0;
  }

  double range(double a, double b) => a + (b - a) * next();

  /// Uniform in [-1, 1).
  double signed() => next() * 2 - 1;
  bool chance(double p) => next() < p;
}

/// Smooth 1D value noise in [-1, 1] over [cells] cells. With [wrap] the end
/// meets the start (for closed outlines).
class PencilNoise {
  PencilNoise(int seed, this.cells, {this.wrap = false}) {
    final r = PencilRandom(seed);
    _v = List<double>.generate(cells + 2, (_) => r.signed());
    if (wrap) {
      _v[cells] = _v[0];
      _v[cells + 1] = _v[1];
    }
  }

  final int cells;
  final bool wrap;
  late final List<double> _v;

  double at(double t) {
    final tt = wrap ? t % cells : t.clamp(0.0, cells.toDouble());
    final i = tt.floor().clamp(0, cells);
    final f = tt - tt.floor();
    final s = f * f * (3 - 2 * f);
    return _v[i] + (_v[i + 1] - _v[i]) * s;
  }
}

/// A stable hash of a list index: rotations and seeds that do not change on
/// scroll.
int pencilHash(int i) {
  var x = _mul32((i + 1) & 0xFFFFFFFF, 0x9E3779B1);
  x ^= x >> 15;
  x = _mul32(x, 0x85EBCA6B);
  x ^= x >> 13;
  return x & 0x7FFFFFFF;
}

/// [a] * [b] modulo 2^32 for 32-bit [a] and [b], in 16-bit halves so no
/// product passes 2^53: the same on the VM and on the web.
int _mul32(int a, int b) =>
    ((a & 0xFFFF) * b + ((((a >> 16) * b) & 0xFFFF) << 16)) & 0xFFFFFFFF;

/// [pencilHash] over the code units of [text]: stable on every platform,
/// unlike `String.hashCode`.
int pencilHashText(String text) {
  var h = 17;
  for (final u in text.codeUnits) {
    h = pencilHash(h ^ u);
  }
  return h;
}

/// A small seeded rotation in radians for item [index]: size between [min]
/// and [max] degrees, sign from the hash.
double pencilTilt(int index, double min, double max) {
  final h = pencilHash(index);
  final size = min + (max - min) * ((h >> 3) % 1000) / 1000;
  return (h & 1) == 0 ? size * math.pi / 180 : -size * math.pi / 180;
}

/// Dense closed polyline of the first contour of [path], about one point per
/// [step] dp.
List<Offset> densify(Path path, {double step = 1.0}) {
  final metrics = path.computeMetrics().iterator;
  if (!metrics.moveNext()) return const [];
  final m = metrics.current;
  final n = math.max(8, (m.length / step).ceil());
  return [
    for (var i = 0; i < n; i++)
      m.getTangentForOffset(m.length * i / n)!.position,
  ];
}

/// A rounded rectangle path, radius clamped to half the short side.
Path roundedRectPath(Rect r, double radius) => Path()
  ..addRRect(
    RRect.fromRectAndRadius(
      r,
      Radius.circular(math.min(radius, r.shortestSide / 2)),
    ),
  );

/// A closed polygon as a path.
Path polygonPath(List<Offset> pts) => Path()..addPolygon(pts, true);

/// [p] moved by [o].
List<Offset> shiftPolygon(List<Offset> p, Offset o) => [
  for (final q in p) q + o,
];

/// A region made of rings, filled even-odd (a ring inside a ring is a hole).
/// Hatching is cut against the rings, so it needs no clip.
class PencilRegion {
  const PencilRegion(this.rings);

  final List<List<Offset>> rings;

  Path get path {
    final p = Path()..fillType = PathFillType.evenOdd;
    for (final r in rings) {
      p.addPolygon(r, true);
    }
    return p;
  }

  Rect get bounds => path.getBounds();

  PencilRegion shifted(Offset o) =>
      PencilRegion([for (final r in rings) shiftPolygon(r, o)]);
}

/// The scissor cut (experiment 03): straight facets between sparse
/// vertices of the dense closed polyline [dense].
///
/// Straight runs get a vertex every [straightMin] to [straightMax] dp, curved
/// runs every 6 to 10 dp (a corner of radius 14 to 20 is 2 or 3 facets).
/// Every vertex is pushed sideways by up to [jitter]. A vertex sits exactly
/// where a run turns from straight to curved, so corners are not cut off.
List<Offset> scissorCut(
  List<Offset> dense,
  int seed, {
  double jitter = PencilTokens.cutJitter,
  double straightMin = PencilTokens.cutStraightMin,
  double straightMax = PencilTokens.cutStraightMax,
}) {
  final rng = PencilRandom(seed);
  final n = dense.length;
  if (n < 12) return dense;
  const w = 5;
  final curved = List<bool>.filled(n, false);
  for (var i = 0; i < n; i++) {
    final a = dense[(i - w + n) % n], b = dense[i], c = dense[(i + w) % n];
    final a1 = math.atan2(b.dy - a.dy, b.dx - a.dx);
    final a2 = math.atan2(c.dy - b.dy, c.dx - b.dx);
    final turn = ((a2 - a1 + math.pi) % (2 * math.pi) - math.pi).abs();
    curved[i] = turn > PencilTokens.cutCurveTurn;
  }
  var s0 = 0;
  for (var i = 0; i < n; i++) {
    if (curved[i] != curved[(i + n - 1) % n]) {
      s0 = i;
      break;
    }
  }
  final runs = <(int, int, bool)>[];
  var i = 0;
  while (i < n) {
    final c = curved[(s0 + i) % n];
    var j = i;
    while (j < n && curved[(s0 + j) % n] == c) {
      j++;
    }
    runs.add((i, j - i, c));
    i = j;
  }
  final verts = <int>[];
  for (final (start, len, isCurved) in runs) {
    if (isCurved) {
      var count = math.max(
        1,
        (len / rng.range(PencilTokens.cutCurveMin, PencilTokens.cutCurveMax))
            .round(),
      );
      if (len <= 34) count = math.min(count, 3);
      if (len >= 14) count = math.max(count, 2);
      for (var k = 0; k < count; k++) {
        verts.add(start + (len * k / count).round());
      }
    } else {
      final count = math.max(
        1,
        (len / rng.range(straightMin, straightMax)).round(),
      );
      for (var k = 0; k < count; k++) {
        final pos = k == 0 ? 0.0 : len * (k + rng.range(-0.25, 0.25)) / count;
        verts.add(start + pos.round());
      }
    }
  }
  final out = <Offset>[];
  var o = 0.0;
  for (final v in verts) {
    final p = dense[(s0 + v) % n];
    final a = dense[(s0 + v - 3 + n * 2) % n];
    final b = dense[(s0 + v + 3) % n];
    final d = b - a;
    final dist = d.distance == 0 ? 1.0 : d.distance;
    o = (o * 0.4 + rng.range(-jitter, jitter)).clamp(-jitter, jitter);
    out.add(Offset(p.dx - d.dy / dist * o, p.dy + d.dx / dist * o));
  }
  return out;
}

/// A scissor-cut rounded rectangle.
List<Offset> scissorRect(
  Rect r,
  double radius,
  int seed, {
  double jitter = PencilTokens.cutJitter,
  double straightMin = PencilTokens.cutStraightMin,
  double straightMax = PencilTokens.cutStraightMax,
}) => scissorCut(
  densify(roundedRectPath(r, radius)),
  seed,
  jitter: jitter,
  straightMin: straightMin,
  straightMax: straightMax,
);

/// A scissor-cut oval.
List<Offset> scissorOval(
  Rect r,
  int seed, {
  double jitter = PencilTokens.cutJitterSmall,
}) => scissorCut(densify(Path()..addOval(r)), seed, jitter: jitter);

/// A small irregular disc as [n] vertices (punched holes, nails, dots).
List<Offset> blobPolygon(Offset c, double r, int seed, int n) {
  final g = PencilRandom(seed);
  final a0 = g.range(0, math.pi);
  return [
    for (var i = 0; i < n; i++)
      c +
          Offset(
                math.cos(a0 + i * 2 * math.pi / n),
                math.sin(a0 + i * 2 * math.pi / n),
              ) *
              (r * g.range(0.88, 1.08)),
  ];
}

/// The corner vertices (turn above [minTurn] radians) of a closed polygon.
List<int> cornerIndices(List<Offset> p, {double minTurn = 0.25}) {
  final n = p.length;
  final out = <int>[];
  for (var i = 0; i < n; i++) {
    final a = p[(i + n - 1) % n], b = p[i], c = p[(i + 1) % n];
    final a1 = math.atan2(b.dy - a.dy, b.dx - a.dx);
    final a2 = math.atan2(c.dy - b.dy, c.dx - b.dx);
    final turn = ((a2 - a1 + math.pi) % (2 * math.pi) - math.pi).abs();
    if (turn > minTurn) out.add(i);
  }
  return out;
}

/// Length of a polyline, closed or open.
double polylineLength(List<Offset> p, {bool closed = true}) {
  var l = 0.0;
  for (var i = 0; i < p.length - 1; i++) {
    l += (p[i + 1] - p[i]).distance;
  }
  if (closed && p.length > 1) l += (p.first - p.last).distance;
  return l;
}

/// The off-register shift of a colour plate against its ink line: one page
/// offset plus a small seeded jitter, never longer than the maximum.
Offset plateShift(int seed) {
  final r = PencilRandom(seed * 7 + 3);
  var o =
      PencilTokens.plateOffset +
      Offset(
        r.signed() * PencilTokens.plateJitter,
        r.signed() * PencilTokens.plateJitter,
      );
  if (o.distance > PencilTokens.plateMax) {
    o = o / o.distance * PencilTokens.plateMax;
  }
  return o;
}

/// A seeded value between [a] and [b] (per-element wobble amplitude).
double seededRange(int seed, double a, double b) =>
    PencilRandom(seed + 555).range(a, b);

/// Tokens of the pop-up book pieces of the kit (die-cut mugs, steps, tab
/// tags, critters, trees). The book tokens of the foundation
/// package (`BookTokens`) own the page-level numbers; these are the shapes.
abstract final class PencilPopUp {
  /// The white paper margin round a die-cut piece, in dp (owner decision D7).
  static const double dieCutMargin = BookTokens.dieCutMargin;

  /// The room under a die-cut mug, below its margin, for the shadow under its
  /// foot (there is no tab).
  static const double mugSlotRoom = 8;

  /// The flat shadow under a paper tag you can pull (a button, a choice not
  /// taken): offset right and down, never blurred. It says "tap me", so
  /// nothing else on a page of the book has it.
  static const Offset tagShadow = Offset(3, 4);

  /// Its ink alpha on a light page. At night no shadow shows, so there it is
  /// the edge of thick paper, in pencil.
  static const double tagShadowAlpha = .55;

  /// Ink alpha of the cast shadow of a standing piece by day and at night (a
  /// dark ink in both).
  static const double shadowAlphaDay = BookTokens.shadowAlphaDay,
      shadowAlphaNight = BookTokens.shadowAlphaNight;

  /// The default height of a V-fold step (its top face and front lip are
  /// `StepPainter.top` and `StepPainter.lip`).
  static const double stepHeight = 26;

  /// The dashes of a missing mug or an empty place: dash and gap in dp.
  static const double dashLength = 5, dashGap = 3.5;

  /// The tag of a button: the slot it comes out of at its start, the round
  /// of its free corners and the notch for the thumb at its end (dp).
  static const double slotWidth = 6, tagRound = 12, tagNotch = 6;

  /// The corner radius of a straight tag: a choice, or a button that is off.
  static const double choiceRound = 6;

  /// A slip field: room taken at each end by its slot line.
  static const double slipSlot = 10;

  /// A frame tree is this wide as a share of its height.
  static const double treeAspect = 0.22;
}

/// The signed area of a closed polygon: positive when it runs clockwise on
/// a y-down screen.
double polygonArea(List<Offset> p) {
  var a = 0.0;
  for (var i = 0; i < p.length; i++) {
    final q = p[(i + 1) % p.length];
    a += p[i].dx * q.dy - q.dx * p[i].dy;
  }
  return a / 2;
}

/// Every contour of [path] as a dense closed polygon, one point about every
/// [step] dp (an open contour is closed).
List<List<Offset>> contourPolygons(Path path, {double step = 1.0}) {
  final out = <List<Offset>>[];
  for (final m in path.computeMetrics()) {
    if (m.length < 2) continue;
    final n = math.max(8, (m.length / step).ceil());
    out.add([
      for (var i = 0; i < n; i++)
        m.getTangentForOffset(m.length * i / n)!.position,
    ]);
  }
  return out;
}

/// The closed polygon [dense] moved by [d] along its normals: outwards for a
/// positive [d], inwards for a negative one, whichever way it winds.
List<Offset> offsetPolygon(List<Offset> dense, double d) {
  final n = dense.length;
  if (n < 3) return dense;
  final s = polygonArea(dense) > 0 ? 1.0 : -1.0;
  return [
    for (var i = 0; i < n; i++)
      () {
        final t = dense[(i + 2) % n] - dense[(i + n - 2) % n];
        final l = t.distance;
        if (l == 0) return dense[i];
        return dense[i] + Offset(t.dy, -t.dx) / l * d * s;
      }(),
  ];
}

/// The die-cut margin of a silhouette: [silhouette] grown by [margin], cut
/// with scissors, as one path to fill even-odd. A hole of the silhouette (a
/// mug handle) shrinks by the margin, and closes up when it is no wider than
/// twice the margin.
Path dieCutPath(
  Path silhouette,
  double margin,
  int seed, {
  double jitter = PencilTokens.cutJitterSmall,
}) {
  final rings = contourPolygons(silhouette)
    ..sort((a, b) => polygonArea(b).abs().compareTo(polygonArea(a).abs()));
  if (rings.isEmpty) return Path();
  final outer = polygonPath(rings.first);
  final out = Path()..fillType = PathFillType.evenOdd;
  for (var i = 0; i < rings.length; i++) {
    final ring = rings[i];
    if (i > 0 && outer.contains(ring.first)) {
      final b = polygonPath(ring).getBounds();
      if (b.shortestSide <= 2 * margin + 2) continue;
      out.addPolygon(offsetPolygon(ring, -margin), true);
    } else {
      out.addPolygon(
        scissorCut(offsetPolygon(ring, margin), seed + i * 7, jitter: jitter),
        true,
      );
    }
  }
  return out;
}

/// The cast shadow ink of a standing piece: a dark ink at the fixed alpha of
/// the theme.
extension PencilShadowInk on PencilStyle {
  Color get shadowInk => colors.inkFixed.withValues(
    alpha: isDark ? PencilPopUp.shadowAlphaNight : PencilPopUp.shadowAlphaDay,
  );

  /// What shows under a paper tag you can pull (see [PencilPopUp.tagShadow]).
  Color get tagEdge => clear.on
      ? PencilTokens.clearTagEdge
      : isDark
      ? colors.pencil
      : colors.inkFixed.withValues(alpha: PencilPopUp.tagShadowAlpha);
}
