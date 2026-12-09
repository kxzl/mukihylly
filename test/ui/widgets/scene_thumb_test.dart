import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/scene_art_source.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/scene/scene_diorama.dart';
import 'package:mukihylly/ui/widgets/scene_dim.dart';
import 'package:mukihylly/ui/widgets/scene_thumb.dart';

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

Future<void> _pump(
  WidgetTester tester,
  String id, {
  bool dark = false,
  AssetBundle? bundle,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    DefaultAssetBundle(
      bundle: bundle ?? _SceneListBundle(),
      child: MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: Center(
          child: SceneThumb(
            sceneId: id,
            style: id.startsWith('ink')
                ? SceneStyleSet.ink
                : SceneStyleSet.pencil,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<(String, int?)> _pictures(WidgetTester tester) => [
  for (final image in tester.widgetList<Image>(
    find.descendant(of: find.byType(SceneThumb), matching: find.byType(Image)),
  ))
    (
      ((image.image as ResizeImage).imageProvider as AssetImage).assetName,
      (image.image as ResizeImage).width,
    ),
];

void main() {
  testWidgets('a thumbnail is the scene\'s own art, decoded at plate size', (
    tester,
  ) async {
    await _pump(tester, 'ink-spruce-wood');
    expect(find.byType(SceneDiorama), findsOneWidget);
    final pictures = _pictures(tester);
    expect(pictures.first.$1, 'assets/scenes/ink-spruce-wood/sky-tall.webp');
    expect(pictures.length, greaterThan(2), reason: 'sky and strips');
    expect(pictures.every((p) => p.$1.contains('ink-spruce-wood/')), isTrue);
    // 56 dp at ratio 2: strips at 112 px or less, the soft sky at half.
    expect(pictures.first.$2, 56);
    for (final p in pictures.skip(1)) {
      expect(p.$2, lessThanOrEqualTo(112), reason: p.$1);
    }
    expect(
      tester.getSize(find.byType(SceneDiorama)),
      const Size(SceneThumb.width, SceneThumb.height),
    );
  });

  testWidgets('two ink scenes no longer look the same', (tester) async {
    await _pump(tester, 'ink-sea-rocks');
    final a = _pictures(tester).map((p) => p.$1).toSet();
    await _pump(tester, 'ink-meadow-day');
    final b = _pictures(tester).map((p) => p.$1).toSet();
    expect(a.intersection(b), isEmpty);
  });

  testWidgets('dark mode shows the evening art, not a dimmed day', (
    tester,
  ) async {
    await _pump(tester, 'pencil-meadow-day', dark: true);
    final pictures = _pictures(tester);
    expect(
      pictures.first.$1,
      'assets/scenes/pencil-meadow-day/sky-tall-dark.webp',
    );
    expect(find.byType(SceneDim), findsNothing);
  });

  testWidgets('a scene with no art keeps the flat stand-in', (tester) async {
    await _pump(tester, 'no-such-scene');
    expect(find.byType(SceneDiorama), findsNothing);
    expect(find.byType(SceneDim), findsOneWidget);
    expect(
      tester.getSize(find.byType(SceneThumbFrame)),
      const Size(SceneThumb.width, SceneThumb.height),
    );
  });
}
