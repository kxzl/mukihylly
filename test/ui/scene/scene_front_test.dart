// The scene's front layer in front of the page body (art pass 3, finding 1;
// owner decision Q): the split of the diorama, SubPage's placing of
// SceneFront, its measured bottom inset on phones, tablets and landscape,
// and its tap and layer rules. The real scene pictures are decoded.
import 'dart:io';
import 'dart:math';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/scene_pick.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/scene_art.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/scene/scene_diorama.dart';
import 'package:mukihylly/ui/scene/scene_front.dart';
import 'package:mukihylly/ui/scene_scope.dart';
import 'package:mukihylly/ui/widgets/sub_page.dart';

import '../../helpers/fake_catalog.dart';
import '../perf/first_frame_test.dart' show layerMakers;
import 'scene_wiring_test.dart' show open;

const art = SceneArt(
  sky: 'sc/sky.webp',
  front: 3,
  strips: [
    SceneStrip(file: 'sc/s0.webp', y: 0.1, x: 0, w: 1),
    SceneStrip(file: 'sc/s1.webp', y: 0.05, x: 0.25, w: 0.5),
    SceneStrip(file: 'sc/s2.webp', y: 0, x: 0, w: 1),
    SceneStrip(file: 'sc/s3.webp', y: -0.02, x: 0, w: 1),
  ],
);

/// The file names a diorama draws, and the place of each strip.
(List<String>, Map<String, (double?, double?, double?)>) _drawn(
  WidgetTester tester,
) => (
  [
    for (final i in tester.widgetList<Image>(find.byType(Image)))
      ((i.image as ResizeImage).imageProvider as AssetImage).assetName
          .split('/')
          .last,
  ],
  {
    for (final p in tester.widgetList<Positioned>(find.byType(Positioned)))
      if (p.key case ValueKey<String>(:final value))
        value: (p.left, p.bottom, p.width),
  },
);

Future<void> _pumpDiorama(WidgetTester tester, SceneLayers layers) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: Size(400, 800)),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Theme(
          data: AppTheme.light,
          child: SceneDiorama(art: art, layers: layers),
        ),
      ),
    ),
  );
}

/// Serves the real `scenes.json` and the real scene pictures from disk.
class _SceneBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{})!;
    }
    if (!key.startsWith('assets/scenes/')) {
      throw FlutterError('No asset $key in a test');
    }
    return ByteData.sublistView(File(key).readAsBytesSync());
  }
}

