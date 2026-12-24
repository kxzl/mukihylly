// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/catalog_images.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/catalog_images_scope.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pack.dart';

/// Pictures that are there once [show] is called, as after a download.
class _Pictures extends CatalogImages {
  _Pictures({required super.pack, required super.refresh});

  bool here = false;
  int _n = 0;

  @override
  int get arrivals => _n;

  @override
  ImageProvider? forMug(Mug mug, {ImageProvider? own}) =>
      here ? MemoryImage(tinyPng) : own;

  void show({bool afterDownload = true}) {
    here = true;
    if (afterDownload) _n++;
    notifyListeners();
  }
}

void main() {
  const mug = Mug(id: 'm0', name: 'Mug');
  final picture = find.byKey(const ValueKey('arrival-picture'));
  final drawing = find.byKey(const ValueKey('arrival-drawing'));

  late _Pictures images;

  Future<void> pump(
    WidgetTester tester, {
    bool reduced = false,
    double top = 0,
    bool visible = true,
  }) async {
    final refresh = FakeRefresh();
    final pack = ImagePackRepository(
      documents: () async => throw StateError('no disk'),
      refresh: refresh,
    );
    images = _Pictures(pack: pack, refresh: refresh);
    final store = fakeCollection();
    addTearDown(images.dispose);
    addTearDown(store.dispose);
    addTearDown(refresh.dispose);
    await tester.pumpWidget(
      CollectionScope(
        store: store,
        child: CatalogImagesScope(
          images: images,
          child: MaterialApp(
            theme: AppTheme.light.copyWith(
              extensions: [
                for (final extension in AppTheme.light.extensions.values)
                  if (extension is AppMotion && reduced)
                    extension.copyWith(reduced: true)
                  else
                    extension,
              ],
            ),
            home: Scaffold(
              body: TickerMode(
                enabled: visible,
                child: Stack(
                  children: [
                    Positioned(
                      top: top,
                      child: const MugPicture(mug: mug, size: 96, dieCut: true),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Lets the picture decode.
  Future<void> decode(WidgetTester tester) async {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }

  double opacity(WidgetTester tester) =>
      tester.widget<FadeTransition>(picture).opacity.value;

  testWidgets('a mug on screen fades from drawing to picture, then only the '
      'picture is left', (tester) async {
    await pump(tester);
    expect(find.byType(PencilMug), findsOneWidget);
    images.show();
    await decode(tester);
    expect(drawing, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 150));
    expect(opacity(tester), inExclusiveRange(0, 1));
    expect(MugPicture.arrivalFade.inMilliseconds, lessThan(350));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(drawing, findsNothing);
    expect(opacity(tester), 1);
    expect(find.byType(PencilMug), findsNothing);
  });

  testWidgets('pictures that were there at start do not fade', (tester) async {
    await pump(tester);
    images.show(afterDownload: false);
    await tester.pump();
    expect(picture, findsNothing);
  });

  testWidgets('no fade with reduced motion', (tester) async {
    await pump(tester, reduced: true);
    images.show();
    await tester.pump();
    await tester.pump();
    expect(drawing, findsNothing);
    expect(opacity(tester), 1);
  });

  testWidgets('no fade for a mug off the screen', (tester) async {
    await pump(tester, top: 4000);
    images.show();
    await tester.pump();
    await tester.pump();
    expect(drawing, findsNothing);
    expect(opacity(tester), 1);
  });

  testWidgets('no fade on a page that is covered', (tester) async {
    await pump(tester, visible: false);
    images.show();
    await tester.pump();
    await tester.pump();
    expect(drawing, findsNothing);
    expect(opacity(tester), 1);
  });
}
