import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/scenery/scene_plate.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';

/// Writes frame strips (PNG) of the app's page transitions on a 360 x 740 dp
/// phone, from the real app: the corner curl of a tab change, the paper
/// slide of a pushed page, the flipbook flick of a scene pick, and the
/// corner curl's reduced-motion fade. The invented sample catalog only.
/// Only runs when `TRANSITION_FRAMES` names a folder:
///
///     TRANSITION_FRAMES=/some/folder flutter test test/ui/motion/transition_frames_test.dart
void main() {
  final out = Platform.environment['TRANSITION_FRAMES'];
  final skip = out == null
      ? 'set TRANSITION_FRAMES to a folder to write frames'
      : null;
  setUpAll(loadBundledFonts);

  const size = Size(360, 740);

  Future<GlobalKey> start(
    WidgetTester tester, {
    AppSettings settings = const AppSettings(scenery: 'pencil-meadow-day'),
    String route = AppRoutes.shelf,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = fakeCollection(
      settings: settings,
      entries: {
        for (final id in [
          'vd-1991-lantern',
          'vd-1996-footbridge',
          'vd-1998-kettle',
          'sb-2005-lighthouse',
          'sb-2009-sailboat',
        ])
          id: CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1)),
      },
    );
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store,
        ),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(route);
    await tester.pumpAndSettle();
    // Let the scene pictures decode and the other tabs warm up offstage.
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
    }
    return key;
  }

  Future<ui.Image> snap(WidgetTester tester, GlobalKey key) async {
    late ui.Image image;
    await tester.runAsync(() async {
      final box =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      image = await box.toImage(pixelRatio: 1);
    });
    return image;
  }

  /// Pumps to each of [at] (ms from the start of the motion, whose first
  /// tick is the next frame) and keeps a frame of each.
  Future<List<ui.Image>> frames(
    WidgetTester tester,
    GlobalKey key,
    List<int> at,
  ) async {
    final images = <ui.Image>[];
    await tester.pump(const Duration(milliseconds: 1)); // first tick: t = 0
    var now = 0;
    for (final t in at) {
      if (t > now) await tester.pump(Duration(milliseconds: t - now));
      now = t;
      images.add(await snap(tester, key));
    }
    return images;
  }

  Future<void> write(
    WidgetTester tester,
    String name,
    List<ui.Image> images,
  ) async {
    await tester.runAsync(() async {
      const gap = 16.0;
      final width = images.length * (size.width + gap) + gap;
      final height = size.height + 2 * gap;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..drawRect(
          Rect.fromLTWH(0, 0, width, height),
          Paint()..color = const Color(0xFFEDE6D8),
        );
      for (var i = 0; i < images.length; i++) {
        canvas.drawImage(
          images[i],
          Offset(gap + i * (size.width + gap), gap),
          Paint(),
        );
      }
      final strip = await recorder.endRecording().toImage(
        width.round(),
        height.round(),
      );
      final bytes = await strip.toByteData(format: ui.ImageByteFormat.png);
      Directory(out!).createSync(recursive: true);
      File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  Future<void> curl(WidgetTester tester, {required bool reduced}) async {
    final key = await start(
      tester,
      settings: AppSettings(
        scenery: 'pencil-meadow-day',
        motion: reduced ? MotionSetting.reduced : MotionSetting.full,
      ),
    );
    await tester.tap(find.byKey(ValueKey('tab-icon-${Strings.tabMissing}')));
    await tester.pump();
    final images = await frames(
      tester,
      key,
      reduced ? [0, 50, 100, 151] : [0, 60, 120, 180, 240, 301],
    );
    await write(tester, reduced ? 'curl-reduced' : 'curl', images);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('corner curl', skip: skip != null, (tester) async {
    await curl(tester, reduced: false);
  });

  testWidgets('corner curl, backward', skip: skip != null, (tester) async {
    final key = await start(tester, route: AppRoutes.overview);
    await tester.tap(find.byKey(ValueKey('tab-icon-${Strings.tabShelf}')));
    await tester.pump();
    final images = await frames(tester, key, [0, 60, 120, 180, 240, 301]);
    await write(tester, 'curl-backward', images);
    await tester.pumpAndSettle();
  });

  testWidgets('corner curl, reduced motion', skip: skip != null, (
    tester,
  ) async {
    await curl(tester, reduced: true);
  });

  testWidgets('paper slide', skip: skip != null, (tester) async {
    final key = await start(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(AppRoutes.settings);
    await tester.pump();
    final images = await frames(tester, key, [0, 48, 96, 144, 192, 241]);
    await write(tester, 'slide', images);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('flipbook flick', skip: skip != null, (tester) async {
    final key = await start(tester, route: AppRoutes.scenery);
    final plate = find.byWidgetPredicate(
      (w) => w is ScenePlate && !w.selected && !w.locked,
    );
    await tester.tap(plate.first);
    await tester.pump(); // the old page is kept, the scene changes
    final images = await frames(tester, key, [0, 64, 128, 192, 256, 321]);
    await write(tester, 'flick', images);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
