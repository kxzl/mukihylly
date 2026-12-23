import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/theme/clear_look.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/scan_screen.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_camera_gateway.dart';
import '../helpers/fake_catalog.dart';
import '../helpers/fake_pack.dart';
import '../helpers/fake_pipeline.dart';
import '../helpers/series_catalog.dart';
import '../helpers/stand_in_mug.dart';
import 'screens/scan_screen_test.dart' as scan;

/// Pictures of the clear look on the real screens, for the owner to choose
/// from. The mug pictures are the invented stand-ins of `stand_in_mug.dart`.
/// Only runs when `LOOK_SHOTS` names a folder:
///
///     LOOK_SHOTS=/some/folder flutter test test/ui/clear_samples_test.dart
void main() {
  final out = Platform.environment['LOOK_SHOTS'];
  setUpAll(loadBundledFonts);
  const L = ThemeSetting.light, D = ThemeSetting.dark;
  const n = UiSize.normal, x = UiSize.extraLarge;
  const modes = [
    ('light', L, n, 'en', 360.0, 1.0),
    ('dark', D, n, 'en', 360.0, 1.0),
    ('xl', L, x, 'en', 360.0, 1.0),
    ('xldark', D, x, 'en', 360.0, 1.0),
    // The hardest case: Extra large, phone font 2.0 and bold text at 320.
    ('hugenb', L, x, 'nb', 320.0, 2.0),
    ('hugefi', D, x, 'fi', 320.0, 2.0),
  ];
  const screens = [
    'mugs', 'series', 'mug', 'settings', 'look', 'note', 'camera', //
    'owned', 'card', 'overview', 'missing', 'find', 'pictures',
  ];
  for (final look in ClearLook.values) {
    for (final (mode, theme, size, lang, width, font) in modes) {
      for (final screen in screens) {
        testWidgets('${look.name}-$screen-$mode', skip: out == null, (
          tester,
        ) async {
          ClearLook.current = look;
          addTearDown(() => ClearLook.current = ClearLook.off);
          final h = width == 320 ? 640.0 : 780.0;
          tester.view
            ..physicalSize = Size(width, h)
            ..devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          tester.platformDispatcher.textScaleFactorTestValue = font;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          if (width == 320) {
            tester.platformDispatcher.accessibilityFeaturesTestValue =
                const FakeAccessibilityFeatures(boldText: true);
            addTearDown(
              tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
            );
          }
          addTearDown(() => L10n.setLanguage('en'));
          final photo = screen == 'note' || screen == 'owned';
          final store = fakeCollection(
            settings: AppSettings(
              language: lang,
              theme: theme,
              uiSize: size,
              scenery: 'pencil-harbour-morning',
            ),
            entries: {
              if (screen != 'empty')
                for (final i in [0, 2, 3, 6, 10])
                  'h$i': CollectionEntry(
                    mark: Mark.owned,
                    added: DateTime(2026, 12, 1),
                    duplicates: i == 3 ? 1 : 0,
                    photo: photo && i == 0 ? 'photos/h0.png' : null,
                  ),
              if (screen != 'mug' && screen != 'camera' && screen != 'card')
                'h4': CollectionEntry(
                  mark: Mark.wishlist,
                  added: DateTime(2026, 12, 1),
                ),
            },
          );
          final docs = Directory.systemTemp.createTempSync('look-docs');
          addTearDown(() => docs.deleteSync(recursive: true));
          final pics = <String, Uint8List>{};
          await tester.runAsync(() async {
            for (var i = 0; i < 12; i++) {
              pics['h$i'] = await standInMug(i);
            }
            File('${docs.path}/photos/h0.png')
              ..parent.createSync(recursive: true)
              ..writeAsBytesSync(pics['h0']!);
          });
          final refresh = FakeRefresh();
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: MukihyllyApp(
                repository: fakeRepository(catalog: seriesCatalog(12)),
                collection: store,
                matcher: scan.ScriptedMatcher([scan.sure('h5')]),
                capture: CaptureServices(
                  photos: PhotoStore(docs),
                  pipeline: FakePipeline(
                    result: PhotoReady(pics['h5']!, cutout: true),
                  ),
                  camera: FakeCameraGateway.new,
                  pickPhoto: () async => null,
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
                () => Future<void>.delayed(const Duration(milliseconds: 120)),
              );
              await tester.pumpAndSettle();
            }
          }

          final navigator = tester.state<NavigatorState>(
            find.byType(Navigator),
          );
          navigator.pushReplacementNamed(switch (screen) {
            'mugs' || 'add' || 'camera' || 'live' || 'empty' => AppRoutes.shelf,
            'settings' => AppRoutes.settings,
            'note' || 'owned' || 'since' => AppRoutes.mug('h0'),
            'card' || 'series' => AppRoutes.series(harbour),
            'overview' => AppRoutes.overview,
            'missing' || 'only' => AppRoutes.missing,
            'find' => AppRoutes.find,
            'safe' => AppRoutes.safe,
            'pictures' => AppRoutes.pictures,
            'look' => AppRoutes.look,
            'scenery' => AppRoutes.scenery,
            'about' => AppRoutes.about,
            'sponsors' => AppRoutes.sponsors,
            _ => AppRoutes.mug('h5'),
          });
          await settle();
          Future<void> tapKey(String k) async {
            final f = find.byKey(ValueKey(k));
            if (f.evaluate().isEmpty) {
              await tester.scrollUntilVisible(
                f,
                200,
                scrollable: find.byType(Scrollable).first,
              );
            }
            await tester.ensureVisible(f);
            await tester.pumpAndSettle();
            await tester.tap(f);
            await settle();
          }

          switch (screen) {
            case 'note':
              await tapKey('photo-remove');
            case 'since':
              await tapKey('owned-since-edit');
            case 'owned':
              await tester.scrollUntilVisible(
                find.byKey(const ValueKey('remove-from-shelf')),
                200,
                scrollable: find.byType(Scrollable).first,
              );
              await tester.pumpAndSettle();
            case 'card':
              await tapKey('h5');
            case 'only':
              await tapKey('show-only');
            case 'add':
              await tapKey('shelf-add');
            case 'live' || 'camera':
              ScanScreen.open(tester.element(find.byType(Scaffold).first));
              await settle();
              if (screen == 'camera') {
                await tester.tap(scan.shutter);
                await settle();
              }
          }
          await tester.runAsync(() async {
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 2);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$out/${look.name}-$screen-$mode.png')
                .writeAsBytesSync(data!.buffer.asUint8List());
          });
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 20));
        });
      }
    }
  }
}
