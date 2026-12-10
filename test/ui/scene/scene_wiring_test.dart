import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/scene_art_source.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart';
import 'package:mukihylly/ui/book/book.dart';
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
    settings: AppSettings(scenery: scenery, theme: theme, motion: motion),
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

Iterable<String> sceneFiles(WidgetTester tester) => [
  for (final image in tester.widgetList<Image>(
    find.descendant(of: diorama(), matching: find.byType(Image)),
  ))
    ((image.image as ResizeImage).imageProvider as AssetImage).assetName,
];

/// Where strip [i] stands: its picture's repaint boundary (the stand-up
/// box is gone once the scene is at rest).
Offset strip(WidgetTester tester, int i) => tester.getTopLeft(
  find.descendant(
    of: find.byKey(ValueKey('diorama-strip-$i')),
    matching: find.byType(RepaintBoundary),
  ),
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
      // The scene is behind the app bar and the list, not over them.
      final scene = tester.getRect(diorama());
      expect(scene.top, 0);
      expect(scene.size, const Size(400, 800));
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
    await open(tester, AppRoutes.shelf, scenery: 'ink-starry-verandah');
    final files = sceneFiles(tester).toList();
    expect(files.first, 'assets/scenes/ink-starry-verandah/sky-tall-day.webp');
    // The sky and four strips: the narrow post is left out (art pass, 16).
    expect(files, hasLength(5));
    expect(files.any((f) => f.contains('strip-5')), isFalse);
  });

  testWidgets('a mark does not rebuild the scene, a new scenery changes it', (
    tester,
  ) async {
    final store = await open(tester, AppRoutes.shelf);
    final before = tester.widget<SceneDiorama>(diorama());
    final mug = sampleCatalog().mugs.last;
    store.mark(mug.id, Mark.wishlist);
    await tester.pump();
    expect(identical(tester.widget<SceneDiorama>(diorama()), before), isTrue);
    store.updateSettings((s) => s.copyWith(scenery: 'ink-starry-verandah'));
    await tester.pumpAndSettle();
    expect(
      sceneFiles(tester).first,
      'assets/scenes/ink-starry-verandah/sky-tall-day.webp',
    );
  });

  testWidgets('scrolling the Shelf moves the middle layers a little', (
    tester,
  ) async {
    await open(tester, AppRoutes.shelf, owned: 12, height: 480);
    final before = strip(tester, 0);
    final front = strip(tester, 3);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(before.dy - strip(tester, 0).dy, greaterThan(1));
    expect(before.dy - strip(tester, 0).dy, lessThan(40));
    expect(strip(tester, 3), front);
  });

  testWidgets('a mug opened from a scrolled Shelf draws the scene where Home '
      'left it, through the fade and back', (tester) async {
    await open(tester, AppRoutes.shelf, owned: 12, height: 480);
    final rest = strip(tester, 0);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    final home = [for (var i = 0; i < 4; i++) strip(tester, i)];
    expect(home.first, isNot(rest), reason: 'the Shelf slid its scene');

    // Every copy of each strip (Home's and the page's) at one place.
    void lineUp(String when) {
      for (var i = 0; i < 4; i++) {
        final at = find.descendant(
          of: find.byKey(ValueKey('diorama-strip-$i'), skipOffstage: false),
          matching: find.byType(RepaintBoundary),
          skipOffstage: false,
        );
        for (final e in at.evaluate()) {
          final box = e.renderObject! as RenderBox;
          expect(box.localToGlobal(Offset.zero), home[i], reason: '$when $i');
        }
      }
    }

    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.pushNamed(AppRoutes.mug(sampleCatalog().mugs.first.id));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(diorama(skipOffstage: false), findsNWidgets(2));
    lineUp('opening');
    await tester.pumpAndSettle();
    lineUp('landed');
    nav.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    lineUp('closing');
    await tester.pumpAndSettle();
    lineUp('back home');
  });

  testWidgets('scrolling Not yet owned moves the middle layers too', (
    tester,
  ) async {
    await open(tester, AppRoutes.missing, owned: 0);
    final before = strip(tester, 0);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(before.dy - strip(tester, 0).dy, greaterThan(1));
  });

  testWidgets('a scroll builds no list row again', (tester) async {
    // Short, so the planks do not fit and the shelf is the lazy list.
    await open(tester, AppRoutes.shelf, owned: 12, height: 480);
    final listBefore = tester.widget<ListView>(find.byType(ListView));
    await tester.drag(find.byType(ListView), const Offset(0, -100));
    await tester.pump();
    expect(
      identical(tester.widget<ListView>(find.byType(ListView)), listBefore),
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
    await tester.drag(find.byType(ListView), const Offset(0, -300));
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
      expect(diorama(), findsOneWidget);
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
      expect(diorama(), findsOneWidget);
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
    AppRoutes.thanks,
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
