import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_camera_gateway.dart';
import '../helpers/fake_catalog.dart';
import '../helpers/fake_pack.dart';
import '../helpers/fake_pipeline.dart';
import '../helpers/series_catalog.dart';
import '../helpers/stand_in_mug.dart';

/// The saved mugs could not be read.
class _LockedStore extends CollectionStore {
  _LockedStore() : super(file: CollectionFile(() async => throw 'locked'));

  @override
  bool get readOnly => true;
}

/// Writes pictures of the page of one series, for a person to look at. The mug
/// pictures are invented stand-ins drawn in `helpers/stand_in_mug.dart`, not
/// the real pack. Only runs when `SERIES_SHOTS` names a folder:
///
///     SERIES_SHOTS=/some/folder flutter test test/ui/series_shots_test.dart
void main() {
  final out = Platform.environment['SERIES_SHOTS'];
  final skip = out == null
      ? 'set SERIES_SHOTS to a folder to write shots'
      : null;
  setUpAll(loadBundledFonts);

  void shot(
    String name, {
    double width = 360,
    double height = 740,
    int count = 12,
    Set<int> owned = const {0, 2, 3, 6, 9, 10},
    Set<int> wished = const {4},
    String language = 'en',
    ThemeSetting theme = ThemeSetting.light,
    UiSize size = UiSize.normal,
    double text = 1,
    String? route,
    bool pictures = true,
    bool unread = false,
    bool ownPhoto = false,
    Future<void> Function(WidgetTester tester)? after,
  }) => testWidgets(name, skip: skip != null, (tester) async {
    tester.view
      ..physicalSize = Size(width, height)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(() => L10n.setLanguage('en'));
    CollectionEntry entry(Mark mark, int i) => CollectionEntry(
      mark: mark,
      added: DateTime(2026, 12, 1),
      duplicates: mark == Mark.owned && i == 3 ? 1 : 0,
      photo: ownPhoto && i == 0 ? 'photos/h0.png' : null,
    );
    final CollectionStore store = unread
        ? _LockedStore()
        : fakeCollection(
            settings: AppSettings(
              language: language,
              theme: theme,
              uiSize: size,
              scenery: 'pencil-harbour-morning',
            ),
            entries: {
              for (final i in owned) 'h$i': entry(Mark.owned, i),
              for (final i in wished) 'h$i': entry(Mark.wishlist, i),
            },
          );
    if (unread) {
      store.value = const CollectionState(
        loaded: true,
        settings: AppSettings(scenery: 'pencil-harbour-morning'),
      );
      addTearDown(store.dispose);
    }
    final docs = Directory.systemTemp.createTempSync('shots-docs');
    addTearDown(() => docs.deleteSync(recursive: true));
    final pics = <String, Uint8List>{};
    await tester.runAsync(() async {
      for (var i = 0; i < count; i++) {
        // Two in twelve have no picture.
        if (pictures && i % 12 != 7 && i % 12 != 9) {
          pics['h$i'] = await standInMug(i);
        }
      }
    });
    if (ownPhoto) {
      // A stand-in for a photo from the camera: a plain picture to its edges.
      await tester.runAsync(() async {
        final file = File('${docs.path}/photos/h0.png');
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync(await _plainPhoto(pics['h5']!));
      });
    }
    final refresh = FakeRefresh();
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MukihyllyApp(
          repository: fakeRepository(catalog: seriesCatalog(count)),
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
            pics: pics,
          ),
        ),
      ),
    );
    Future<void> settle() async {
      await tester.pumpAndSettle();
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pumpAndSettle();
      }
    }

    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(route ?? AppRoutes.series(harbour));
    await settle();
    if (ownPhoto) {
      final photo = find
          .descendant(
            of: find.byKey(const ValueKey('h0')),
            matching: find.byType(Image),
          )
          .first;
      await tester.runAsync(
        () => precacheImage(
          tester.widget<Image>(photo).image,
          tester.element(photo),
        ),
      );
      await tester.pumpAndSettle();
    }
    if (after != null) {
      await after(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
    }
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
    expect(tester.takeException(), isNull);
    // The slip's clock.
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
  });

  Future<void> tapMug(WidgetTester tester, String id) async {
    await tester.tap(find.byKey(ValueKey(id)));
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  shot('01-360-light-en');
  shot('02-360-dark-nb', language: 'nb', theme: ThemeSetting.dark);
  shot('03-320-xl-fi', width: 320, language: 'fi', size: UiSize.extraLarge);
  shot('04-411-sv', width: 411, height: 914, language: 'sv');
  shot('05-40-mugs', count: 40);
  shot('06-none-owned', owned: const {}, wished: const {1});
  shot(
    '07-all-owned',
    owned: {for (var i = 0; i < 12; i++) i},
    wished: const {},
  );
  shot('08-card', after: (tester) => tapMug(tester, 'h5'));
  shot(
    '09-marked',
    after: (tester) async {
      await tapMug(tester, 'h5');
      await tapKey(tester, 'card-have');
    },
  );
  shot(
    '10-only-missing',
    count: 40,
    after: (tester) => tapKey(tester, 'series-filter'),
  );
  shot('11-one-mug', count: 1, owned: const {}, wished: const {});
  shot(
    '12-320-xl-fi-text2',
    width: 320,
    language: 'fi',
    size: UiSize.extraLarge,
    text: 2,
    after: (tester) async {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -260));
      await tester.pumpAndSettle();
    },
  );
  shot(
    '13-card-320-xl-fi',
    width: 320,
    language: 'fi',
    size: UiSize.extraLarge,
    owned: const {},
    after: (tester) => tapMug(tester, 'h1'),
  );
  shot('14-mug-page', height: 1100, route: AppRoutes.mug('h3'));
  shot(
    '15-find',
    route: AppRoutes.find,
    after: (tester) async {
      await tester.enterText(find.byType(EditableText), 'harb');
      await tester.pumpAndSettle();
    },
  );
  shot(
    '16-marked-320-xl-fi-dark',
    width: 320,
    language: 'fi',
    size: UiSize.extraLarge,
    theme: ThemeSetting.dark,
    after: (tester) async {
      await tapMug(tester, 'h1');
      await tester.ensureVisible(find.byKey(const ValueKey('card-have')));
      await tester.pumpAndSettle();
      await tapKey(tester, 'card-have');
    },
  );
  shot(
    '19-no-pictures',
    pictures: false,
    owned: const {},
    after: (tester) async {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -260));
      await tester.pumpAndSettle();
    },
  );
  shot('17-unread', unread: true);
  shot('18-own-photo', ownPhoto: true);
}

/// The mug in [mug] on a flat table colour, as an opaque picture.
Future<Uint8List> _plainPhoto(Uint8List mug) async {
  final codec = await ui.instantiateImageCodec(mug);
  final image = (await codec.getNextFrame()).image;
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawColor(const Color(0xFF9DB4A0), BlendMode.src)
    ..drawImage(image, Offset.zero, Paint());
  final flat = await recorder.endRecording().toImage(image.width, image.height);
  final data = await flat.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}
