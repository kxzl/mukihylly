import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/fake_mug_matcher.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/ghost_mug.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_camera_gateway.dart';
import '../helpers/fake_catalog.dart';
import '../helpers/fake_pack.dart';
import '../helpers/fake_pipeline.dart';
import '../helpers/stand_in_mug.dart';

/// Writes pictures of the empty shelf, the shelf with its ghost mug, the camera
/// button, the Add choice and the Overview on a
/// 360 x 740 dp phone, for a person to look at. The mug pictures are invented
/// stand-ins drawn in `helpers/stand_in_mug.dart`, not the real pack. Only runs
/// when `PR_SHOTS` names a folder:
///
///     PR_SHOTS=/some/folder flutter test test/ui/add_overview_shots_test.dart
void main() {
  final out = Platform.environment['PR_SHOTS'];
  final skip = out == null ? 'set PR_SHOTS to a folder to write shots' : null;
  setUpAll(loadBundledFonts);

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    String route = AppRoutes.shelf,
    Set<String> owned = const {},
    bool pictures = false,
    Future<void> Function()? after,
  }) async {
    tester.view
      ..physicalSize = const Size(360, 740)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = fakeCollection(
      settings: const AppSettings(scenery: 'pencil-meadow-day'),
      entries: {
        for (final id in owned)
          id: CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1)),
      },
    );
    final docs = Directory.systemTemp.createTempSync('shots-docs');
    addTearDown(() => docs.deleteSync(recursive: true));
    final catalog = sampleCatalog();
    ShotPictures? images;
    if (pictures) {
      final bytes = <String, Uint8List>{};
      await tester.runAsync(() async {
        var i = 0;
        for (final mug in catalog.mugs) {
          // Two mugs stay without a picture, to see the pencil mug.
          if (mug.id != 'sb-2009-sailboat' && mug.id != 'ng-2024-owl') {
            bytes[mug.id] = await standInMug(i);
          }
          i++;
        }
      });
      final refresh = FakeRefresh();
      images = ShotPictures(
        pack: ImagePackRepository(
          documents: () async => docs,
          refresh: refresh,
        ),
        refresh: refresh,
        pics: bytes,
      );
    }
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MukihyllyApp(
          repository: fakeRepository(catalog: catalog),
          collection: store,
          images: images,
          capture: CaptureServices(
            photos: PhotoStore(docs),
            pipeline: FakePipeline(),
            camera: FakeCameraGateway.new,
          ),
          matcher: FakeMugMatcher(() => const ['vd-1991-lantern']),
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
    if (after != null) await after();
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
    expect(tester.takeException(), isNull);
  }

  const owned = {
    'vd-1991-lantern',
    'vd-1998-kettle',
    'sb-2005-lighthouse',
    'sb-2009-sailboat',
    'wl-2012-snowfall',
  };

  testWidgets('empty shelf', skip: skip != null, (tester) async {
    await shoot(tester, 'v2-shelf-empty');
  });

  testWidgets('a shelf with the ghost mug', skip: skip != null, (tester) async {
    await shoot(
      tester,
      'v2-shelf-ghost',
      owned: owned,
      pictures: true,
      after: () async {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('the camera button on another tab', skip: skip != null, (
    tester,
  ) async {
    await shoot(
      tester,
      'v2-camera-button',
      route: AppRoutes.missing,
      owned: owned,
      pictures: true,
    );
  });

  testWidgets('the Add choice', skip: skip != null, (tester) async {
    await shoot(
      tester,
      'v2-add-choice',
      owned: owned,
      pictures: true,
      after: () async {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(GhostMug));
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('overview', skip: skip != null, (tester) async {
    await shoot(
      tester,
      'v2-overview',
      route: AppRoutes.overview,
      owned: owned,
      pictures: true,
      after: () async {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -330));
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 400)),
        );
        await tester.pumpAndSettle();
      },
    );
  });
}
