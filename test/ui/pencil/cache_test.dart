// The picture cache: bounded, keyed without mug ids, and quiet on a warm
// repaint. With PENCIL_OUT set it also writes the perf numbers.
import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/preview/kit_gallery.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../../helpers/bundled_fonts.dart';
import 'kit_helpers.dart';

/// A shelf of [count] mugs: rows of three cards on a plank, a tag under each.
/// Each mug's look comes from its index like real data would (series colour,
/// shape, pattern); its id is never part of a key.
class _Shelf extends StatelessWidget {
  const _Shelf({required this.count, required this.controller});

  final int count;
  final ScrollController controller;

  static const _names = [
    'Lantern',
    'Rowanberry',
    'Spruce',
    'Tidepool',
    'Rosehip',
    'Grandma',
    'Moonlit',
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final colours = [c.cottage, c.spruce, c.lavender, c.lamp, c.heart];
    return PaperPage(
      child: ListView.builder(
        controller: controller,
        itemCount: (count / 3).ceil(),
        itemExtent: 200,
        itemBuilder: (context, row) => Stack(
          children: [
            const Positioned(
              left: 16,
              right: 16,
              top: 116,
              child: PencilPlank(),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (var k = 0; k < 3 && row * 3 + k < count; k++)
                  Builder(
                    builder: (context) {
                      final i = row * 3 + k;
                      return Column(
                        children: [
                          SizedBox(
                            width: 104,
                            height: 120,
                            child: PencilCard(
                              index: i,
                              carriesText: false,
                              onTap: () {},
                              semanticLabel: _names[i % _names.length],
                              child: PencilMug(
                                color: colours[i % 5],
                                shape: PencilMugShape.values[i ~/ 5 % 3],
                                pattern: PencilMugPattern.values[i ~/ 15 % 3],
                              ),
                            ),
                          ),
                          PencilTag(label: _names[i % _names.length], index: i),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

int _median(List<int> v) => ([...v]..sort())[v.length ~/ 2];

void _repaintAll(WidgetTester tester) {
  for (final ro in tester.allRenderObjects) {
    if (ro is RenderCustomPaint) ro.markNeedsPaint();
  }
}

void main() {
  setUpAll(loadBundledFonts);
  final report = StringBuffer();

  test('the cache keeps at most maxSize pictures, least recently used out', () {
    PencilPictureCache.clear();
    final old = PencilPictureCache.maxSize;
    addTearDown(() {
      PencilPictureCache.maxSize = old;
      PencilPictureCache.clear();
    });
    PencilPictureCache.maxSize = 5;
    for (var i = 0; i < 10; i++) {
      PencilPictureCache.get(i, 't', (c) => null);
    }
    expect(PencilPictureCache.length, 5);
    PencilPictureCache.get(9, 't', (c) => null);
    expect(PencilPictureCache.misses, 10);
    expect(PencilPictureCache.hits, 1);
    PencilPictureCache.get(0, 't', (c) => null);
    expect(PencilPictureCache.misses, 11, reason: 'key 0 was evicted');
  });

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';
    testWidgets('500 mugs fit a working set of 60 pictures (a budget, not '
        'the cache limit), $theme', (tester) async {
      tester.view.physicalSize = kitPage * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.runAsync(PencilGrain.ensure);
      final controller = ScrollController();
      addTearDown(controller.dispose);
      Future<void> scrollThrough() async {
        final max = controller.position.maxScrollExtent;
        for (var o = 0.0; o < max; o += 400) {
          controller.jumpTo(o);
          await tester.pump();
        }
        controller.jumpTo(max);
        await tester.pump();
      }

      Widget app() => MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: _Shelf(count: 500, controller: controller),
      );
      // A first pass warms the JIT; the second is measured from cold cache.
      PencilPictureCache.clear();
      await tester.pumpWidget(app());
      await scrollThrough();
      PencilPictureCache.clear();
      controller.jumpTo(0);
      await tester.pumpWidget(const SizedBox());
      final sw = Stopwatch()..start();
      await tester.pumpWidget(app());
      await scrollThrough();
      final scrollMs = sw.elapsedMilliseconds;
      final pictures = PencilPictureCache.length;
      expect(pictures, lessThanOrEqualTo(60));
      expect(PencilPictureCache.misses, pictures, reason: 'nothing evicted');

      // Warm repaint of what is on screen: replays only.
      final before = PencilPictureCache.misses;
      sw.reset();
      const rounds = 30;
      for (var r = 0; r < rounds; r++) {
        _repaintAll(tester);
        await tester.pump();
      }
      final warmUs = sw.elapsedMicroseconds / rounds;
      expect(PencilPictureCache.misses, before);

      report.writeln('== 500 mugs, $theme ==');
      report.writeln(
        'cached pictures after scrolling the whole list: $pictures (working-set budget 60; cache limit ${PencilPictureCache.maxSize}), replays ${PencilPictureCache.hits}',
      );
      report.writeln(
        'whole scroll from a cold cache (debug JIT, test host): $scrollMs ms',
      );
      report.writeln(
        'warm repaint of the visible list, no rebuild (avg of $rounds): ${(warmUs / 1000).toStringAsFixed(2)} ms, new recordings 0',
      );
      report.writeln('record time per picture, warm JIT (us): median / max');
      final kinds = PencilPictureCache.recordMicros.keys.toList()..sort();
      for (final k in kinds) {
        final v = PencilPictureCache.recordMicros[k]!;
        final max = v.reduce((a, b) => a > b ? a : b);
        report.writeln(
          '  ${k.padRight(22)} ${v.length.toString().padLeft(3)} pictures  ${_median(v).toString().padLeft(6)} / ${max.toString().padLeft(6)}',
        );
      }
    });

    testWidgets('a warm repaint of gallery page 2 records nothing, $theme', (
      tester,
    ) async {
      PencilPictureCache.clear();
      await pumpGallery(tester, dark: dark, page: 2);
      final cold = PencilPictureCache.misses;
      expect(cold, greaterThan(10));
      for (var r = 0; r < 5; r++) {
        _repaintAll(tester);
        await tester.pump();
      }
      expect(PencilPictureCache.misses, cold);
      report.writeln('== gallery page 2, $theme: $cold pictures ==');
    });

    testWidgets('a warm repaint of the gallery records nothing, $theme', (
      tester,
    ) async {
      PencilPictureCache.clear();
      final sw = Stopwatch()..start();
      await pumpGallery(tester, dark: dark);
      final coldMs = sw.elapsedMilliseconds;
      final cold = PencilPictureCache.misses;
      expect(cold, greaterThan(10));
      sw.reset();
      const rounds = 30;
      for (var r = 0; r < rounds; r++) {
        _repaintAll(tester);
        await tester.pump();
      }
      final warmUs = sw.elapsedMicroseconds / rounds;
      expect(PencilPictureCache.misses, cold);
      report.writeln('== gallery, $theme ==');
      report.writeln(
        'cold first frame incl. recording $cold pictures (debug JIT): $coldMs ms',
      );
      report.writeln(
        'warm repaint of every CustomPaint (avg of $rounds): ${(warmUs / 1000).toStringAsFixed(2)} ms, new recordings 0',
      );
    });
  }

  testWidgets('the grain tile arrives once, tinted for both themes', (
    tester,
  ) async {
    PencilGrain.reset();
    expect(PencilGrain.ready.value, isFalse);
    final sw = Stopwatch()..start();
    await tester.runAsync(PencilGrain.ensure);
    report.writeln(
      'grain tile 256 px in an isolate, plus the tints of both themes '
      '(debug JIT): ${sw.elapsedMilliseconds} ms, '
      '${PencilGrain.tintCount} tints',
    );
    expect(PencilGrain.ready.value, isTrue);
    expect(PencilGrain.tintCount, greaterThan(10));
    expect(PencilGrain.tintCount, lessThanOrEqualTo(PencilGrain.maxTints));
  });

  testWidgets('a grain failure is logged, keeps plain paper, and can retry', (
    tester,
  ) async {
    PencilGrain.reset();
    PencilGrain.debugFailNextLoad = true;
    final logged = <String?>[];
    final old = debugPrint;
    debugPrint = (m, {wrapWidth}) => logged.add(m);
    try {
      await tester.runAsync(PencilGrain.ensure);
    } finally {
      debugPrint = old;
    }
    expect(PencilGrain.ready.value, isFalse);
    expect(logged.join(), contains('PencilGrain'));
    await tester.runAsync(PencilGrain.ensure);
    expect(PencilGrain.ready.value, isTrue, reason: 'the retry works');
  });

  testWidgets('every painter field is in its cache key', (tester) async {
    for (final style in [PencilStyle.light, PencilStyle.dark]) {
      PencilPictureCache.clear();
      final canvas = Canvas(ui.PictureRecorder());
      const size = Size(120, 60);
      for (final MapEntry(key: kind, value: (base, variants))
          in painterVariants(style).entries) {
        if (kind == 'paper') continue; // drawn directly, never cached
        base.paint(canvas, size);
        final misses = PencilPictureCache.misses;
        base.paint(canvas, size);
        expect(PencilPictureCache.misses, misses, reason: '$kind replays');
        for (final (field, p) in variants) {
          final before = PencilPictureCache.misses;
          p.paint(canvas, size);
          expect(
            PencilPictureCache.misses,
            before + 1,
            reason: '$kind: a new $field must record a new picture',
          );
        }
      }
    }
    // The theme itself is part of every key.
    PencilPictureCache.clear();
    final canvas = Canvas(ui.PictureRecorder());
    CardPainter(PencilStyle.light).paint(canvas, const Size(120, 60));
    CardPainter(PencilStyle.dark).paint(canvas, const Size(120, 60));
    expect(PencilPictureCache.misses, 2);
  });

  testWidgets('light to dark on a running app records dark pictures only', (
    tester,
  ) async {
    tester.view.physicalSize = kitPage * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.runAsync(PencilGrain.ensure);
    final dark = ValueNotifier(false);
    addTearDown(dark.dispose);
    await tester.pumpWidget(
      ValueListenableBuilder<bool>(
        valueListenable: dark,
        builder: (context, d, _) => MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: d ? ThemeMode.dark : ThemeMode.light,
          home: const Scaffold(body: KitGallery()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    List<PencilStyle> styles() => [
      for (final w in tester.widgetList<CustomPaint>(find.byType(CustomPaint)))
        if (w.painter case final PencilPiecePainter p) p.style,
    ];
    expect(styles().every((s) => identical(s, PencilStyle.light)), isTrue);

    final missesBefore = PencilPictureCache.misses;
    dark.value = true;
    // Through the theme animation every piece is one theme or the other,
    // never a blend that would record its own picture.
    for (var t = 0; t < 15; t++) {
      await tester.pump(const Duration(milliseconds: 16));
      for (final s in styles()) {
        expect(
          identical(s, PencilStyle.light) || identical(s, PencilStyle.dark),
          isTrue,
        );
      }
    }
    await tester.pumpAndSettle();
    expect(styles().every((s) => identical(s, PencilStyle.dark)), isTrue);
    // The fade recorded each dark picture once and nothing else: as many
    // as a cold start of the dark page records.
    final recorded = PencilPictureCache.misses - missesBefore;
    PencilPictureCache.clear();
    _repaintAll(tester);
    await tester.pump();
    expect(recorded, PencilPictureCache.misses);
    expect(recorded, greaterThan(10));
  });

  tearDownAll(() {
    final out = kitOut;
    if (out != null) {
      Directory(out).createSync(recursive: true);
      File('$out/perf.txt').writeAsStringSync(report.toString());
    }
  });
}
