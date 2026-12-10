import 'dart:async';
import 'dart:convert';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/scene_art_source.dart';
import 'package:mukihylly/logic/scene_pick.dart';
import 'package:mukihylly/models/scene_art.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/motion/motion_pose_box.dart';
import 'package:mukihylly/ui/scene/scene_backdrop.dart';
import 'package:mukihylly/ui/scene/scene_diorama.dart';
import 'package:mukihylly/ui/scene/scene_front.dart';
import 'package:mukihylly/ui/scene/scene_precache.dart';
import 'package:mukihylly/ui/scene_scope.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';

import '../../helpers/fake_catalog.dart';

/// A 1 x 1 PNG: every scene picture in these tests.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

/// A 10 x 1 PNG: the front strip.
final Uint8List _wideBand = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAoAAAABCAYAAADn9T9+AAAAD0lEQVR4nGNoaGj4TwwGAPh6GPf6U+o9AAAAAElFTkSuQmCC',
);

/// Every scene in [ids], day and night, each with a sky and three strips.
String _sceneList(List<String> ids) => jsonEncode([
  for (final id in ids) {'id': id, ..._scene(id)},
]);

Map<String, Object> _scene(String id) {
  Map<String, Object> mode(String suffix) => {
    'sky': '$id/sky$suffix.png',
    'strips': [
      for (var i = 1; i <= 3; i++)
        {
          'file': '$id/strip-$i$suffix.png',
          'y': 0.1 * (3 - i),
          'x': 0.0,
          'w': 1.0,
        },
    ],
    'front': 2,
  };
  return {'diorama': mode(''), 'diorama_dark': mode('-dark')};
}

/// Serves the scene list and the pictures. A sky is held back until the
/// test lets it go, as a big sky decode on a busy phone is.
class SlowSkyBundle extends CachingAssetBundle {
  SlowSkyBundle(this.id, {this.all = const []});

  final String id;

  /// More scenes in the list.
  final List<String> all;
  final Map<String, Completer<void>> heldSkies = {};
  final List<String> loaded = [];

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{})!;
    }
    if (key == sceneListAsset) {
      return ByteData.sublistView(utf8.encode(_sceneList([id, ...all])));
    }
    loaded.add(key);
    if (broken.contains(key)) throw FlutterError('broken $key');
    if (key.contains('/sky')) {
      final held = heldSkies.putIfAbsent(key, Completer.new);
      if (!holding && !held.isCompleted) held.complete();
      await held.future;
    }
    // The front strip is a wide band, as the real ones are, so it fits in
    // front of the page (`SceneDiorama.frontMaxReach`).
    return ByteData.sublistView(key.contains('strip-3') ? _wideBand : _png);
  }

  /// Pictures that fail to load.
  final Set<String> broken = {};

  /// False once [releaseSkies] ran: later skies load at once.
  bool holding = true;

  void releaseSkies() {
    holding = false;
    for (final c in heldSkies.values) {
      if (!c.isCompleted) c.complete();
    }
  }
}

/// The pictures the backdrop draws now, by file name, with whether each
/// has a decoded frame on screen.
Map<String, bool> drawn(WidgetTester tester) {
  final result = <String, bool>{};
  final images = find.descendant(
    of: find.byType(SceneDiorama),
    matching: find.byType(Image),
  );
  for (final e in images.evaluate()) {
    final image = e.widget as Image;
    final asset = (image.image as ResizeImage).imageProvider as AssetImage;
    // A failed picture draws nothing: no RawImage under it.
    final raw = find
        .descendant(of: find.byWidget(image), matching: find.byType(RawImage))
        .evaluate();
    result[asset.assetName.split('/').last] =
        raw.isNotEmpty && (raw.single.widget as RawImage).image != null;
  }
  return result;
}

