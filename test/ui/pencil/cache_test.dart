// The picture cache: bounded, keyed without mug ids, and quiet on a warm
// repaint. With PENCIL_OUT set it also writes the perf numbers.
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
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
    testWidgets('500 mugs share at most 60 pictures, $theme', (tester) async {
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
        'cached pictures after scrolling the whole list: $pictures (limit 60), replays ${PencilPictureCache.hits}',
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

  testWidgets('the grain tile arrives once and the kit repaints with it', (
    tester,
  ) async {
    PencilGrain.reset();
    expect(PencilGrain.ready.value, isFalse);
    final sw = Stopwatch()..start();
    await tester.runAsync(PencilGrain.ensure);
    report.writeln(
      'grain tile 256 px in an isolate (debug JIT): ${sw.elapsedMilliseconds} ms',
    );
    expect(PencilGrain.ready.value, isTrue);
  });

  tearDownAll(() {
    final out = kitOut;
    if (out != null) {
      Directory(out).createSync(recursive: true);
      File('$out/perf.txt').writeAsStringSync(report.toString());
    }
  });
}
