import 'dart:typed_data';
import 'dart:ui' show Offset;

/// The edges of what is drawn in a picture: one closed ring for each outline
/// and each hole (the inside of a mug's handle), from the alpha of [rgba]
/// ([width] by [height] pixels). A pixel counts from half opaque on, so a soft
/// shadow does not. The points are shares of the longer side, with the picture
/// centred in the square; small specks are left out. Empty for a picture that
/// is opaque to its edges (a plain photo) or has nothing in it.
List<List<Offset>> maskRings(Uint8List rgba, int width, int height) {
  bool on(int x, int y) =>
      x >= 0 &&
      y >= 0 &&
      x < width &&
      y < height &&
      rgba[(y * width + x) * 4 + 3] >= 128;
  if (on(0, 0) && on(width - 1, 0) && on(0, height - 1)) return const [];

  // Every pixel side between inside and outside, as a step from corner to
  // corner that keeps the inside on its right.
  final row = width + 1;
  final next = <int, List<int>>{};
  void side(int x0, int y0, int x1, int y1) =>
      (next[y0 * row + x0] ??= []).add(y1 * row + x1);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (!on(x, y)) continue;
      if (!on(x, y - 1)) side(x, y, x + 1, y);
      if (!on(x + 1, y)) side(x + 1, y, x + 1, y + 1);
      if (!on(x, y + 1)) side(x + 1, y + 1, x, y + 1);
      if (!on(x - 1, y)) side(x, y + 1, x, y);
    }
  }

  final longest = width > height ? width : height;
  final dx = (longest - width) / 2, dy = (longest - height) / 2;
  final rings = <List<Offset>>[];
  while (next.isNotEmpty) {
    final start = next.keys.first;
    final corners = <Offset>[];
    var at = start;
    do {
      corners.add(Offset((at % row).toDouble(), (at ~/ row).toDouble()));
      final ways = next[at]!;
      final to = ways.removeLast();
      if (ways.isEmpty) next.remove(at);
      at = to;
    } while (at != start);
    if (corners.length < longest / 4) continue;
    rings.add([
      for (final p in _smooth(corners))
        Offset((p.dx + dx) / longest, (p.dy + dy) / longest),
    ]);
  }
  return rings;
}

/// The closed [ring] with its pixel stairs worn off: each point is the mean of
/// the five around it.
List<Offset> _smooth(List<Offset> ring) {
  final n = ring.length;
  return [
    for (var i = 0; i < n; i++)
      [for (var k = -2; k <= 2; k++) ring[(i + k + n) % n]]
              .reduce((a, b) => a + b) /
          5,
  ];
}

/// The [rings] without the holes in them (the inside of a mug's handle): those
/// that turn the same way as the largest one.
List<List<Offset>> outerRings(List<List<Offset>> rings) {
  var largest = 0.0;
  final areas = [for (final ring in rings) _area(ring)];
  for (final area in areas) {
    if (area.abs() > largest.abs()) largest = area;
  }
  return [
    for (final (i, ring) in rings.indexed)
      if (areas[i] * largest > 0) ring,
  ];
}

/// The area inside [ring], below zero when it turns the other way.
double _area(List<Offset> ring) {
  var sum = 0.0;
  for (var i = 0; i < ring.length; i++) {
    final a = ring[i], b = ring[(i + 1) % ring.length];
    sum += a.dx * b.dy - b.dx * a.dy;
  }
  return sum / 2;
}