/// A [SubPage] with [backdrop] on a [page] sized phone (bottom safe area
/// [safe]) with [scenery], its body a button at the foot that counts taps
/// and reports [SceneFront.insetOf] to [onInset]. The pictures decode.
Future<List<int>> _pumpSubPage(
  WidgetTester tester,
  SubPageBackdrop backdrop, {
  bool front = true,
  Size page = const Size(400, 800),
  double safe = 0,
  String scenery = 'pencil-snowy-pond',
  void Function(double inset)? onInset,
}) async {
  tester.view.physicalSize = page;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = FakeViewPadding(bottom: safe);
  addTearDown(tester.view.reset);
  imageCache.clear();
  final taps = <int>[0];
  await tester.pumpWidget(
    DefaultAssetBundle(
      bundle: _SceneBundle(),
      child: CollectionScope(
        store: fakeCollection(settings: AppSettings(scenery: scenery)),
        child: SceneScope(
          session: SceneSession(random: Random(1)),
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: SubPage(
              title: 'Page',
              backdrop: backdrop,
              front: front,
              body: Builder(
                builder: (context) {
                  onInset?.call(SceneFront.insetOf(context));
                  return Align(
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(
                      height: 40,
                      width: double.infinity,
                      child: GestureDetector(
                        key: const ValueKey('foot'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => taps[0]++,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await _decode(tester);
  return taps;
}

/// Lets real time pass for the real decodes, then settles.
Future<void> _decode(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

/// The dioramas the page draws: (behind the body, in the front part).
(List<SceneLayers>, int) _parts(WidgetTester tester) {
  final front = find.descendant(
    of: find.byType(SceneFront),
    matching: find.byType(SceneDiorama),
  );
  final all = tester.widgetList<SceneDiorama>(find.byType(SceneDiorama));
  final inFront = front.evaluate().length;
  return ([for (final d in all) d.layers], inFront);
}

/// The highest point of the front strips as drawn, from the page bottom.
double _drawnFront(WidgetTester tester, Size page) {
  final pictures = find.descendant(
    of: find.byType(SceneFront),
    matching: find.byType(RawImage),
  );
  expect(pictures, findsWidgets);
  var most = 0.0;
  for (final e in pictures.evaluate()) {
    final raw = e.widget as RawImage;
    expect(raw.image, isNotNull, reason: 'the front picture decoded');
    final box = e.renderObject! as RenderBox;
    final top = box.localToGlobal(Offset.zero).dy;
    most = math.max(most, page.height - top);
  }
  return most;
}

void main() {
  group('the diorama splits into back and front', () {
    testWidgets('back: the sky and the strips before the front; front: the '
        'rest, in the same places as the whole scene', (tester) async {
      await _pumpDiorama(tester, SceneLayers.all);
      final (allFiles, allPlaces) = _drawn(tester);
      await _pumpDiorama(tester, SceneLayers.back);
      final (backFiles, backPlaces) = _drawn(tester);
      await _pumpDiorama(tester, SceneLayers.front);
      final (frontFiles, frontPlaces) = _drawn(tester);

      expect(backFiles, ['sky.webp', 's0.webp', 's1.webp', 's2.webp']);
      expect(frontFiles, ['s3.webp']);
      expect([...backFiles, ...frontFiles], allFiles);
      expect({...backPlaces, ...frontPlaces}, allPlaces);
      expect(frontPlaces.keys, ['diorama-strip-3']);
    });
  });

  group('SubPage places the front on a diorama page', () {
    testWidgets('front: the back behind the body, the front strip above it, '
        'together the whole scene', (tester) async {
      await _pumpSubPage(tester, SubPageBackdrop.scene);
      final front = find.byType(SceneFront);
      expect(front, findsOneWidget);
      final frontFiles = [
        for (final image in tester.widgetList<Image>(
          find.descendant(of: front, matching: find.byType(Image)),
        ))
          ((image.image as ResizeImage).imageProvider as AssetImage).assetName,
      ];
      expect(frontFiles, ['assets/scenes/pencil-snowy-pond/strip-3.webp']);
      final back = tester.widget<SceneDiorama>(
        find.byWidgetPredicate(
          (w) => w is SceneDiorama && w.layers == SceneLayers.back,
        ),
      );
      expect(back.art.front, 2);

      // Above the page body (the Scaffold) in the page's Stack.
      final stack = tester.widget<Stack>(
        find.ancestor(of: front, matching: find.byType(Stack)).first,
      );
      final order = [
        for (final child in stack.children)
          child is Positioned ? child.child.runtimeType : child.runtimeType,
      ];
      expect(order.indexOf(SceneFront), greaterThan(order.indexOf(Scaffold)));
    });

    testWidgets('the front takes no taps: a button under it still works', (
      tester,
    ) async {
      final taps = await _pumpSubPage(tester, SubPageBackdrop.scene);
      expect(find.byType(SceneFront), findsOneWidget);
      // The page foot, under the drawn front picture.
      final foot = tester.getCenter(find.byKey(const ValueKey('foot')));
      expect(
        foot.dy,
        greaterThan(800 - _drawnFront(tester, const Size(400, 800))),
      );
      await tester.tapAt(foot);
      expect(taps.single, 1);
      final path = tester.hitTestOnBinding(foot).path;
      final frontBoxes = {
        for (final e
            in find
                .descendant(
                  of: find.byType(SceneFront),
                  matching: find.byWidgetPredicate((_) => true),
                )
                .evaluate())
          e.renderObject,
      };
      expect(
        path.where((entry) => frontBoxes.contains(entry.target)),
        isEmpty,
        reason: 'nothing of the front is hit',
      );
    });

    testWidgets('the front adds no saveLayer: its own repaint boundary, no '
        'opacity, filter or anti-aliased clip layer', (tester) async {
      await _pumpSubPage(tester, SubPageBackdrop.scene);
      for (final (name, finder) in layerMakers) {
        expect(finder, findsNothing, reason: name);
      }
      final boundary = find.descendant(
        of: find.byType(SceneFront),
        matching: find.byType(RepaintBoundary),
      );
      expect(boundary, findsWidgets);
      final bad = <String>[];
      void walk(Layer? layer) {
        while (layer != null) {
          if (layer is OpacityLayer && (layer.alpha ?? 255) < 255 ||
              layer is ColorFilterLayer ||
              layer is ImageFilterLayer ||
              layer is ShaderMaskLayer ||
              layer is BackdropFilterLayer ||
              layer is ClipRRectLayer && layer.clipBehavior != Clip.hardEdge ||
              layer is ClipPathLayer && layer.clipBehavior != Clip.hardEdge) {
            bad.add('${layer.runtimeType}');
          }
          if (layer is ContainerLayer) walk(layer.firstChild);
          layer = layer.nextSibling;
        }
      }

      walk(tester.binding.renderViews.first.debugLayer);
      expect(bad, isEmpty);
      final images = tester.widgetList<Image>(
        find.descendant(
          of: find.byType(SceneFront),
          matching: find.byType(Image),
        ),
      );
      expect(images, isNotEmpty);
      expect(images.every((i) => i.opacity == null), isTrue);
    });

    // Short 16:9 phones, tall phones, a tablet and landscape: the front's
    // height follows the page width, so the inset is measured, not a share
    // of the height (review of #115, must-fix 1).
    // Short 16:9 phones, tall phones, a tablet and landscape. The front's
    // height follows the page width; where it would reach above
    // `SceneDiorama.frontMaxReach` of the page, the whole scene stays behind
    // and there is no inset (re-review S1).
    for (final (page, safe, fitsSnow, fitsRocks) in const [
      (Size(360, 640), 0.0, true, true),
      (Size(375, 667), 0.0, true, true),
      (Size(393, 852), 34.0, true, true),
      (Size(411, 914), 24.0, true, true),
      (Size(768, 1024), 20.0, false, true),
      (Size(1280, 800), 0.0, false, false),
      (Size(800, 360), 0.0, false, false),
      (Size(852, 393), 0.0, false, false),
    ]) {
      for (final (scenery, fits) in [
        ('pencil-snowy-pond', fitsSnow),
        ('pencil-sea-rocks', fitsRocks),
      ]) {
        testWidgets(
          '$scenery on $page, safe area $safe: '
          '${fits ? 'the inset is the drawn front less the safe area' : 'the whole scene behind, no inset'}',
          (tester) async {
            double? inset;
            await _pumpSubPage(
              tester,
              SubPageBackdrop.scene,
              page: page,
              safe: safe,
              scenery: scenery,
              onInset: (v) => inset = v,
            );
            final (layers, inFront) = _parts(tester);
            if (fits) {
              expect(layers, [SceneLayers.back, SceneLayers.front]);
              final drawn = _drawnFront(tester, page);
              expect(drawn, greaterThan(safe));
              expect(
                drawn,
                lessThanOrEqualTo(page.height * SceneDiorama.frontMaxReach),
              );
              expect(inset, moreOrLessEquals(drawn - safe, epsilon: 1e-6));
            } else {
              expect(layers, [SceneLayers.all], reason: 'whole scene behind');
              expect(inFront, 0);
              expect(inset, 0);
            }
          },
        );
      }
    }

    testWidgets('a resize: the inset follows the drawn front, and goes to 0 '
        'when the page turns wide and the front goes behind', (tester) async {
      final insets = <double>[];
      await _pumpSubPage(
        tester,
        SubPageBackdrop.scene,
        page: const Size(393, 852),
        onInset: insets.add,
      );
      final tall = insets.last;
      expect(tall, moreOrLessEquals(_drawnFront(tester, const Size(393, 852))));

      tester.view.physicalSize = const Size(430, 932);
      await _decode(tester);
      final wider = insets.last;
      expect(wider, isNot(tall));
      expect(
        wider,
        moreOrLessEquals(_drawnFront(tester, const Size(430, 932))),
      );

      tester.view.physicalSize = const Size(852, 393);
      await _decode(tester);
      expect(_parts(tester).$1, [SceneLayers.all]);
      expect(insets.last, 0, reason: 'the front went away');

      tester.view.physicalSize = const Size(393, 852);
      await _decode(tester);
      expect(insets.last, moreOrLessEquals(tall));
    });

    test('frontReach needs every front aspect, and frontFits the share', () {
      const art = SceneArt(
        sky: 'sky',
        front: 1,
        strips: [
          SceneStrip(file: 'a', y: 0.1, x: 0, w: 1),
          SceneStrip(file: 'b', y: -0.05, x: 0, w: 0.5),
        ],
      );
      const page = Size(400, 800);
      expect(SceneDiorama.frontReach(art, page, null), isNull);
      expect(SceneDiorama.frontReach(art, page, [2, 0.2, null]), isNull);
      // -0.05 * 800 + 0.6 * 0.5 * 400 = 80.
      expect(SceneDiorama.frontReach(art, page, [2, 0.2, 0.6]), 80);
      expect(SceneDiorama.frontFits(art, page, [2, 0.2, 0.6]), isTrue);
      // 160 is exactly the share: still fits; above it does not.
      expect(SceneDiorama.frontFits(art, page, [2, 0.2, 1.0]), isTrue);
      expect(SceneDiorama.frontFits(art, page, [2, 0.2, 1.01]), isFalse);
      expect(SceneDiorama.frontFits(art, page, null), isFalse);
    });

    testWidgets('no front drawn yet, no inset', (tester) async {
      final extent = SceneFrontExtent();
      addTearDown(extent.dispose);
      late double inset;
      await tester.pumpWidget(
        SceneFrontInset(
          extent: extent,
          below: 34,
          child: Builder(
            builder: (context) {
              inset = SceneFront.insetOf(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(inset, 0);
      extent.report(3, 20);
      await tester.pump();
      expect(inset, 0, reason: 'under the safe area');
      extent.report(3, 150);
      await tester.pump();
      expect(inset, 116);
      extent.forget(3);
      await tester.pump();
      expect(inset, 0);
    });

    for (final (backdrop, front) in [
      (SubPageBackdrop.washedScene, true),
      (SubPageBackdrop.scene, false),
    ]) {
      testWidgets('$backdrop, front: $front keeps the whole scene behind the '
          'body, with no front and no inset', (tester) async {
        double? inset;
        await _pumpSubPage(
          tester,
          backdrop,
          front: front,
          onInset: (v) => inset = v,
        );
        expect(find.byType(SceneFront), findsNothing);
        expect(inset, 0);
        expect(
          tester.widget<SceneDiorama>(find.byType(SceneDiorama)).layers,
          SceneLayers.all,
        );
      });
    }

    testWidgets('the Mug page is a book page: the front strip stands in '
        'front of its floor', (tester) async {
      await open(tester, AppRoutes.mug(sampleCatalog().mugs.first.id));
      expect(find.byType(SceneFront), findsOneWidget);
    });
  });
}
