import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';

/// Writes pictures of About and the sponsors page (three sample names, and the
/// empty state) at the Normal size on a 360 x 740 dp phone, for a person to
/// look at. Only runs when `SPONSORS_SHOTS` names a folder:
///
///     SPONSORS_SHOTS=/some/folder flutter test test/ui/sponsors_shots_test.dart
void main() {
  final out = Platform.environment['SPONSORS_SHOTS'];
  final skip = out == null
      ? 'set SPONSORS_SHOTS to a folder to write shots'
      : null;
  setUpAll(loadBundledFonts);

  final cases = {
    'about': (AppRoutes.about, <String>[]),
    'sponsors-3-names': (AppRoutes.sponsors, ['Anna Berg', 'Bob', 'Kai Lund']),
    'sponsors-empty': (AppRoutes.sponsors, <String>[]),
  };
  for (final MapEntry(key: name, value: (route, names)) in cases.entries) {
    testWidgets(name, skip: skip != null, (tester) async {
      tester.view
        ..physicalSize = const Size(360, 740)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final temp = Directory.systemTemp.createTempSync('sponsors_shot');
      addTearDown(() => temp.deleteSync(recursive: true));
      final cache = CatalogCache(() async => temp);
      final refresh = CatalogRefresh(
        repository: CatalogRepository(
          cache: cache,
          loadBundled: () async => Uint8List(0),
        ),
        manifestUrl: '',
      );
      addTearDown(refresh.dispose);
      await tester.runAsync(() async {
        if (names.isNotEmpty) {
          await cache.writeSponsors(
            Uint8List.fromList(
              utf8.encode(
                jsonEncode({
                  'schema': 1,
                  'sponsors': [
                    for (final n in names) {'name': n},
                  ],
                }),
              ),
            ),
          );
        }
        await refresh.restore();
      });
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MukihyllyApp(
            repository: fakeRepository(catalog: sampleCatalog()),
            collection: fakeCollection(),
            refresh: refresh,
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
        File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
      expect(tester.takeException(), isNull);
    });
  }
}
