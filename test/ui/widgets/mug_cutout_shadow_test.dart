import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/catalog_images.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/catalog_images_scope.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pack.dart';

/// Images that start as nothing and can be switched to a cut-out picture.
class _SwitchImages extends CatalogImages {
  _SwitchImages(PackProbe probe)
    : super(pack: probe.pack, refresh: probe.refresh);

  ImageProvider? picture;
  bool cutout = false;

  @override
  ImageProvider? forMug(Mug mug, {ImageProvider? own}) => own ?? picture;

  @override
  bool isCutout(Mug mug) => cutout;

  void set(ImageProvider? image, {required bool cutout}) {
    picture = image;
    this.cutout = cutout;
    notifyListeners();
  }
}

Finder get shadowShape => find.descendant(
  of: find.byType(StandUpShadow),
  matching: find.byType(CustomPaint),
);

const Mug _mug = Mug(id: 'm0', name: 'Mug');

void main() {
  setUpAll(loadBundledFonts);

  late Directory temp;
  late PackProbe probe;
  late _SwitchImages images;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('cut_shadow');
    probe = PackProbe(temp);
    images = _SwitchImages(probe);
  });
  tearDown(() {
    images.dispose();
    probe.dispose();
    temp.deleteSync(recursive: true);
  });

  Future<void> pumpShelf(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: CollectionScope(
        store: fakeCollection(),
        child: CatalogImagesScope(
          images: images,
          child: const Center(
            child: StandUp(
              depth: BookDepth.floor,
              child: MugPicture(mug: _mug, size: 100, dieCut: true),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('a mug that turns into a cut-out has its old shadow repainted '
      'away', (tester) async {
    await pumpShelf(tester);
    await tester.pump();
    expect(find.byType(PencilMug), findsOneWidget);
    expect(
      tester.renderObject(shadowShape),
      paints..path(),
      reason: 'the pencil mug casts its outline',
    );

    images.set(MemoryImage(tinyPng), cutout: true);
    await tester.pump();

    expect(find.byType(PencilMug), findsNothing);
    // The shadow lives in a layer of its own. Nothing but the slot tells it
    // that the piece it followed is gone: a repaint must be waiting.
    expect(
      tester.renderObject(shadowShape).debugNeedsPaint,
      isTrue,
      reason: 'the stale pencil shadow would stay on screen',
    );
    await tester.pump();
    expect(
      tester.renderObject(shadowShape),
      paintsNothing,
      reason: 'the baked shadow is the only one',
    );
  });

  testWidgets('a cut-out casts no shadow of its own, and the placeholder '
      'that replaces it does', (tester) async {
    images.set(MemoryImage(tinyPng), cutout: true);
    await pumpShelf(tester);
    await tester.pump();
    expect(find.byType(PencilMug), findsNothing);
    expect(tester.renderObject(shadowShape), paintsNothing);

    images.set(null, cutout: false);
    await tester.pump();
    await tester.pump();

    expect(find.byType(PencilMug), findsOneWidget);
    expect(tester.renderObject(shadowShape), paints..path());
  });
}
