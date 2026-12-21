import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/scene_pack_library.dart';
import 'package:mukihylly/models/scene_art.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/scene/scene_backdrop.dart';
import 'package:mukihylly/ui/scene/scene_precache.dart';

import '../../helpers/fake_scene_pack.dart';
import 'scene_wiring_test.dart' show open;

/// A scene of the scene pack behind a page, and what happens when the pack
/// goes away under it.
void main() {
  const folder = '/no/such/scene_pack/v1';

  setUp(() {
    ScenePackLibrary.installed.value = InstalledScenes(
      parseScenePackIndex(
        jsonEncode({
          'schema': 1,
          'scenes': [sceneEntry('pencil-test-a')],
        }),
        folder: folder,
      ),
    );
  });

  tearDown(() {
    ScenePackLibrary.reset();
    ScenePrecache.clear();
  });

  SceneArt shownArt(WidgetTester tester) => tester
      .widgetList<SceneWhenReady>(
        find.descendant(
          of: find.byType(SceneBackdrop),
          matching: find.byType(SceneWhenReady),
        ),
      )
      .first
      .art;

  testWidgets('a chosen pack scene is drawn from the pack folder, and a '
      'removed pack falls back to the random pick without an error', (
    tester,
  ) async {
    await open(tester, AppRoutes.shelf, scenery: 'pencil-test-a');
    final art = shownArt(tester);
    expect(art.folder, folder);
    expect(art.sky, 'pencil-test-a/sky-tall.webp');

    ScenePackLibrary.reset();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final after = shownArt(tester);
    expect(after.folder, isNull);
    expect(after.sky, isNot(contains('pencil-test-a')));
  });

  testWidgets('a pack that arrives while the app runs can be picked', (
    tester,
  ) async {
    ScenePackLibrary.reset();
    final store = await open(tester, AppRoutes.shelf, scenery: 'pencil-test-a');
    // Not there yet: the random pick shows a bundled scene.
    expect(shownArt(tester).folder, isNull);

    ScenePackLibrary.installed.value = InstalledScenes(
      parseScenePackIndex(
        jsonEncode({
          'schema': 1,
          'scenes': [sceneEntry('pencil-test-a')],
        }),
        folder: folder,
      ),
    );
    await tester.pumpAndSettle();

    expect(shownArt(tester).folder, folder);
    expect(store.value.settings.scenery, 'pencil-test-a');
  });
}
