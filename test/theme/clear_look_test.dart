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
  test('only the Clear themes carry the Clear look', () {
    PencilStyle style(theme) => theme.extension<PencilStyle>()!;
    expect(style(AppTheme.light), same(PencilStyle.light));
    expect(style(AppTheme.dark), same(PencilStyle.dark));
    expect(style(AppTheme.clearLight), same(PencilStyle.clearLight));
    expect(style(AppTheme.clearDark), same(PencilStyle.clearDark));
    expect(PencilStyle.light.clear || PencilStyle.dark.clear, isFalse);
  });

  for (final style in [PencilStyle.clearLight, PencilStyle.clearDark]) {
    test('${style.isDark ? 'dark' : 'light'}: words 7, edges 4.5', () {
      final c = style.colors;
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
        'danger': (c.danger, c.paper),
      };
      final edges = {
        'line': (c.ink, c.paper),
        'tick': (c.card, c.spruce),
        'heart': (c.heart, c.card),
        'focus': (c.lavender, c.card),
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
