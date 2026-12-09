// The scene's front layer in front of the page body (art pass 3, finding 1;
// owner decision Q): the split of the diorama, SubPage's placing of
// SceneFront, its bottom inset, its tap and layer rules, and the shipped
// front strips staying inside the reserve.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/scene_art_source.dart';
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

/// Serves the real `scenes.json`; every picture is missing (draws nothing).
class _SceneListBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{})!;
    }
    if (key != sceneListAsset) throw FlutterError('No asset $key in a test');
    return ByteData.sublistView(File(key).readAsBytesSync());
  }
}

/// A [SubPage] with [backdrop] on a 400 x 800 phone with the session scene,
/// its body a full-page button at the foot that counts taps.
Future<List<int>> _pumpSubPage(
  WidgetTester tester,
  SubPageBackdrop backdrop, {
  bool front = true,
  void Function(BuildContext body)? onBody,
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final taps = <int>[0];
  await tester.pumpWidget(
    DefaultAssetBundle(
      bundle: _SceneListBundle(),
      child: CollectionScope(
        store: fakeCollection(
          settings: const AppSettings(scenery: 'pencil-snowy-pond'),
        ),
        child: SceneScope(
          session: SceneSession(random: Random(1)),
          child: MaterialApp(
            theme: AppTheme.light,
            home: SubPage(
              title: 'Page',
              backdrop: backdrop,
              front: front,
              body: Builder(
                builder: (context) {
                  onBody?.call(context);
                  return Align(
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(
                      height: 60,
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
  await tester.pumpAndSettle();
  return taps;
}

/// Width and height of a WebP file, read from its header.
(int, int) _webpSize(String path) {
  final d = File(path).readAsBytesSync();
  final chunk = ascii.decode(d.sublist(12, 16));
  int le(int at, int n) {
    var v = 0;
    for (var i = n - 1; i >= 0; i--) {
      v = v << 8 | d[at + i];
    }
    return v;
  }

  return switch (chunk) {
    'VP8X' => (le(24, 3) + 1, le(27, 3) + 1),
    'VP8L' => ((le(21, 4) & 0x3fff) + 1, ((le(21, 4) >> 14) & 0x3fff) + 1),
    _ => (le(26, 2) & 0x3fff, le(28, 2) & 0x3fff),
  };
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
      // The page foot, where the front layer stands.
      final foot = tester.getCenter(find.byKey(const ValueKey('foot')));
      expect(
        foot.dy,
        greaterThan(800 - SceneFront.reserveFor(const Size(400, 800))),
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

    testWidgets('the body gets the front inset: the reserve less the safe '
        'area', (tester) async {
      double? inset;
      await _pumpSubPage(
        tester,
        SubPageBackdrop.scene,
        onBody: (body) => inset = SceneFront.insetOf(body),
      );
      expect(inset, 800 * SceneFront.reserve);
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
          onBody: (body) => inset = SceneFront.insetOf(body),
        );
        expect(find.byType(SceneFront), findsNothing);
        expect(inset, 0);
        expect(
          tester.widget<SceneDiorama>(find.byType(SceneDiorama)).layers,
          SceneLayers.all,
        );
      });
    }

    testWidgets('Mug has not asked for the front yet: the whole scene', (
      tester,
    ) async {
      await open(tester, AppRoutes.mug(sampleCatalog().mugs.first.id));
      expect(find.byType(SceneFront), findsNothing);
    });
  });

  test('every shipped front strip stays inside the reserve on a phone', () {
    final list = parseSceneArt(File(sceneListAsset).readAsStringSync());
    expect(list, isNotEmpty);
    for (final page in const [
      Size(360, 800),
      Size(393, 852),
      Size(411, 914),
      Size(430, 932),
    ]) {
      for (final MapEntry(key: id, value: set) in list.entries) {
        for (final scene in [set.day, set.dark]) {
          for (var i = scene.front; i < scene.strips.length; i++) {
            final strip = scene.strips[i];
            final (w, h) = _webpSize('assets/scenes/${strip.file}');
            final top = strip.y * page.height + h / w * strip.w * page.width;
            expect(
              top,
              lessThanOrEqualTo(SceneFront.reserveFor(page) + 0.5),
              reason: '$id ${strip.file} on $page',
            );
          }
        }
      }
    }
  });
}
