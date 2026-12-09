// The kit makes no offscreen layer: no Opacity or filter widget, no
// OpacityLayer or filter layer in the tree (also while pressed and with a
// focused text field), and no painter calls saveLayer or an anti-aliased
// clip.
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../../helpers/bundled_fonts.dart';
import '../perf/first_frame_test.dart' show layerMakers;
import 'kit_helpers.dart';

/// Layer types that mean an offscreen pass or a filter.
const _forbidden = {
  OpacityLayer,
  ColorFilterLayer,
  ImageFilterLayer,
  ShaderMaskLayer,
  BackdropFilterLayer,
};

List<String> _badLayers(Layer root) {
  final bad = <String>[];
  void walk(Layer l) {
    if (_forbidden.contains(l.runtimeType)) bad.add('${l.runtimeType}');
    if (l is ClipRRectLayer && l.clipBehavior != Clip.hardEdge) {
      bad.add('anti-aliased ClipRRectLayer');
    }
    if (l is ClipPathLayer && l.clipBehavior != Clip.hardEdge) {
      bad.add('anti-aliased ClipPathLayer');
    }
    if (l is ContainerLayer) {
      for (var c = l.firstChild; c != null; c = c.nextSibling) {
        walk(c);
      }
    }
  }

  walk(root);
  return bad;
}

Layer _rootLayer(WidgetTester tester) =>
    tester.renderObject<RenderRepaintBoundary>(find.byKey(rootKey)).debugLayer!;

void _noLayerMakers() {
  for (final (name, finder) in layerMakers) {
    expect(finder, findsNothing, reason: name);
  }
}

/// A canvas that records every call by name and the clip anti-aliasing.
class _SpyCanvas implements Canvas {
  final calls = <String>[];
  final aaClips = <String>[];

  @override
  dynamic noSuchMethod(Invocation i) {
    final name = i.memberName
        .toString()
        .replaceAll('Symbol("', '')
        .replaceAll('")', '');
    calls.add(name);
    if (name.startsWith('clip') && i.namedArguments[#doAntiAlias] != false) {
      aaClips.add(name);
    }
    if (name == 'getSaveCount') return 1;
    return null;
  }
}

void main() {
  setUpAll(loadBundledFonts);

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';
    testWidgets(
      'gallery at rest, pressed and focused has no offscreen layer, $theme',
      (tester) async {
        await pumpGallery(tester, dark: dark, reduced: false);
        _noLayerMakers();
        expect(_badLayers(_rootLayer(tester)), isEmpty, reason: 'at rest');

        final press = await tester.startGesture(
          tester.getCenter(find.text('Add')),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(_badLayers(_rootLayer(tester)), isEmpty, reason: 'pressed');
        await press.up();
        await tester.pumpAndSettle();

        await tester.tap(find.byType(TextField));
        await tester.pump();
        await tester.enterText(find.byType(TextField), 'rose');
        await tester.pump();
        _noLayerMakers();
        expect(
          _badLayers(_rootLayer(tester)),
          isEmpty,
          reason: 'field focused with text',
        );

        await tester.tap(find.byType(PencilSwitch).first);
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          _badLayers(_rootLayer(tester)),
          isEmpty,
          reason: 'switch thumb sliding',
        );
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets('no painter calls saveLayer or an anti-aliased clip', (
    tester,
  ) async {
    await pumpGallery(tester, dark: false);
    final painters = <String, CustomPainter>{};
    for (final w in tester.widgetList<CustomPaint>(find.byType(CustomPaint))) {
      final p = w.painter;
      if (p is PencilPainter) painters['${p.runtimeType}'] = p;
    }
    expect(
      painters.length,
      greaterThanOrEqualTo(14),
      reason: '${painters.keys}',
    );
    for (final MapEntry(key: name, value: p) in painters.entries) {
      final spy = _SpyCanvas();
      (p as PencilPainter).draw(spy, const Size(120, 60));
      expect(spy.calls, isNot(contains('saveLayer')), reason: name);
      expect(spy.aaClips, isEmpty, reason: name);
      expect(
        spy.calls.where((c) => c.contains('Shadow') || c.contains('Blur')),
        isEmpty,
        reason: name,
      );
    }
  });

  test('the spy sees a saveLayer (it is not blind)', () {
    final spy = _SpyCanvas();
    spy.saveLayer(null, ui.Paint());
    spy.clipRect(Rect.zero);
    expect(spy.calls, contains('saveLayer'));
    expect(spy.aaClips, ['clipRect']);
  });
}
