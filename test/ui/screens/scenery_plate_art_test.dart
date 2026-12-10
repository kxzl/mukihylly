import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/scene_art_source.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/scene/scene_diorama.dart';
import 'package:mukihylly/ui/screens/scenery/scene_plate.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';
import 'package:mukihylly/ui/widgets/scene_dim.dart';

/// Serves the real `scenes.json`; the pictures themselves are missing.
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

List<String> _pictures(WidgetTester tester) => [
  for (final image in tester.widgetList<Image>(
    find.descendant(of: find.byType(ScenePlate), matching: find.byType(Image)),
  ))
    ((image.image as ResizeImage).imageProvider as AssetImage).assetName,
];

void main() {
  final json = jsonDecode(File(sceneListAsset).readAsStringSync()) as List;

  for (final scene in allScenes) {
    for (final dark in [false, true]) {
      for (final locked in [false, true]) {
        testWidgets('${scene.id} ${dark ? 'dark' : 'light'}'
            '${locked ? ' locked' : ''}: the plate shows its real art, '
            'not the flat stand-in', (tester) async {
          tester.view.physicalSize = const Size(800, 1600);
          tester.view.devicePixelRatio = 2;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            DefaultAssetBundle(
              bundle: _SceneListBundle(),
              child: MaterialApp(
                theme: dark ? AppTheme.dark : AppTheme.light,
                home: Center(
                  child: SizedBox(
                    width: 170,
                    child: ScenePlate(
                      scene: scene,
                      index: 0,
                      selected: false,
                      locked: locked,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(SceneDiorama), findsOneWidget);
          expect(find.byType(SceneDim), findsNothing);
          final item = json.cast<Map>().firstWhere((s) => s['id'] == scene.id);
          final block = item[dark ? 'diorama_dark' : 'diorama'] as Map;
          final files = [
            'assets/scenes/${block['sky']}',
            for (final s in block['strips'] as List)
              'assets/scenes/${s['file']}',
          ];
          expect(_pictures(tester), files);
        });
      }
    }
  }
}
