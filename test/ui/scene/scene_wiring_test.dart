import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/scene_art_source.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_view.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/scene/scene_backdrop.dart';
import 'package:mukihylly/ui/scene/scene_diorama.dart';

import '../../helpers/fake_catalog.dart';
import '../perf/first_frame_test.dart' show layerMakers;

/// Serves the real `scenes.json` at once, so the scene list loads inside fake
/// time. Every other asset (the pictures) is missing, which draws nothing.
class _SceneListBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    // An empty asset manifest, so a picture is looked up and then not found.
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{})!;
    }
    if (key != sceneListAsset) throw FlutterError('No asset $key in a test');
    final bytes = File(key).readAsBytesSync();
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

/// Opens [route] on a 400 x 800 phone with [owned] mugs on the Shelf and the
/// scene art loaded from the real `scenes.json`.
Future<CollectionStore> open(
  WidgetTester tester,
  String route, {
  int owned = 12,
  String scenery = 'pencil-meadow-day',
  ThemeSetting theme = ThemeSetting.light,
  MotionSetting motion = MotionSetting.full,
  double height = 800,
}) async {
  tester.view.physicalSize = Size(400, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final catalog = sampleCatalog();
  final store = fakeCollection(
    settings: AppSettings(
      scenery: scenery,
      theme: theme,
      motion: motion,
      unlockedScenes: [scenery],
    ),
    entries: {
      for (final mug in catalog.mugs.take(owned))
        mug.id: CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1)),
    },
  );
  await tester.pumpWidget(
    DefaultAssetBundle(
      bundle: _SceneListBundle(),
      child: MukihyllyApp(
        repository: fakeRepository(catalog: catalog),
        collection: store,
      ),
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(route);
  await tester.pumpAndSettle();
  return store;
}

/// The page's scene behind the body (not the thumbnails on Scenery, which
/// are dioramas too, and not the front layer of a [SceneFront]).
Finder diorama({bool skipOffstage = true}) => find.descendant(
  of: find.byType(SceneBackdrop, skipOffstage: skipOffstage),
  matching: find.byWidgetPredicate(
    (w) => w is SceneDiorama && w.layers != SceneLayers.front,
    skipOffstage: skipOffstage,
  ),
);

/// A book page draws its scene in two dioramas: the wall (the sky) and the
/// stage strips in front of it. This is the stage.
Finder stage() => find.descendant(
  of: find.byType(SceneBackdrop),
  matching: find.byWidgetPredicate(
    (w) => w is SceneDiorama && w.layers.isBook && w.layers != SceneLayers.wall,
  ),
);

/// The scene's pictures, the sky first; the strips' flat shadow masks left
/// out.
Iterable<String> sceneFiles(WidgetTester tester) => [
  for (final image in tester.widgetList<Image>(
    find.descendant(of: diorama(), matching: find.byType(Image)),
  ))
    if (!((image.image as ResizeImage).imageProvider as AssetImage).assetName
        .contains('/shadow-'))
      ((image.image as ResizeImage).imageProvider as AssetImage).assetName,
];

/// Where strip [i] stands: its picture's repaint boundary, the last one
/// under the strip (its shadow's comes first).
Offset strip(WidgetTester tester, int i) => tester.getTopLeft(
  find
      .descendant(
        of: find.byKey(ValueKey('diorama-strip-$i')),
        matching: find.byType(RepaintBoundary),
      )
      .last,
);

void main() {
  for (final route in [AppRoutes.shelf, AppRoutes.missing]) {
    testWidgets('$route stands in front of the scene the session picked', (
      tester,
    ) async {
      await open(tester, route, owned: route == AppRoutes.shelf ? 12 : 0);
      final files = sceneFiles(tester).toList();
      expect(files.first, 'assets/scenes/pencil-meadow-day/sky-tall.webp');
      expect(files, hasLength(5));
      expect(files.every((f) => f.contains('pencil-meadow-day/')), isTrue);
      expect(files.any((f) => f.contains('-dark')), isFalse);
      // The scene stands on the back wall of the page, above the floor.
      // Laid out at the page width (the width the start-up warms), clipped
      // to the wall panel.
      final scene = tester.getRect(stage());
      expect(scene.top, 0);
      expect(scene.size.width, 400);
      expect(scene.bottom, lessThanOrEqualTo(800 * BookTokens.creaseTall));
      // The sky is clipped to the wall panel, hard-edged.
      final clip = tester.renderObject<RenderClipRect>(
        find
            .ancestor(
              of: find.byWidgetPredicate(
                (w) => w is SceneDiorama && w.layers == SceneLayers.wall,
              ),
              matching: find.byType(ClipRect),
            )
            .first,
      );
      expect(clip.clipBehavior, Clip.hardEdge);
      final wallBox = clip.size;
      expect(
        clip.clipper!.getClip(wallBox),
        Rect.fromLTRB(
          BookGutter.width + BookTokens.wallInset,
          BookTokens.wallTop,
          400 - BookTokens.stackEdge - BookTokens.wallInset,
          wallBox.height,
        ),
      );
    });
  }

  testWidgets('the evening version shows in dark mode, never a dimmed day', (
    tester,
  ) async {
    await open(tester, AppRoutes.shelf, theme: ThemeSetting.dark);
    final files = sceneFiles(tester).toList();
    expect(files.first, 'assets/scenes/pencil-meadow-day/sky-tall-dark.webp');
    expect(files.skip(1).every((f) => f.endsWith('-dark.webp')), isTrue);
    expect(files, hasLength(5));
  });

  testWidgets('another scene is picked from the settings', (tester) async {
    await open(tester, AppRoutes.shelf, scenery: 'pencil-starry-verandah');
    final files = sceneFiles(tester).toList();
    expect(files.first, 'assets/scenes/pencil-starry-verandah/sky-tall.webp');
    // The sky and all five strips.
    expect(files, hasLength(6));
    expect(files.every((f) => f.contains('/pencil-starry-verandah/')), isTrue);
  });

  testWidgets('a mark does not rebuild the scene, a new scenery changes it', (
    tester,
  ) async {
    final store = await open(tester, AppRoutes.shelf);
    final before = tester.widget<SceneDiorama>(stage());
    final mug = sampleCatalog().mugs.last;
    store.mark(mug.id, Mark.wishlist);
    await tester.pump();
    expect(identical(tester.widget<SceneDiorama>(stage()), before), isTrue);
    store.updateSettings((s) => s.copyWith(scenery: 'pencil-starry-verandah'));
    await tester.pumpAndSettle();
    expect(
      sceneFiles(tester).first,
      'assets/scenes/pencil-starry-verandah/sky-tall.webp',
    );
  });

  testWidgets('scrolling the Shelf moves the middle layers a little', (
    tester,
  ) async {
    await open(tester, AppRoutes.shelf, owned: 12, height: 480);
    final before = strip(tester, 0);
    final mid = strip(tester, 1);
    final front = strip(tester, 3);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    final far = before.dy - strip(tester, 0).dy;
    // The stage stops where the floor sheet reaches the header band.
    final scrolled = BookPage.of(tester.element(find.byType(CustomScrollView)))
        .scroll
        .value;
    final offset = tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          ),
        )
        .position
        .pixels;
    expect(scrolled, greaterThan(0));
    expect(scrolled, lessThan(offset));
    // The far strip slides at its depth's parallax, the mid strips more
    // (at this height the front does not fit, so strip 3 is a mid strip).
    expect(far, closeTo(scrolled * BookTokens.parallaxFar, 1));
    expect(mid.dy - strip(tester, 1).dy, greaterThan(far));
    expect(front.dy - strip(tester, 3).dy, greaterThan(far));
  });

  testWidgets('a mug opened from a scrolled Shelf stands the scene on its own '
      'wall, and the Shelf is as it was when the mug closes', (tester) async {
    await open(tester, AppRoutes.shelf, owned: 12, height: 480);
    final rest = strip(tester, 0);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    final home = [for (var i = 0; i < 4; i++) strip(tester, i)];
    expect(home.first, isNot(rest), reason: 'the Shelf slid its scene');

    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.pushNamed(AppRoutes.mug(sampleCatalog().mugs.first.id));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    // The page is a book page: its own wall and stage (owner decision D1)
    // over Home's.
    expect(diorama(skipOffstage: false), findsNWidgets(4));
    await tester.pumpAndSettle();
    nav.pop();
    await tester.pumpAndSettle();
    expect(diorama(), findsNWidgets(2));
    expect([for (var i = 0; i < 4; i++) strip(tester, i)], home);
  });

  for (final (scenery, trees) in [
    ('pencil-snowy-yard', 0),
    ('pencil-kitchen-table', 0),
    ('pencil-harbour-morning', 0),
    ('pencil-midsummer-night', 0),
    ('pencil-meadow-day', 2),
    ('ink-spruce-wood', 2),
  ]) {
    testWidgets('the mug page on $scenery has $trees frame trees, and the mug, '
        'the steam and the bird either way', (tester) async {
      // Force the page change that brings the bird, by day.
      const page = 'mug:vd-1991-lantern';
      BookGag.enabled = true;
      BookGag.now = () => DateTime(2026, 6, 1, 12);
      addTearDown(() {
        BookGag.enabled = null;
        BookGag.now = DateTime.now;
        BookGag.turns = 0;
      });
      var turn = 1;
      while (BookGag.pick(page, turn, const [MugDetailScreen.handleSpot]) ==
          null) {
        turn++;
      }
      for (final theme in [ThemeSetting.light, ThemeSetting.dark]) {
        BookGag.turns = turn;
        await open(
          tester,
          AppRoutes.mug('vd-1991-lantern'),
          scenery: scenery,
          theme: theme,
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(PencilFrameTree), findsNWidgets(trees));
        expect(find.byType(MugHero), findsOneWidget);
        expect(find.byType(PencilDoodle), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(BookGag),
            matching: find.byType(PencilCritter),
          ),
          findsOneWidget,
        );
      }
    });
  }

  testWidgets('scrolling Not yet owned moves the middle layers too', (
    tester,
  ) async {
    await open(tester, AppRoutes.missing, owned: 0);
    final before = strip(tester, 0);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(before.dy - strip(tester, 0).dy, greaterThan(1));
  });

  testWidgets('a scroll builds no list row again', (tester) async {
    // Short, so the planks do not fit and the shelf is the lazy list.
    await open(tester, AppRoutes.shelf, owned: 12, height: 480);
    final rowBefore = tester.widget<ShelfRow>(find.byType(ShelfRow).first);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -100));
    await tester.pump();
    expect(
      identical(
        tester.widget<ShelfRow>(find.byType(ShelfRow).first),
        rowBefore,
      ),
      isTrue,
    );
  });

  testWidgets('Reduced motion keeps every layer still', (tester) async {
    await open(
      tester,
      AppRoutes.shelf,
      owned: 12,
      height: 480,
      motion: MotionSetting.reduced,
    );
    final rest = [for (var i = 0; i < 4; i++) strip(tester, i)];
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect([for (var i = 0; i < 4; i++) strip(tester, i)], rest);
  });

  for (final route in [AppRoutes.shelf, AppRoutes.missing]) {
    testWidgets('$route with the scene has no offscreen layer, and no wash', (
      tester,
    ) async {
      await open(
        tester,
        route,
        owned: route == AppRoutes.shelf ? 12 : 0,
        theme: ThemeSetting.dark,
      );
      expect(diorama(), findsNWidgets(2), reason: 'the wall and the stage');
      for (final (name, finder) in layerMakers) {
        expect(finder, findsNothing, reason: '$name on $route');
      }
      expect(
        find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == AppColors.dark.sceneDim,
        ),
        findsNothing,
      );
    });
  }

  for (final route in [AppRoutes.mug(sampleCatalog().mugs.first.id)]) {
    testWidgets('$route is a diorama page: the full scene, no wash', (
      tester,
    ) async {
      await open(tester, route);
      expect(diorama(), findsNWidgets(2), reason: 'the wall and the stage');
      expect(
        sceneFiles(tester).first,
        'assets/scenes/pencil-meadow-day/sky-tall.webp',
      );
      expect(
        tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((p) => p.foregroundPainter)
            .whereType<PaperPainter>(),
        isEmpty,
      );
      for (final (name, finder) in layerMakers) {
        expect(finder, findsNothing, reason: '$name on $route');
      }
    });
  }

  for (final route in [
    AppRoutes.settings,
    AppRoutes.scenery,
    AppRoutes.sponsors,
    AppRoutes.about,
  ]) {
    testWidgets('$route stands on the same scene as the back wall of a book '
        'page, with no wash', (tester) async {
      await open(tester, route, theme: ThemeSetting.dark);
      expect(find.byType(BookPage), findsOneWidget);
      // The wall's sky, and the front strip in front of the floor.
      expect(diorama(), findsWidgets);
      expect(
        sceneFiles(tester).first,
        'assets/scenes/pencil-meadow-day/sky-tall-dark.webp',
      );
      expect(
        tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((p) => p.foregroundPainter)
            .whereType<PaperPainter>(),
        isEmpty,
        reason: 'the wash is gone (owner decision D6)',
      );
      expect(find.byType(PaperPage), findsNothing);
      for (final (name, finder) in layerMakers) {
        expect(finder, findsNothing, reason: '$name on $route');
      }
    });
  }
}
