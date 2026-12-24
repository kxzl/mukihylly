// Every look must work without colour. Every pair of colours whose
// difference says something, or that a sign needs to be seen, is checked as
// drawn, in the three kinds of colour blindness at full strength and in grey,
// in light and dark. Simulation: Machado, Oliveira and Fernandes, "A
// physiologically-based model for simulation of color vision deficiency",
// IEEE TVCG 15(6), 2009, severity 1.0, on linear sRGB. Difference: CIEDE2000.
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart';

const _sights = <String, List<List<double>>>{
  'normal': [
    [1, 0, 0],
    [0, 1, 0],
    [0, 0, 1],
  ],
  'protan': [
    [0.152286, 1.052583, -0.204868],
    [0.114503, 0.786281, 0.099216],
    [-0.003882, -0.048116, 1.051998],
  ],
  'deutan': [
    [0.367322, 0.860646, -0.227968],
    [0.280085, 0.672501, 0.047413],
    [-0.011820, 0.042940, 0.968881],
  ],
  'tritan': [
    [1.255528, -0.076749, -0.178779],
    [-0.078411, 0.930809, 0.147602],
    [0.004733, 0.691367, 0.303900],
  ],
  // Luminance alone.
  'grey': [
    [0.2126, 0.7152, 0.0722],
    [0.2126, 0.7152, 0.0722],
    [0.2126, 0.7152, 0.0722],
  ],
};

double _linear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _encode(double l) {
  final v = l.clamp(0.0, 1.0);
  return v <= 0.0031308 ? v * 12.92 : 1.055 * math.pow(v, 1 / 2.4) - 0.055;
}

/// [colour] (opaque) as [sight] sees it.
Color see(String sight, Color colour) {
  final rgb = [_linear(colour.r), _linear(colour.g), _linear(colour.b)];
  double row(List<double> m) =>
      _encode(m[0] * rgb[0] + m[1] * rgb[1] + m[2] * rgb[2]);
  final m = _sights[sight]!;
  return Color.from(
    alpha: 1,
    red: row(m[0]),
    green: row(m[1]),
    blue: row(m[2]),
  );
}

/// WCAG 2 contrast ratio of two opaque colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

