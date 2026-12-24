import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';

/// The WCAG contrast of [a] on [b].
double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

void main() {
  test('the clear look is only a sample: off in the app', () {
    expect(ClearLook.current, ClearLook.off);
    expect(PencilStyle.of(ClearLook.off, dark: false), same(PencilStyle.light));
    expect(PencilStyle.of(ClearLook.off, dark: true), same(PencilStyle.dark));
  });

  for (final look in [ClearLook.book, ClearLook.plain]) {
    for (final dark in [false, true]) {
      test('${look.name} ${dark ? 'dark' : 'light'}: words 7, edges 4.5', () {
        final c = PencilStyle.of(look, dark: dark).colors;
        final words = {
          'text': (c.ink, c.paper),
          'soft text': (c.inkSoft, c.paper),
          'text on a card': (c.ink, c.card),
          'main button': (c.onPrimary, c.primary),
          'chosen': (c.card, c.ink),
          'off': (c.inkSoft, c.card2),
          'badge': (c.inkFixed, c.lamp),
          'note': (c.noteInk, c.noteLamp),
          'soft on a note': (c.noteInkSoft, c.noteLamp),
        };
        final edges = {
          'line': (c.ink, c.paper),
          'tick': (c.card, look.isPlain ? c.ink : c.spruce),
          'heart': (c.heart, c.card),
        };
        for (final MapEntry(:key, :value) in words.entries) {
          final n = _contrast(value.$1, value.$2);
          expect(n, greaterThanOrEqualTo(7), reason: key);
        }
        for (final MapEntry(:key, :value) in edges.entries) {
          final n = _contrast(value.$1, value.$2);
          expect(n, greaterThanOrEqualTo(4.5), reason: key);
        }
      });
    }
  }
}
