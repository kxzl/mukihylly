// The kit makes no offscreen layer: no Opacity or filter widget, no
// OpacityLayer or filter layer in the tree (also while pressed and with a
// focused text field), and no painter calls saveLayer or an anti-aliased
// clip.
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/preview/book_gallery.dart';
import 'package:mukihylly/theme/app_theme.dart';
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

/// A canvas that records every call by name, the clip anti-aliasing and
/// any paint that carries a filter (a colour, image or mask filter is an
/// offscreen pass or a blur on some backends).
class _SpyCanvas implements Canvas {
  final calls = <String>[];
  final aaClips = <String>[];
  final filtered = <String>[];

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
    for (final a in [...i.positionalArguments, ...i.namedArguments.values]) {
      if (a is Paint &&
          (a.colorFilter != null ||
              a.imageFilter != null ||
              a.maskFilter != null)) {
        filtered.add(name);
      }
    }
    if (name == 'getSaveCount') return 1;
    return null;
  }
}

void main() {
  setUpAll(loadBundledFonts);

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';
    testWidgets('gallery page 2 (notes, photo plates, doodles, radio marks, '
        'tinted cards) has no offscreen layer, $theme', (tester) async {
      await pumpGallery(tester, dark: dark, reduced: false, page: 2);
      _noLayerMakers();
      expect(_badLayers(_rootLayer(tester)), isEmpty, reason: 'at rest');
      final press = await tester.startGesture(
        tester.getCenter(find.text('Wished')),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(_badLayers(_rootLayer(tester)), isEmpty, reason: 'pressed');
      await press.up();
      await tester.pumpAndSettle();
      // The photo plates clip with a hard edge only.
      final plates = find.descendant(
        of: find.byType(PencilPhotoPlate),
        matching: find.byType(ClipPath),
      );
      expect(plates, findsNWidgets(3));
      for (final clip in tester.widgetList<ClipPath>(plates)) {
        expect(clip.clipBehavior, Clip.hardEdge);
      }
    });
  }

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

  for (final dark in [false, true]) {
    for (final page in [1, 2]) {
      testWidgets('pop-up kit gallery page $page (die-cut mugs, steps, tab '
          'chips, pull-tabs, slips, critters, trees, prints) has no '
          'offscreen layer, ${dark ? 'dark' : 'light'}', (tester) async {
        await pumpPopupGallery(tester, dark: dark, page: page, reduced: false);
        _noLayerMakers();
        expect(_badLayers(_rootLayer(tester)), isEmpty, reason: 'at rest');
        if (page == 1) {
          final press = await tester.startGesture(
            tester.getCenter(find.text('Owned')),
          );
          await tester.pump(const Duration(milliseconds: 50));
          expect(_badLayers(_rootLayer(tester)), isEmpty, reason: 'pressed');
          await press.up();
          await tester.pumpAndSettle();
        }
      });
    }
  }

  for (final dark in [false, true]) {
    testWidgets('the book kit gallery at rest has no offscreen layer, and the '
        'turn and stand-up use transforms only, ${dark ? 'dark' : 'light'}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 914);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          home: const RepaintBoundary(key: rootKey, child: BookGallery()),
        ),
      );
      await tester.pumpAndSettle();
      _noLayerMakers();
      expect(_badLayers(_rootLayer(tester)), isEmpty, reason: 'at rest');
      await tester.tap(find.text('Not yet owned').hitTestable());
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        _noLayerMakers();
        expect(
          _badLayers(_rootLayer(tester)),
          isEmpty,
          reason: 'during the change',
        );
      }
      await tester.pumpAndSettle();
      expect(_badLayers(_rootLayer(tester)), isEmpty, reason: 'settled');
    });
  }

  for (final dark in [false, true]) {
    testWidgets('no painter branch calls saveLayer, an anti-aliased clip or '
        'a filtered paint, ${dark ? 'dark' : 'light'}', (tester) async {
      await tester.runAsync(PencilGrain.ensure);
      await tester.pump();
      expect(PencilGrain.ready.value, isTrue, reason: 'grain branches run');
      final style = dark ? PencilStyle.dark : PencilStyle.light;
      var drawn = 0;
      for (final MapEntry(key: kind, value: (base, variants))
          in painterVariants(style).entries) {
        for (final (field, p) in [('base', base), ...variants]) {
          for (final size in const [
            Size(120, 60),
            Size(44, 44),
            Size(300, 66),
          ]) {
            final name = '$kind $field $size';
            final spy = _SpyCanvas();
            p.draw(spy, size);
            drawn++;
            expect(spy.calls, isNot(contains('saveLayer')), reason: name);
            expect(spy.aaClips, isEmpty, reason: name);
            expect(spy.filtered, isEmpty, reason: name);
            expect(
              spy.calls.where(
                (c) => c.contains('Shadow') || c.contains('Blur'),
              ),
              isEmpty,
              reason: name,
            );
          }
        }
      }
      expect(drawn, 279, reason: '93 variants at 3 sizes');
    });
  }

  testWidgets('every painter kind on the gallery pages is in the variants', (
    tester,
  ) async {
    final shown = <Type>{};
    for (final page in [1, 2]) {
      await pumpGallery(tester, dark: false, page: page);
      for (final w in tester.widgetList<CustomPaint>(
        find.byType(CustomPaint),
      )) {
        for (final p in [w.painter, w.foregroundPainter]) {
          if (p is PencilPainter) shown.add(p.runtimeType);
        }
      }
    }
    final covered = {
      for (final (base, _) in painterVariants(PencilStyle.light).values)
        base.runtimeType,
    };
    expect(covered.containsAll(shown), isTrue, reason: '$shown');
  });

  test(
    'the spy sees a saveLayer, an AA clip and a filter (it is not blind)',
    () {
      final spy = _SpyCanvas();
      spy.saveLayer(null, ui.Paint());
      spy.clipRect(Rect.zero);
      spy.drawRect(
        Rect.zero,
        ui.Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
      spy.drawRect(
        Rect.zero,
        ui.Paint()
          ..colorFilter = const ColorFilter.mode(
            Color(0xFF000000),
            BlendMode.srcIn,
          ),
      );
      expect(spy.calls, contains('saveLayer'));
      expect(spy.aaClips, ['clipRect']);
      expect(spy.filtered, ['drawRect', 'drawRect']);
    },
  );
}
