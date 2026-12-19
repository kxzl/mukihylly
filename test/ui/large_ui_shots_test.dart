import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';

/// Writes a picture of the catalog (Not yet owned), the shelf, a mug and
/// Settings at each size step on a 360 x 740 dp phone, for a person to look at.
/// Only runs when `LARGE_UI_SHOTS` names a folder:
///
///     LARGE_UI_SHOTS=/some/folder flutter test test/ui/large_ui_shots_test.dart
void main() {
  final out = Platform.environment['LARGE_UI_SHOTS'];
  final skip = out == null
      ? 'set LARGE_UI_SHOTS to a folder to write shots'
      : null;
  setUpAll(loadBundledFonts);

  final screens = {
    'catalog': AppRoutes.missing,
    'shelf': AppRoutes.shelf,
    'mug': AppRoutes.mug('vd-1991-lantern'),
    'settings': AppRoutes.settings,
  };
  for (final size in UiSize.values) {
    for (final MapEntry(key: name, value: route) in screens.entries) {
      testWidgets('$name at ${size.name}', skip: skip != null, (tester) async {
        tester.view
          ..physicalSize = const Size(360, 740)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final store = fakeCollection(
          settings: AppSettings(uiSize: size),
          entries: {
            for (final id in [
              'vd-1991-lantern',
              'vd-1998-kettle',
              'sb-2005-lighthouse',
              'sb-2009-sailboat',
            ])
              id: CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026, 12, 1),
              ),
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
        // Let the scene pictures decode before the shot.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 400)),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$out/$name-${size.name}.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
        });
        expect(tester.takeException(), isNull);
      });
    }
  }
}
