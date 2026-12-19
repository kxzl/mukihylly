// The bottom bar: a torn paper strip with a sticker disc on the chosen item
// (owner pick B, 2026-12-19). With PENCIL_OUT=<folder> the render test also
// writes day and evening PNGs.
import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../../helpers/bundled_fonts.dart';
import '../motion/motion_test_utils.dart';

const _items = [
  BookTabItem(PencilGlyph.mug, 'Shelf', PencilTint.lamp),
  BookTabItem(PencilGlyph.wishlistOutline, 'Not yet owned', PencilTint.heart),
  BookTabItem(PencilGlyph.overview, 'Overview', PencilTint.spruce),
];

Widget _bar({int selected = 0, ValueChanged<int>? onSelected}) => Align(
  alignment: Alignment.bottomCenter,
  child: BookTabs(
    selected: selected,
    onSelected: onSelected ?? (_) {},
    items: _items,
  ),
);

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('three slots, each at least 48 dp tall and wide', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(motionApp(home: Scaffold(body: _bar())));
    await tester.pumpAndSettle();
    expect(find.byType(PencilPressable), findsNWidgets(3));
    for (final slot in tester.widgetList(find.byType(PencilPressable))) {
      final r = tester.getRect(find.byWidget(slot));
      expect(r.height, greaterThanOrEqualTo(48));
      expect(r.width, greaterThanOrEqualTo(48));
    }
    final bar = tester.getRect(find.byType(BookTabs));
    expect(bar.height, greaterThanOrEqualTo(BookTabs.restHeight));
    // The strip floats: a slot ends above the bottom edge.
    expect(
      tester.getRect(find.byType(PencilPressable).first).bottom,
      lessThan(800 - BookTokens.stripFloat + 0.5),
    );
  });

  testWidgets('labels and selected state are kept for screen readers', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(motionApp(home: Scaffold(body: _bar(selected: 1))));
    await tester.pumpAndSettle();
    for (final (i, item) in _items.indexed) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(item.label)),
        isSemantics(label: item.label, isButton: true, isSelected: i == 1),
      );
    }
    handle.dispose();
  });

  testWidgets('a tap selects, and the strip lays out at text scale 2.0', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    int? tapped;
    await tester.pumpWidget(
      motionApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 800),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(body: _bar(onSelected: (i) => tapped = i)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final strip = tester.getRect(find.byType(BookTabs));
    expect(strip.height, greaterThan(BookTabs.restHeight));
    await tester.tap(find.text('Overview'));
    expect(tapped, 2);
  });

  testWidgets('the strip and the disc replay cached pictures', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    PencilPictureCache.clear();
    await tester.pumpWidget(
      motionApp(home: Scaffold(body: _bar()), reduced: true),
    );
    await tester.pumpAndSettle();
    final after = PencilPictureCache.misses;
    // One strip and one disc: a handful of pictures, never one per frame.
    expect(after, lessThanOrEqualTo(4));
    await tester.pumpWidget(
      motionApp(home: Scaffold(body: _bar()), reduced: true),
    );
    await tester.pumpAndSettle();
    expect(PencilPictureCache.misses, after);
  });

  test('painters repaint only when their look changes', () {
    final style = AppTheme.light.extension<PencilStyle>()!;
    expect(
      TornStripPainter(
        style,
        topInset: 18,
      ).shouldRepaint(TornStripPainter(style, topInset: 18)),
      isFalse,
    );
    expect(
      TornStripPainter(
        style,
        topInset: 18,
      ).shouldRepaint(TornStripPainter(style, topInset: 20)),
      isTrue,
    );
    expect(
      StickerDiscPainter(
        style,
        tint: PencilTint.lamp,
      ).shouldRepaint(StickerDiscPainter(style, tint: PencilTint.heart)),
      isTrue,
    );
  });

  final out = Platform.environment['PENCIL_OUT'];
  for (final dark in [false, true]) {
    testWidgets('render ${dark ? 'evening' : 'day'}', (tester) async {
      tester.view.physicalSize = const Size(390 * 2, 230 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.runAsync(PencilGrain.ensure);
      final key = GlobalKey();
      await tester.pumpWidget(
        motionApp(
          reduced: true,
          theme: dark ? AppTheme.dark : AppTheme.light,
          home: Scaffold(
            body: RepaintBoundary(
              key: key,
              child: ColoredBox(
                color: dark ? const Color(0xFF3F4A6B) : const Color(0xFFA9C79B),
                child: _bar(selected: dark ? 1 : 0),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (out == null) return;
      final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      await tester.runAsync(() async {
        final img = await ro.toImage(pixelRatio: 2);
        final bd = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory(out).createSync(recursive: true);
        File('$out/strip-${dark ? 'evening' : 'day'}.png')
            .writeAsBytesSync(bd!.buffer.asUint8List());
      });
    });
  }
}