List<double> _lab(Color c) {
  final r = _linear(c.r), g = _linear(c.g), b = _linear(c.b);
  double f(double t) => t > 216 / 24389
      ? math.pow(t, 1 / 3).toDouble()
      : (24389 / 27 * t + 16) / 116;
  final x = f((0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047);
  final y = f(0.2126729 * r + 0.7151522 * g + 0.0721750 * b);
  final z = f((0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883);
  return [116 * y - 16, 500 * (x - y), 200 * (y - z)];
}

/// CIEDE2000 (Sharma, Wu, Dalal 2005).
double deltaE(List<double> one, List<double> two) {
  const deg = math.pi / 180;
  double hypot(double a, double b) => math.sqrt(a * a + b * b);
  double pow7(double c) => math.pow(c, 7).toDouble();
  final k = pow7(25);
  final c0 = (hypot(one[1], one[2]) + hypot(two[1], two[2])) / 2;
  final g = 0.5 * (1 - math.sqrt(pow7(c0) / (pow7(c0) + k)));
  final a1 = one[1] * (1 + g), a2 = two[1] * (1 + g);
  final c1 = hypot(a1, one[2]), c2 = hypot(a2, two[2]);
  final h1 = (math.atan2(one[2], a1) / deg) % 360;
  final h2 = (math.atan2(two[2], a2) / deg) % 360;
  final grey = c1 * c2 == 0;
  final dh = grey ? 0.0 : (h2 - h1 + 180) % 360 - 180;
  final dH = 2 * math.sqrt(c1 * c2) * math.sin(dh / 2 * deg);
  final l = (one[0] + two[0]) / 2, c = (c1 + c2) / 2;
  final sum = h1 + h2;
  final h = grey
      ? sum
      : (h1 - h2).abs() <= 180
      ? sum / 2
      : (sum < 360 ? sum + 360 : sum - 360) / 2;
  final t =
      1 -
      0.17 * math.cos((h - 30) * deg) +
      0.24 * math.cos(2 * h * deg) +
      0.32 * math.cos((3 * h + 6) * deg) -
      0.2 * math.cos((4 * h - 63) * deg);
  final l50 = (l - 50) * (l - 50);
  final sl = 1 + 0.015 * l50 / math.sqrt(20 + l50);
  final sc = 1 + 0.045 * c, sh = 1 + 0.015 * c * t;
  final rt =
      -2 *
      math.sqrt(pow7(c) / (pow7(c) + k)) *
      math.sin(60 * math.exp(-math.pow((h - 275) / 25, 2)) * deg);
  final x = (two[0] - one[0]) / sl, y = (c2 - c1) / sc, z = dH / sh;
  return math.sqrt(x * x + y * y + z * z + rt * y * z);
}

void main() {
  test('the simulation and the difference give the published values', () {
    // White and grey stay; red as red-green blindness shows it.
    for (final sight in _sights.keys) {
      expect(see(sight, const Color(0xFFFFFFFF)).toARGB32(), 0xFFFFFFFF);
    }
    const red = Color(0xFFFF0000);
    expect(see('protan', red).toARGB32(), 0xFF6D5F00);
    expect(see('deutan', red).toARGB32(), 0xFFA39000);
    expect(see('grey', red).toARGB32(), 0xFF7F7F7F);
    // Test pairs 1 and 17 of Sharma, Wu and Dalal.
    expect(
      deltaE([50, 2.6772, -79.7751], [50, 0, -82.7485]),
      closeTo(2.0425, 0.0001),
    );
    expect(deltaE([50, 2.5, 0], [73, 25, -18]), closeTo(27.1492, 0.0001));
  });

  for (final (mode, theme) in [
    ('light', AppTheme.light),
    ('dark', AppTheme.dark),
    ('Clear light', AppTheme.clearLight),
    ('Clear dark', AppTheme.clearDark),
  ]) {
    final style = theme.extension<PencilStyle>()!;
    final c = style.colors;
    Color on(Color top, double alpha, Color under) =>
        Color.alphaBlend(top.withValues(alpha: alpha), under);

    // The faces of the paper tags (`TagButtonPainter`).
    final other = c.card;
    final main = on(c.primary, style.primaryWash, c.card);
    final chosen = style.clear ? c.ink : on(c.lavender, style.chipWash, c.card);
    final onChosen = TagButtonPainter.ink(style, TagLook.chosen);
    final missing = style.clear ? 1.0 : HomeBookTokens.missingLine;
    // The Clear look asks more: edges and signs 4.5:1, words 7:1.
    final edge = style.clear ? 4.5 : 3.0, word = style.clear ? 7.0 : 4.5;
    // The paper a sign can stand on: at night also the lit middle.
    final papers = [
      c.paper,
      c.card,
      if (style.isDark && !style.clear) LampTokens.steps.last,
    ];
    Color line(Color under) => on(c.ink, style.lineAlpha, under);
    Color dashes(Color under) => on(c.ink, missing, under);

    // Two looks that mean different things. Beside the colour each has a
    // second sign, named here; the colours still have to differ by
    // themselves. A button that is off is not here: it has no line and no
    // shadow, and WCAG asks no contrast of it.
    final states = <String, (Color, Color)>{
      // Also the hatched band, and the words.
      'main action or safe answer, and any other': (main, other),
      // Also the check mark.
      'chosen and not chosen': (chosen, other),
    };
    // What has to be seen: WCAG 1.4.11 wants 3:1, words 4.5:1.
    final signs = <String, (Color, Color, double)>{
      for (final (i, paper) in papers.indexed) ...{
        'outline of a button, field or card, paper $i': (
          line(paper),
          paper,
          edge,
        ),
        'dashed line of a missing mug, paper $i': (dashes(paper), paper, edge),
        'green disc of "You have it", paper $i': (c.spruce, paper, edge),
      },
      'tick on the green disc': (c.paper, c.spruce, edge),
      'words on the main tag': (style.onPrimaryWash, main, word),
      'words on the other tag': (c.ink, other, word),
      'words on the chosen tag': (onChosen, chosen, word),
      'check mark on the chosen tag': (onChosen, chosen, edge),
    };

    for (final sight in _sights.keys) {
      test('$mode, $sight: states that differ still look different', () {
        for (final MapEntry(key: what, value: (a, b)) in states.entries) {
          final difference = deltaE(_lab(see(sight, a)), _lab(see(sight, b)));
          // About 2 is just visible; 5 is seen at a glance side by side.
          expect(difference, greaterThan(5), reason: what);
        }
        // The red answer is the safe one: it has to stand apart by lightness
        // too, not only by hue (dark mode failed this with a thin red).
        final (red, white) = states.values.first;
        expect(
          deltaE(_lab(see(sight, red)), _lab(see(sight, white))),
          greaterThan(14),
        );
        expect(
          contrast(see(sight, red), see(sight, white)),
          greaterThanOrEqualTo(1.6),
        );
      });

      test('$mode, $sight: signs, lines and words stand out', () {
        for (final MapEntry(key: what, value: (a, b, least)) in signs.entries) {
          expect(
            contrast(see(sight, a), see(sight, b)),
            greaterThanOrEqualTo(least),
            reason: what,
          );
        }
      });
    }
  }
}
