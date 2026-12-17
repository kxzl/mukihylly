import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/cutout_style.dart';

import '../helpers/repo_root.dart';

/// `StyleC` in the Python tool is the master table; the Dart constants must
/// carry the same numbers. A value changed on one side only fails here.
void main() {
  final source = repoFile('tools/photos/cutout.py').readAsStringSync();
  final body = source.substring(
    source.indexOf('class StyleC:'),
    source.indexOf('STYLE = StyleC()'),
  );

  /// The default of the Python field [name]: an int, a double or a tuple.
  Object python(String name) {
    final m = RegExp(
      '^    $name: [^=\\n]+= (.+)\$',
      multiLine: true,
    ).firstMatch(body);
    expect(m, isNotNull, reason: 'no field $name in StyleC');
    // A trailing comment or comma does not belong to the value.
    final text = m!
        .group(1)!
        .split('#')
        .first
        .trim()
        .replaceAll(RegExp(r',$'), '');
    if (text.startsWith('(')) {
      final parts = text
          .substring(1, text.length - 1)
          .split(',')
          .map((e) => int.parse(e.trim()))
          .toList();
      return (parts[0], parts[1], parts[2]);
    }
    return num.parse(text);
  }

  final table = <String, Object>{
    'max_border_touch_frac': StyleC.maxBorderTouchFrac,
    'min_area_frac': StyleC.minAreaFrac,
    'max_area_frac': StyleC.maxAreaFrac,
    'max_aspect': StyleC.maxAspect,
    'mug_size': StyleC.mugSize,
    'foot_gap_px': StyleC.footGapPx,
    'margin_px': StyleC.marginPx,
    'wobble_px': StyleC.wobblePx,
    'simplify_px': StyleC.simplifyPx,
    'vertex_jitter_px': StyleC.vertexJitterPx,
    'snips': StyleC.snips,
    'snip_len_px': StyleC.snipLenPx,
    'fibre_jitter_px': StyleC.fibreJitterPx,
    'close_px': StyleC.closePx,
    'keep_rim_px': StyleC.keepRimPx,
    'paper': StyleC.paper,
    'grain': StyleC.grain,
    'fibres': StyleC.fibres,
    'rim_px': StyleC.rimPx,
    'rim_colour': StyleC.rimColour,
    'rim_gap': StyleC.rimGap,
    'line_px': StyleC.linePx,
    'line_colour': StyleC.lineColour,
    'line_alpha': StyleC.lineAlpha,
    'shadow_dx': StyleC.shadowDx,
    'shadow_dy': StyleC.shadowDy,
    'shadow_colour': StyleC.shadowColour,
    'shadow_alpha': StyleC.shadowAlpha,
  };

  for (final entry in table.entries) {
    test('${entry.key} is the same as in cutout.py', () {
      final py = python(entry.key);
      if (py is num && entry.value is num) {
        expect((entry.value as num).toDouble(), py.toDouble());
      } else {
        expect(entry.value, py);
      }
    });
  }

  test('the output size is the Python OUT', () {
    expect(
      RegExp(r'^OUT = (\d+)', multiLine: true).firstMatch(source)!.group(1),
      '${StyleC.outSize}',
    );
  });
}