/// Lets real time pass for the engine's picture decodes, then builds.
Future<void> decode(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    // Past the theme fade too, so a new brightness has landed.
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<CollectionStore> pumpBackdrop(
  WidgetTester tester,
  SlowSkyBundle bundle, {
  ThemeSetting theme = ThemeSetting.light,
  Key? key,
  String? scenery,
  int seed = 1,
  bool reduced = false,
  Widget? home,
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = fakeCollection(
    settings: AppSettings(scenery: scenery ?? bundle.id, theme: theme),
  );
  await tester.pumpWidget(
    DefaultAssetBundle(
      bundle: bundle,
      child: CollectionScope(
        store: store,
        child: SceneScope(
          session: SceneSession(random: Random(seed)),
          child: MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: theme == ThemeSetting.dark
                ? ThemeMode.dark
                : ThemeMode.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
              child: child!,
            ),
            home: home ?? SceneBackdrop(key: key),
          ),
        ),
      ),
    ),
  );
  return store;
}

void main() {
  const id = 'pencil-meadow-day';

  setUp(() {
    ScenePrecache.clear();
    imageCache.clear();
    imageCache.clearLiveImages();
  });

  testWidgets('a late sky never leaves the strips on bare paper: the sky and '
      'the strips arrive in one frame', (tester) async {
    final bundle = SlowSkyBundle(id);
    await pumpBackdrop(tester, bundle);
    await decode(tester);
    // The strips have decoded, the sky has not: nothing of the scene is on
    // screen yet (the old order drew the three strips here).
    expect(bundle.loaded, contains('assets/scenes/$id/strip-1.png'));
    expect(bundle.loaded, contains('assets/scenes/$id/sky.png'));
    expect(
      drawn(tester).values.where((on) => on),
      isEmpty,
      reason: 'strips drawn before the sky: ${drawn(tester)}',
    );

    bundle.releaseSkies();
    await decode(tester);
    expect(drawn(tester), {
      'sky.png': true,
      'strip-1.png': true,
      'strip-2.png': true,
      'strip-3.png': true,
    });
  });

  testWidgets('a scene that is warm already draws whole in the first frame '
      '(a page pushed over Home: no paper flash)', (tester) async {
    final bundle = SlowSkyBundle(id)..releaseSkies();
    await pumpBackdrop(tester, bundle);
    await decode(tester);
    expect(drawn(tester).values, everyElement(isTrue));

    // A second backdrop, as a pushed page builds one: whole at once.
    await pumpBackdrop(tester, bundle, key: UniqueKey());
    expect(drawn(tester), hasLength(4));
    expect(drawn(tester).values, everyElement(isTrue));
  });

  testWidgets('a theme switch keeps the day scene until the whole night '
      'scene is ready', (tester) async {
    final bundle = SlowSkyBundle(id);
    // The day sky is let through at once, the night sky is held.
    bundle.heldSkies['assets/scenes/$id/sky.png'] = Completer()..complete();
    await pumpBackdrop(tester, bundle);
    await decode(tester);
    expect(drawn(tester).keys, contains('sky.png'));

    await pumpBackdrop(tester, bundle, theme: ThemeSetting.dark);
    await decode(tester);
    expect(drawn(tester).keys, contains('sky.png'), reason: 'day kept');
    expect(drawn(tester).values, everyElement(isTrue));

    bundle.releaseSkies();
    await decode(tester);
    expect(drawn(tester), {
      'sky-dark.png': true,
      'strip-1-dark.png': true,
      'strip-2-dark.png': true,
      'strip-3-dark.png': true,
    });
  });

  testWidgets('a picture that fails counts as done: the rest still shows', (
    tester,
  ) async {
    final bundle = SlowSkyBundle('pencil-sea-rocks');
    // A sky that never comes back fails: the strips must not wait forever.
    bundle.broken.add('assets/scenes/pencil-sea-rocks/sky.png');
    await pumpBackdrop(tester, bundle);
    await decode(tester);
    expect(drawn(tester), {
      'sky.png': false,
      'strip-1.png': true,
      'strip-2.png': true,
      'strip-3.png': true,
    });
  });

  testWidgets('the start-up warm-up decodes the scene the app session '
      'picks, so Home draws it whole in its first frame', (tester) async {
    final ids = [for (final s in allScenes) s.id];
    for (final seed in [3, 8]) {
      ScenePrecache.clear();
      imageCache.clear();
      final bundle = SlowSkyBundle(ids.first, all: ids.skip(1).toList())
        ..releaseSkies();
      // "Change each time": main.dart warms with a random source from the
      // seed it also gives the app.
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      await tester.runAsync(
        () => ScenePrecache.warmStart(
          settings: const AppSettings(),
          random: Random(seed),
          view: tester.view,
          bundle: bundle,
        ),
      );
      final picked = SceneSession(random: Random(seed))
          .current(const AppSettings())
          .id;
      expect(bundle.loaded, isNotEmpty);
      expect(
        bundle.loaded.every((f) => f.contains('/$picked/')),
        isTrue,
        reason: '${bundle.loaded}',
      );
      await pumpBackdrop(
        tester,
        bundle,
        scenery: AppSettings.randomScenery,
        seed: seed,
        key: UniqueKey(),
      );
      expect(drawn(tester), hasLength(4), reason: 'seed $seed');
      expect(drawn(tester).values, everyElement(isTrue));
    }
  });

  testWidgets('a book page\'s wall, strips and front use the warm-up\'s '
      'width: Home draws them whole in its first frame', (tester) async {
    final bundle = SlowSkyBundle(id)..releaseSkies();
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    await tester.runAsync(
      () => ScenePrecache.warmStart(
        settings: const AppSettings(scenery: id),
        random: Random(1),
        view: tester.view,
        bundle: bundle,
      ),
    );
    final warmed = bundle.loaded.length;
    await pumpBackdrop(
      tester,
      bundle,
      home: const BookPage(
        pageKey: 'home',
        crease: BookCrease.short,
        slivers: [SliverToBoxAdapter(child: SizedBox(height: 10))],
      ),
    );
    final now = drawn(tester);
    // The wall's sky, the two stage strips and the front strip.
    expect(now, hasLength(4), reason: '$now');
    expect(now.values, everyElement(isTrue), reason: '$now');
    expect(bundle.loaded, hasLength(warmed), reason: 'nothing decoded again');
  });

  testWidgets('the warm-up races Home\'s first frames: paper, then the whole '
      'scene, never part of it, and every picture decodes once', (
    tester,
  ) async {
    final bundle = SlowSkyBundle(id);
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // As main.dart: not awaited before the app builds.
    unawaited(
      ScenePrecache.warmStart(
        settings: const AppSettings(scenery: id),
        random: Random(1),
        view: tester.view,
        bundle: bundle,
      ),
    );
    await pumpBackdrop(tester, bundle);
    final seen = <String>{};
    for (var i = 0; i < 8; i++) {
      if (i == 3) bundle.releaseSkies();
      await decode(tester);
      final now = drawn(tester);
      seen.add(
        now.isEmpty ? 'paper' : (now.values.every((d) => d) ? 'whole' : 'part'),
      );
      expect(now.values.every((d) => d) || now.isEmpty, isTrue, reason: '$now');
    }
    expect(seen, {'paper', 'whole'});
    // Home joined the warm-up's decodes: no picture was loaded twice.
    expect(bundle.loaded.toSet().length, bundle.loaded.length);
  });

  testWidgets('a view that gets its size after main starts is still warmed', (
    tester,
  ) async {
    final bundle = SlowSkyBundle(id)..releaseSkies();
    tester.view.physicalSize = Size.zero;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final warm = ScenePrecache.warmStart(
      settings: const AppSettings(scenery: id),
      random: Random(1),
      view: tester.view,
      bundle: bundle,
    );
    // The metrics arrive while the scene list loads.
    tester.view.physicalSize = const Size(400, 800);
    var finished = false;
    unawaited(warm.then((_) => finished = true));
    for (var i = 0; i < 10 && !finished; i++) {
      await decode(tester);
    }
    expect(finished, isTrue);
    expect(bundle.loaded, contains('assets/scenes/$id/sky.png'));
    expect(
      ScenePrecache.isReady(
        // Day art of the one scene, as the backdrop asks for it.
        parseSceneArt(_sceneList([id]))[id]!.day,
        width: 400,
        ratio: 1,
        bundle: bundle,
      ),
      isTrue,
    );
  });

  test('holding the first frame lets it go when the scene is ready, or at '
      'the cap', () {
    fakeAsync((async) {
      final calls = <String>[];
      final ready = Completer<void>();
      ScenePrecache.holdFirstFrame(
        ready.future,
        cap: const Duration(milliseconds: 300),
        defer: () => calls.add('defer'),
        allow: () => calls.add('allow'),
      );
      expect(calls, ['defer']);
      async.elapse(const Duration(milliseconds: 100));
      ready.complete();
      async.flushMicrotasks();
      expect(calls, ['defer', 'allow']);

      calls.clear();
      ScenePrecache.holdFirstFrame(
        Completer<void>().future, // hangs
        cap: const Duration(milliseconds: 300),
        defer: () => calls.add('defer'),
        allow: () => calls.add('allow'),
      );
      async.elapse(const Duration(milliseconds: 299));
      expect(calls, ['defer']);
      async.elapse(const Duration(milliseconds: 2));
      expect(calls, ['defer', 'allow']);

      calls.clear();
      ScenePrecache.holdFirstFrame(
        Future<void>.error(StateError('broken')),
        cap: const Duration(milliseconds: 300),
        defer: () => calls.add('defer'),
        allow: () => calls.add('allow'),
      );
      async.flushMicrotasks();
      expect(calls, ['defer', 'allow']);
      async.elapse(const Duration(seconds: 1));
    });
  });

  test('a scene let go while it still decodes counts as done, so nothing '
      'waits for ever', () async {
    final art = parseSceneArt(_sceneList(['a']))['a']!.day;
    final bundle = SlowSkyBundle('a');
    final first = ScenePrecache.warm(art, width: 10, ratio: 1, bundle: bundle);
    // Two newer scenes push it out of the [keep] held ones.
    ScenePrecache.warm(art, width: 20, ratio: 1, bundle: bundle);
    ScenePrecache.warm(art, width: 30, ratio: 1, bundle: bundle);
    await first.timeout(const Duration(seconds: 2));
  });

  testWidgets('a widget whose warm-up was let go before the decode listens '
      'to the fresh one and draws the scene (finding 15)', (tester) async {
    final bundle = SlowSkyBundle(id);
    // Reduced motion: no stand-up animation to rebuild the widget on its own.
    await pumpBackdrop(tester, bundle, reduced: true);
    await decode(tester);
    expect(drawn(tester).values.where((on) => on), isEmpty);

    // Three keys in all: the widget's own warm-up is the oldest and goes.
    final art = parseSceneArt(_sceneList([id]))[id]!.day;
    ScenePrecache.warm(art, width: 11, ratio: 1, bundle: bundle);
    ScenePrecache.warm(art, width: 12, ratio: 1, bundle: bundle);
    // The let-go future completes, the widget builds again and warms anew.
    await tester.pump();
    await tester.pump();

    bundle.releaseSkies();
    await decode(tester);
    expect(drawn(tester), {
      'sky.png': true,
      'strip-1.png': true,
      'strip-2.png': true,
      'strip-3.png': true,
    });
  });

  /// The stand-up boxes of the scene's layers now drawn, and their modes.
  /// The layers that rise in the stand-up: one pose box per strip, none for
  /// the sky and none at rest.
  int rising(WidgetTester tester) => find
      .descendant(
        of: find.byType(SceneDiorama),
        matching: find.byType(MotionPoseBox),
      )
      .evaluate()
      .length;

  /// The paint alpha of each layer, back to front (the sky first), or null
  /// for a layer drawn plain.
  List<double?> alphas(WidgetTester tester) => [
    for (final image in tester.widgetList<Image>(
      find.descendant(
        of: find.byType(SceneDiorama),
        matching: find.byType(Image),
      ),
    ))
      image.opacity?.value,
  ];

  /// Whether the screen has a see-through opacity layer (only the scene is
  /// on it).
  bool opacityLayers(WidgetTester tester) {
    var found = false;
    void visit(Layer? layer) {
      while (layer != null) {
        // The route's own fade sits at full alpha, which costs nothing.
        if (layer is OpacityLayer && (layer.alpha ?? 255) < 255) found = true;
        if (layer is ContainerLayer) visit(layer.firstChild);
        layer = layer.nextSibling;
      }
    }

    visit(tester.binding.renderViews.first.debugLayer);
    return found;
  }

  /// The full asset path of each drawn layer.
  Set<String> drawnAssets(WidgetTester tester) => {
    for (final image in tester.widgetList<Image>(
      find.descendant(
        of: find.byType(SceneDiorama),
        matching: find.byType(Image),
      ),
    ))
      if (find
          .descendant(of: find.byWidget(image), matching: find.byType(RawImage))
          .evaluate()
          .any((e) => (e.widget as RawImage).image != null))
        ((image.image as ResizeImage).imageProvider as AssetImage).assetName,
  };

  /// Lets real time pass in small steps, one plain frame each, until the
  /// scene is drawn. Returns the frames it took.
  Future<int> untilDrawn(WidgetTester tester) async {
    for (var i = 1; i <= 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      if (drawn(tester).isNotEmpty) return i;
    }
    fail('the scene never arrived');
  }

  /// Like [untilDrawn], but in frames of 16 ms (a stand-up started by the
  /// swap would still be playing) until [asset] is drawn.
  Future<void> untilAsset(WidgetTester tester, String asset) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 16));
      if (drawnAssets(tester).any((a) => a.endsWith(asset))) return;
    }
    fail('$asset never arrived');
  }

  testWidgets('a cold start stands the scene up when it is ready, not at the '
      'first frame (owner, S3)', (tester) async {
    final bundle = SlowSkyBundle(id);
    await pumpBackdrop(tester, bundle);
    await decode(tester);
    // Paper so far: nothing drawn, nothing playing.
    expect(drawn(tester), isEmpty);
    expect(tester.hasRunningAnimations, isFalse);

    bundle.releaseSkies();
    await untilDrawn(tester);
    // The whole scene, in its stand-up: the sky fades, the three strips
    // rise and fade.
    expect(drawn(tester).values, everyElement(isTrue));
    expect(rising(tester), 3);
    expect(tester.hasRunningAnimations, isTrue);
    final motion = AppMotion.of(tester.element(find.byType(SceneDiorama)));
    expect(motion.popUpTotal(4), lessThanOrEqualTo(motion.popSettle));

    // Back to front: each layer is at most as far in as the one behind it,
    // and the front one has not started yet.
    await tester.pump(const Duration(milliseconds: 40));
    final early = alphas(tester).cast<double>();
    expect(early, hasLength(4));
    for (var i = 1; i < early.length; i++) {
      expect(early[i], lessThanOrEqualTo(early[i - 1]));
    }
    expect(early.first, greaterThan(early.last));
    // The fade is paint alpha: no opacity layer over a full-screen picture.
    expect(opacityLayers(tester), isFalse);

    await tester.pump(motion.popSettle);
    expect(tester.hasRunningAnimations, isFalse);
    // At rest the scene is plain pictures again: no pose boxes, no alpha.
    expect(rising(tester), 0);
    expect(alphas(tester), List.filled(4, null));
    expect(drawn(tester).values, everyElement(isTrue));
  });

  testWidgets('a back and a front part arrive in one frame and stand up as '
      'one scene (owner decision Q)', (tester) async {
    final bundle = SlowSkyBundle(id);
    final extent = SceneFrontExtent();
    addTearDown(extent.dispose);
    await pumpBackdrop(
      tester,
      bundle,
      home: Stack(
        fit: StackFit.expand,
        children: [
          const SceneBackdrop(layers: SceneLayers.back),
          SceneFront(extent: extent),
        ],
      ),
    );
    await decode(tester);
    expect(drawn(tester), isEmpty);

    bundle.releaseSkies();
    await untilDrawn(tester);
    // Both parts in the same frame: the whole scene, nothing missing.
    expect(drawn(tester), {
      'sky.png': true,
      'strip-1.png': true,
      'strip-2.png': true,
      'strip-3.png': true,
    });
    expect(find.byType(SceneDiorama), findsNWidgets(2));
    // The front strip rises in the same stand-up, last, as in the whole
    // scene: back to front, each layer at most as far in as the one behind.
    expect(rising(tester), 3);
    await tester.pump(const Duration(milliseconds: 40));
    final early = alphas(tester).cast<double>();
    expect(early, hasLength(4));
    for (var i = 1; i < early.length; i++) {
      expect(early[i], lessThanOrEqualTo(early[i - 1]));
    }
    expect(opacityLayers(tester), isFalse);
    final motion = AppMotion.of(tester.element(find.byType(SceneFront)));
    await tester.pump(motion.popSettle);
    expect(tester.hasRunningAnimations, isFalse);
    expect(alphas(tester), List.filled(4, null));
  });

  testWidgets('a pushed page with a warm scene draws it at rest', (
    tester,
  ) async {
    final bundle = SlowSkyBundle(id)..releaseSkies();
    await pumpBackdrop(tester, bundle);
    await untilDrawn(tester);
    await tester.pump(const Duration(seconds: 1));
    // A new backdrop (a pushed page over Home): warm in its first frame.
    await pumpBackdrop(tester, bundle, key: UniqueKey());
    expect(drawn(tester).values, everyElement(isTrue));
    expect(rising(tester), 0);
    expect(alphas(tester), List.filled(4, null));
    expect(tester.hasRunningAnimations, isFalse);
  });

  /// Stands a cold scene up and lets it settle, then swaps with [swap] on
  /// the same backdrop. In the first frame that draws [asset], the scene is
  /// at rest.
  Future<void> swapLandsAtRest(
    WidgetTester tester,
    SlowSkyBundle bundle,
    Future<void> Function(Key key, CollectionStore store) swap,
    String asset,
  ) async {
    final key = UniqueKey();
    final store = await pumpBackdrop(tester, bundle, key: key);
    await decode(tester);
    bundle.releaseSkies();
    await untilDrawn(tester);
    expect(rising(tester), 3, reason: 'the cold start stands up');
    await tester.pump(const Duration(seconds: 1));
    expect(rising(tester), 0);
    final state = tester.state(find.byType(SceneWhenReady));

    await swap(key, store);
    await untilAsset(tester, asset);
    // The same backdrop, so the swap path is what ran.
    expect(tester.state(find.byType(SceneWhenReady)), same(state));
    expect(drawn(tester).values, everyElement(isTrue));
    expect(rising(tester), 0);
    expect(alphas(tester), List.filled(4, null));
  }

  testWidgets('a theme swap draws the new scene at rest', (tester) async {
    final bundle = SlowSkyBundle(id);
    await swapLandsAtRest(
      tester,
      bundle,
      (key, _) =>
          pumpBackdrop(tester, bundle, key: key, theme: ThemeSetting.dark),
      '$id/sky-dark.png',
    );
  });

  testWidgets('a scenery swap draws the new scene at rest', (tester) async {
    const other = 'pencil-sea-rocks';
    final bundle = SlowSkyBundle(id, all: [other]);
    await swapLandsAtRest(
      tester,
      bundle,
      (_, store) async =>
          store.updateSettings((s) => s.copyWith(scenery: other)),
      '$other/sky.png',
    );
  });

  testWidgets('under reduced motion the scene just appears', (tester) async {
    final bundle = SlowSkyBundle(id);
    await pumpBackdrop(tester, bundle, reduced: true);
    await decode(tester);
    bundle.releaseSkies();
    await untilDrawn(tester);
    expect(drawn(tester).values, everyElement(isTrue));
    expect(rising(tester), 0);
    expect(alphas(tester), List.filled(4, null));
    expect(tester.hasRunningAnimations, isFalse);
  });
}
