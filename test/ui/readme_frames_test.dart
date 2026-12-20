import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';

/// Writes frame sequences (PNG files) of a few short moments for the
/// animated pictures in the README, on a 360 x 740 dp phone. The invented
/// sample catalog only, so no mug picture and no Moomin art is in a frame.
/// `tools/readme/build.sh` runs this and turns the frames into GIFs. Only runs
/// when `README_FRAMES` names a folder:
///
///     README_FRAMES=/some/folder flutter test test/ui/readme_frames_test.dart
void main() {
  final out = Platform.environment['README_FRAMES'];
  final skip = out == null
      ? 'set README_FRAMES to a folder to write frames'
      : null;
  setUpAll(loadBundledFonts);

  /// Starts the app on [route] and returns a function that pumps [step] and
  /// writes the frame as `<moment>/<n>.png`.
  Future<_Rec> start(
    WidgetTester tester,
    String moment, {
    String route = AppRoutes.shelf,
    AppSettings settings = const AppSettings(scenery: 'pencil-meadow-day'),
    bool owned = true,
  }) async {
    tester.view
      ..physicalSize = const Size(360, 740)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = fakeCollection(
      settings: settings,
      entries: owned
          ? {
              for (final id in [
                'vd-1991-lantern',
                'vd-1996-footbridge',
                'vd-1998-kettle',
                'sb-2005-lighthouse',
                'sb-2009-sailboat',
              ])
                id: CollectionEntry(
                  mark: Mark.owned,
                  added: DateTime(2026, 12, 1),
                ),
            }
          : const {},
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
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pumpAndSettle();
    final dir = Directory('$out/$moment')..createSync(recursive: true);
    return _Rec(tester, key, dir);
  }

  testWidgets('tabs: the page turns', skip: skip != null, (tester) async {
    final rec = await start(tester, 'tabs');
    await rec.hold(6);
    for (final tab in [Strings.tabMissing, Strings.navOverview]) {
      await tester.tap(find.byKey(ValueKey('tab-icon-$tab')));
      await rec.play(const Duration(milliseconds: 1300));
      await rec.hold(10);
    }
    await tester.tap(find.byKey(ValueKey('tab-icon-${Strings.tabShelf}')));
    await rec.play(const Duration(milliseconds: 1300));
    await rec.hold(4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('heart: a mug hops to the wishlist', skip: skip != null, (
    tester,
  ) async {
    final rec = await start(tester, 'heart', route: AppRoutes.missing);
    await rec.hold(8);
    await tester.tap(find.byKey(const ValueKey('wish-ng-2021-fireflies')));
    await rec.play(const Duration(milliseconds: 1600));
    await rec.hold(10);
    await tester.tap(find.byKey(const ValueKey('wish-wl-2012-snowfall')));
    await rec.play(const Duration(milliseconds: 1600));
    await rec.hold(8);
    expect(tester.takeException(), isNull);
  });

  testWidgets('size: the text grows', skip: skip != null, (tester) async {
    final rec = await start(tester, 'size', route: AppRoutes.settings);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -420));
    await tester.pumpAndSettle();
    await rec.hold(8);
    for (final label in [Strings.uiSizeLarge, Strings.uiSizeExtraLarge]) {
      await tester.tap(find.text(label));
      await rec.play(const Duration(milliseconds: 700));
      await rec.hold(10);
    }
    await tester.tap(find.text(Strings.uiSizeNormal));
    await rec.play(const Duration(milliseconds: 700));
    await rec.hold(4);
    expect(tester.takeException(), isNull);
  });
}

class _Rec {
  _Rec(this.tester, this.key, this.dir);

  final WidgetTester tester;
  final GlobalKey key;
  final Directory dir;
  int n = 0;

  Future<void> shot() async {
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('${dir.path}/${(n++).toString().padLeft(4, '0')}.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  /// Plays [length] of animation at 20 frames a second, one frame each.
  Future<void> play(Duration length) async {
    for (var t = 0; t < length.inMilliseconds; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      await shot();
    }
  }

  /// [frames] frames of a still screen.
  Future<void> hold(int frames) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await shot();
    }
  }
}
