// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/scene_art.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/scene/scene_diorama.dart';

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

/// A 400 x 800 page at pixel ratio 2 with the diorama filling it.
Future<void> pump(
  WidgetTester tester, {
  SceneArt scene = art,
  ValueListenable<double>? scroll,
  bool reduced = false,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: const Size(400, 800),
        devicePixelRatio: 2,
        disableAnimations: reduced,
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Theme(
          data: AppTheme.light,
          child: SceneDiorama(art: scene, scroll: scroll),
        ),
      ),
    ),
  );
}

/// How far down the screen the top-left of strip [i] is.
Offset strip(WidgetTester tester, int i) => tester.getTopLeft(
  find.descendant(
    of: find.byKey(ValueKey('diorama-strip-$i')),
    matching: find.byType(RepaintBoundary),
  ),
);

ResizeImage resized(WidgetTester tester, Finder within) =>
    tester
            .widget<Image>(
              find.descendant(of: within, matching: find.byType(Image)),
            )
            .image
        as ResizeImage;

void main() {
  testWidgets('stacks the sky, then the strips from back to front', (
    tester,
  ) async {
    await pump(tester);
    final keys = [
      for (final w in tester.widgetList<Positioned>(find.byType(Positioned)))
        if (w.key is ValueKey<String>) (w.key! as ValueKey<String>).value,
    ];
    expect(keys, [
      'diorama-sky',
      'diorama-strip-0',
      'diorama-strip-1',
      'diorama-strip-2',
      'diorama-strip-3',
    ]);
    final files = [
      for (final i in tester.widgetList<Image>(find.byType(Image)))
        ((i.image as ResizeImage).imageProvider as AssetImage).assetName,
    ];
    expect(files, [
      'assets/scenes/sc/sky.webp',
      'assets/scenes/sc/s0.webp',
      'assets/scenes/sc/s1.webp',
      'assets/scenes/sc/s2.webp',
      'assets/scenes/sc/s3.webp',
    ]);
  });

  testWidgets('anchors each strip from the page bottom by its x, y and w', (
    tester,
  ) async {
    await pump(tester);
    for (final (i, left, bottom, width) in [
      (0, 0.0, 80.0, 400.0),
      (1, 100.0, 40.0, 200.0),
      (2, 0.0, 0.0, 400.0),
      (3, 0.0, -16.0, 400.0),
    ]) {
      final positioned = tester.widget<Positioned>(
        find.byKey(ValueKey('diorama-strip-$i')),
      );
      expect(positioned.left, left, reason: 'strip $i left');
      expect(positioned.bottom, bottom, reason: 'strip $i bottom');
      expect(positioned.width, width, reason: 'strip $i width');
    }
    final sky = tester.widget<Positioned>(
      find.byKey(const ValueKey('diorama-sky')),
    );
    expect([sky.left, sky.top, sky.right, sky.bottom], [0, 0, 0, 0]);
  });

  testWidgets('every layer has its own repaint boundary and is decoded at '
      'display size', (tester) async {
    await pump(tester);
    final layers = [
      find.byKey(const ValueKey('diorama-sky')),
      for (var i = 0; i < 4; i++) find.byKey(ValueKey('diorama-strip-$i')),
    ];
    for (final layer in layers) {
      expect(
        find.descendant(of: layer, matching: find.byType(RepaintBoundary)),
        findsOneWidget,
      );
    }
    // Pixel ratio 2: the sky at half of 800 px, strips at their width in px.
    expect(resized(tester, layers[0]).width, 400);
    expect(resized(tester, layers[1]).width, 800);
    expect(resized(tester, layers[2]).width, 400);
    expect(resized(tester, layers[3]).width, 800);
  });

  testWidgets('has no Opacity, shadow, blur or filter', (tester) async {
    await pump(tester, scroll: ValueNotifier(0));
    for (final finder in [
      find.byType(Opacity),
      find.byType(FadeTransition),
      find.byType(ShaderMask),
      find.byType(BackdropFilter),
      find.byType(ImageFiltered),
      find.byType(ColorFiltered),
      find.byType(PhysicalModel),
      find.byType(PhysicalShape),
      find.byType(ClipRRect),
    ]) {
      expect(finder, findsNothing);
    }
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).boxShadow != null,
      ),
      findsNothing,
    );
    final images = tester.widgetList<Image>(find.byType(Image));
    expect(images.every((i) => i.opacity == null), isTrue);
  });

  testWidgets('takes no taps and is hidden from semantics', (tester) async {
    await pump(tester);
    expect(
      find.descendant(
        of: find.byType(SceneDiorama),
        matching: find.byType(IgnorePointer),
      ),
      findsWidgets,
    );
    expect(
      find.descendant(
        of: find.byType(SceneDiorama),
        matching: find.byType(ExcludeSemantics),
      ),
      findsWidgets,
    );
  });

  group('parallax', () {
    test('the sky, the front and a strip on the page bottom stay still', () {
      expect(SceneDiorama.parallaxFactor(art, 2), 0, reason: 'on the bottom');
      expect(SceneDiorama.parallaxFactor(art, 3), 0, reason: 'front');
    });

    test('middle strips slide 4 to 8 percent, more for the nearer one', () {
      final back = SceneDiorama.parallaxFactor(art, 0);
      final near = SceneDiorama.parallaxFactor(art, 1);
      expect(back, inInclusiveRange(0.04, 0.08));
      expect(near, inInclusiveRange(0.04, 0.08));
      expect(back, lessThan(near));
    });

    test('a scene with one middle strip still slides it', () {
      const one = SceneArt(
        sky: 's',
        front: 1,
        strips: [
          SceneStrip(file: 'a', y: 0.1, x: 0, w: 1),
          SceneStrip(file: 'b', y: 0, x: 0, w: 1),
        ],
      );
      expect(SceneDiorama.parallaxFactor(one, 0), greaterThan(0));
    });

    testWidgets('middle strips follow the scroll offset, the rest do not', (
      tester,
    ) async {
      final scroll = ValueNotifier<double>(0);
      addTearDown(scroll.dispose);
      await pump(tester, scroll: scroll);
      final rest = [for (var i = 0; i < 4; i++) strip(tester, i)];
      final sky = tester.getTopLeft(
        find.descendant(
          of: find.byKey(const ValueKey('diorama-sky')),
          matching: find.byType(RepaintBoundary),
        ),
      );

      scroll.value = 200;
      await tester.pump();

      expect(
        strip(tester, 0).dy,
        closeTo(rest[0].dy - 200 * SceneDiorama.parallaxFactor(art, 0), 0.01),
      );
      expect(
        strip(tester, 1).dy,
        closeTo(rest[1].dy - 200 * SceneDiorama.parallaxFactor(art, 1), 0.01),
      );
      expect(
        strip(tester, 1).dy,
        lessThan(strip(tester, 0).dy + rest[1].dy - rest[0].dy),
      );
      expect(strip(tester, 2), rest[2]);
      expect(strip(tester, 3), rest[3]);
      expect(
        tester.getTopLeft(
          find.descendant(
            of: find.byKey(const ValueKey('diorama-sky')),
            matching: find.byType(RepaintBoundary),
          ),
        ),
        sky,
      );
    });

    testWidgets('the slide stops at maxScroll and ignores a bounce', (
      tester,
    ) async {
      final scroll = ValueNotifier<double>(0);
      addTearDown(scroll.dispose);
      await pump(tester, scroll: scroll);
      final rest = strip(tester, 1);
      scroll.value = 5000;
      await tester.pump();
      final far = strip(tester, 1);
      expect(
        rest.dy - far.dy,
        closeTo(
          SceneDiorama.maxScroll * SceneDiorama.parallaxFactor(art, 1),
          0.01,
        ),
      );
      scroll.value = -80;
      await tester.pump();
      expect(strip(tester, 1), rest);
    });

    testWidgets('a scroll rebuilds the translate only, not the pictures', (
      tester,
    ) async {
      final scroll = ValueNotifier<double>(0);
      addTearDown(scroll.dispose);
      await pump(tester, scroll: scroll);
      final before = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const ValueKey('diorama-strip-0')),
          matching: find.byType(Image),
        ),
      );
      scroll.value = 120;
      await tester.pump();
      final after = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const ValueKey('diorama-strip-0')),
          matching: find.byType(Image),
        ),
      );
      expect(identical(before, after), isTrue);
    });

    testWidgets('is off under Reduced motion', (tester) async {
      final scroll = _CountingNotifier();
      addTearDown(scroll.dispose);
      await pump(tester, scroll: scroll, reduced: true);
      final rest = [for (var i = 0; i < 4; i++) strip(tester, i)];
      expect(find.byType(ValueListenableBuilder<double>), findsNothing);

      scroll.value = 300;
      await tester.pump();

      expect([for (var i = 0; i < 4; i++) strip(tester, i)], rest);
      expect(scroll.listeners, 0);
    });

    testWidgets('a still scene has no listener', (tester) async {
      await pump(tester);
      expect(find.byType(ValueListenableBuilder<double>), findsNothing);
    });
  });

  test('the book layers: the wall is only the sky, the strips stand in '
      'front of it', () {
    const wall = SceneDiorama(art: art, layers: SceneLayers.wall);
    const strips = SceneDiorama(art: art, layers: SceneLayers.strips);
    const every = SceneDiorama(art: art, layers: SceneLayers.allStrips);
    expect(wall.drawsSky, isTrue);
    expect([
      for (var i = 0; i < 4; i++) wall.drawsStrip(i),
    ], everyElement(false));
    expect(strips.drawsSky, isFalse);
    expect(
      [for (var i = 0; i < 4; i++) strips.drawsStrip(i)],
      [true, true, true, false],
    );
    expect([
      for (var i = 0; i < 4; i++) every.drawsStrip(i),
    ], everyElement(true));
    expect(SceneLayers.strips.isBook, isTrue);
    expect(SceneLayers.back.isBook, isFalse);
  });

  testWidgets('an open sky stands on the stage behind the strips and moves '
      'as the wall; the wall itself is empty', (tester) async {
    const open = SceneArt(
      open: true,
      sky: 'sc/sky.webp',
      front: 1,
      strips: [
        SceneStrip(file: 'sc/s0.webp', y: 0, x: 0, w: 1),
        SceneStrip(file: 'sc/s1.webp', y: 0, x: 0, w: 1),
      ],
    );
    final scroll = ValueNotifier<double>(0);
    addTearDown(scroll.dispose);
    Future<void> pumpLayers(SceneLayers layers) => tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 800)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Theme(
            data: AppTheme.light,
            child: SceneDiorama(art: open, layers: layers, scroll: scroll),
          ),
        ),
      ),
    );
    List<String> files() => [
      for (final i in tester.widgetList<Image>(find.byType(Image)))
        ((i.image as ResizeImage).imageProvider as AssetImage).assetName,
    ];
    const sky = 'assets/scenes/sc/sky.webp';
    await pumpLayers(SceneLayers.wall);
    expect(files(), isEmpty);
    await pumpLayers(SceneLayers.front);
    expect(files(), ['assets/scenes/sc/s1.webp']);
    await pumpLayers(SceneLayers.all);
    expect(files().first, sky);
    await pumpLayers(SceneLayers.strips);
    expect(files(), [sky, 'assets/scenes/sc/s0.webp']);

    final picture = find.byType(Image).first;
    final top = tester.getTopLeft(picture).dy;
    scroll.value = 100;
    await tester.pump();
    expect(
      tester.getTopLeft(picture).dy,
      closeTo(top - 100 * BookTokens.parallaxWall, 0.01),
    );
  });

  testWidgets('a book strip is not rebuilt when the scroll leaves or comes '
      'back to the top', (tester) async {
    final scroll = ValueNotifier<double>(0);
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 800)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Theme(
            data: AppTheme.light,
            child: SceneDiorama(
              art: art,
              layers: SceneLayers.strips,
              scroll: scroll,
            ),
          ),
        ),
      ),
    );
    Element piece() => tester.element(
      find.descendant(
        of: find.byKey(const ValueKey('diorama-strip-1')),
        matching: find.byType(StandUp),
      ),
    );
    final before = piece();
    final top = tester.getTopLeft(
      find.byKey(const ValueKey('diorama-strip-1')),
    );
    scroll.value = 40;
    await tester.pump();
    expect(identical(piece(), before), isTrue, reason: 'scrolled');
    scroll.value = 0;
    await tester.pump();
    expect(identical(piece(), before), isTrue, reason: 'back at the top');
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('diorama-strip-1'))),
      top,
    );
  });

  testWidgets('a strip\'s shadow mask folds with its strip: none while the '
      'strip lies flat, one step off while it stands', (tester) async {
    const shaded = SceneArt(
      sky: 'sc/sky.webp',
      front: 3,
      strips: [
        SceneStrip(
          file: 'sc/s0.webp',
          y: 0.1,
          x: 0,
          w: 1,
          shadow: 'sc/h0.webp',
        ),
        SceneStrip(file: 'sc/s1.webp', y: 0.05, x: 0.25, w: 0.5),
        SceneStrip(file: 'sc/s2.webp', y: 0, x: 0, w: 1),
        SceneStrip(file: 'sc/s3.webp', y: -0.02, x: 0, w: 1),
      ],
    );
    Future<void> at(Animation<double> stand) => tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 800)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Theme(
            data: AppTheme.light,
            child: BookStandUpScope(
              stand: stand,
              child: const SceneDiorama(
                art: shaded,
                layers: SceneLayers.strips,
              ),
            ),
          ),
        ),
      ),
    );
    final shadow = find.descendant(
      of: find.byKey(const ValueKey('diorama-strip-0')),
      matching: find.byType(StandUpShadow),
    );
    await at(kAlwaysDismissedAnimation);
    await tester.pump();
    expect(
      find.descendant(
        of: find.descendant(
          of: find.byKey(const ValueKey('diorama-strip-1')),
          matching: find.byType(StandUpShadow),
        ),
        matching: find.byType(Image),
      ),
      findsNothing,
      reason: 'no mask, no shadow',
    );
    final box = tester.renderObject<RenderMotionPoseBox>(
      find.descendant(of: shadow, matching: find.byType(MotionPoseBox)),
    );
    expect(box.mode, MotionPoseMode.play);
    expect(box.pose.opacityAt(box.animation.value), 0);
    await at(kAlwaysCompleteAnimation);
    final strip = tester.getRect(find.byKey(const ValueKey('diorama-strip-0')));
    final mask = tester.getRect(
      find.descendant(of: shadow, matching: find.byType(Image)),
    );
    expect(mask, strip.shift(BookTokens.shadowOffset));
  });

  test(
    'a pack scene loads its pictures from its folder, at the same sizes',
    () {
      const strip = SceneStrip(file: 'p/strip.webp', y: 0, x: 0, w: 0.5);
      const bundled = SceneArt(sky: 'p/sky.webp', strips: [strip], front: 0);
      const packed = SceneArt(
        sky: 'p/sky.webp',
        strips: [strip],
        front: 0,
        folder: '/docs/scene_pack/v1',
      );
      final a = SceneDiorama.layerImages(bundled, 400, 2);
      final b = SceneDiorama.layerImages(packed, 400, 2);
      for (var i = 0; i < a.length; i++) {
        final ra = a[i] as ResizeImage;
        final rb = b[i] as ResizeImage;
        expect(rb.width, ra.width);
        expect(ra.imageProvider, isA<AssetImage>());
        expect(rb.imageProvider, isA<FileImage>());
      }
      expect(
        (SceneDiorama.sceneImage(packed, 'p/sky.webp') as FileImage).file.path,
        '/docs/scene_pack/v1/p/sky.webp',
      );
    },
  );
}

/// A notifier that counts its listeners.
class _CountingNotifier extends ValueNotifier<double> {
  _CountingNotifier() : super(0);

  int listeners = 0;

  @override
  void addListener(VoidCallback listener) {
    listeners++;
    super.addListener(listener);
  }
}
