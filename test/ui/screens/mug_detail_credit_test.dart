import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pack.dart';
import '../../helpers/fake_pipeline.dart' hide tinyPng;
import '../../helpers/stand_in_mug.dart';

/// "Photo: name" under the catalog picture on the mug page. Invented names.
Catalog _catalog(String? credit) => Catalog.fromJson({
  'version': 1,
  'mugs': [
    {'id': 'alpha', 'name': 'Alpha Mug', 'photo_credit': ?credit},
  ],
});

final _line = find.byKey(const ValueKey('photo-credit'));

Future<void> _pump(
  WidgetTester tester,
  String? credit, {
  CollectionEntry? entry,
  bool picture = true,
  String language = 'en',
}) async {
  final docs = Directory.systemTemp.createTempSync('credit');
  addTearDown(() => docs.deleteSync(recursive: true));
  final refresh = FakeRefresh();
  final store = fakeCollection(
    entries: {'alpha': ?entry},
    settings: AppSettings(language: language),
  );
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      key: UniqueKey(),
      repository: fakeRepository(catalog: _catalog(credit)),
      collection: store,
      capture: CaptureServices(
        photos: PhotoStore(docs),
        pipeline: FakePipeline(),
        camera: FakeCameraGateway.new,
      ),
      images: ShotPictures(
        pack: ImagePackRepository(
          documents: () async => docs,
          refresh: refresh,
        ),
        refresh: refresh,
        pics: {if (picture) 'alpha': tinyPng},
        credits: {'alpha': ?credit},
      ),
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(AppRoutes.mug('alpha'));
  await tester.pumpAndSettle();
}

CollectionEntry _owned({String? photo}) => CollectionEntry(
  mark: Mark.owned,
  added: DateTime(2026, 12, 1),
  photo: photo,
  photoAt: photo == null ? null : 1,
);

void _smallPhone(WidgetTester tester, double textScale) {
  tester.view.physicalSize = const Size(360 * 2, 640 * 2);
  tester.view.devicePixelRatio = 2;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('the name stands under the catalog picture, read once', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, 'Test Person');
    final text = Strings.photoCreditName('Test Person');
    expect(find.text(text), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Test Person')), findsOneWidget);
    expect(
      tester.getTopLeft(_line).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.byType(MugPicture)).dy),
    );
    semantics.dispose();
  });

  testWidgets('the name comes from the pack on the phone', (tester) async {
    final temp = Directory.systemTemp.createTempSync('credit');
    addTearDown(() => temp.deleteSync(recursive: true));
    final probe = PackProbe(temp);
    addTearDown(probe.dispose);
    await tester.runAsync(() async {
      await writePack(temp, [1, 2], credits: {1: 'Test Person'});
      probe.install();
      while (!probe.images.active) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    });
    final store = fakeCollection();
    addTearDown(store.dispose);
    Future<void> open(String image) async {
      await tester.pumpWidget(
        MukihyllyApp(
          key: UniqueKey(),
          repository: fakeRepository(
            catalog: Catalog.fromJson({
              'version': 1,
              'mugs': [
                {
                  'id': 'alpha',
                  'name': 'Alpha Mug',
                  'image': image,
                  'photo_credit': 'Test Person',
                },
              ],
            }),
          ),
          collection: store,
          images: probe.images,
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(AppRoutes.mug('alpha'));
      await tester.pumpAndSettle();
      await settleImages(tester);
    }

    await open('m1.webp');
    expect(find.text(Strings.photoCreditName('Test Person')), findsOneWidget);
    // The same catalog name, over an entry that carries none.
    await open('m2.webp');
    expect(_line, findsNothing);
  });

  testWidgets('a photographer with no name is "a collector"', (tester) async {
    await _pump(tester, '', language: 'nb');
    expect(
      find.text('Foto: en samler. Bakgrunnen er fjernet.'),
      findsOneWidget,
    );
  });

  testWidgets('no field, or no catalog picture: no line', (tester) async {
    await _pump(tester, null);
    expect(_line, findsNothing);
    await _pump(tester, 'Test Person', picture: false);
    expect(_line, findsNothing);
  });

  testWidgets('never under the user\'s own photo', (tester) async {
    await _pump(
      tester,
      'Test Person',
      entry: _owned(photo: 'photos/alpha.png'),
    );
    expect(_line, findsNothing);
    await _pump(tester, 'Test Person', entry: _owned());
    expect(_line, findsOneWidget);
  });

  testWidgets('markup is shown as typed', (tester) async {
    await _pump(tester, '<b>**Test**</b>');
    expect(
      find.text(Strings.photoCreditName('<b>**Test**</b>')),
      findsOneWidget,
    );
  });

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    // Up to 1.25 the line is right under the picture; above, under the buttons.
    for (final scale in [1.0, 1.25, 1.59, 2.0]) {
      testWidgets(
        'a long name stays on a small phone ($language, text $scale)',
        (tester) async {
          _smallPhone(tester, scale);
          final button = find.byKey(const ValueKey('mark-owned'));
          await _pump(tester, null, language: language);
          final before = tester.getRect(button);
          await _pump(tester, 'W' * 60, language: language);
          expect(tester.takeException(), isNull);
          final after = tester.getRect(button);
          final line = tester.getRect(_line);
          if (scale > 1.25) {
            expect(after, before);
          } else {
            expect(after.bottom, lessThanOrEqualTo(640));
          }
          expect(line.left, greaterThanOrEqualTo(0));
          expect(line.right, lessThanOrEqualTo(360));
        },
      );
    }
  }
}
