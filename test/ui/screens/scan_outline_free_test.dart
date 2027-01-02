@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/screens/scan_screen.dart';
import 'package:mukihylly/ui/widgets/camera_parts.dart';
import 'package:mukihylly/ui/widgets/mug_outline.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pipeline.dart';
import '../../helpers/fake_segmenter.dart';
import '../../helpers/fixture_catalog.dart';
import 'scan_screen_test.dart' as base;

class _Segmenter extends FakeSegmenter implements CheckableSegmenter {
  _Segmenter(this.state);

  final SegmenterState state;

  @override
  Future<SegmenterState> check() async => state;
}

/// A camera that is still opening.
class _SlowCamera extends FakeCameraGateway {
  final Completer<void> opened = Completer<void>();

  @override
  Future<void> open() => opened.future;
}

const Size _upright = Size(360, 740);
const Size _sideways = Size(740, 360);

Future<void> _open(
  WidgetTester tester, {
  required Size phone,
  required String language,
  double font = 2,
  SegmenterState cutout = SegmenterState.downloading,
  FakeCameraGateway? camera,
}) async {
  tester.view
    ..physicalSize = phone * 2
    ..devicePixelRatio = 2
    ..padding = const FakeViewPadding(top: 48, bottom: 96)
    ..viewPadding = const FakeViewPadding(top: 48, bottom: 96);
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = font;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  L10n.setLanguage(language);
  addTearDown(() => L10n.setLanguage('en'));
  final world = base.World(null);
  addTearDown(world.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog()),
      collection: fakeCollection(settings: AppSettings(language: language)),
      capture: CaptureServices(
        photos: PhotoStore(world.docs),
        pipeline: FakePipeline(
          result: PhotoReady(tinyPng(), cutout: true),
          segmenter: _Segmenter(cutout),
        ),
        camera: () => camera ?? FakeCameraGateway(),
        pickPhoto: () async => null,
      ),
      matcher: base.ScriptedMatcher([base.sure('alpha')]),
    ),
  );
  await tester.pumpAndSettle();
  ScanScreen.open(tester.element(find.byType(Scaffold).first));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// The outline is whole, on the screen, and nothing lies on it.
void _expectOutlineFree(WidgetTester tester) {
  final outline = tester.getRect(find.byType(MugOutline));
  final screen =
      Offset.zero & (tester.view.physicalSize / tester.view.devicePixelRatio);
  expect(screen.expandToInclude(outline), screen);
  // Big enough to aim with.
  expect(outline.height, greaterThan(100));
  for (final finder in [
    _key('scan-notice'),
    _key('scan-hint'),
    _key('scan-find'),
    _key('shutter'),
    _key('scan-gallery'),
    _key('scan-done'),
    find.byTooltip(Strings.captureClose),
  ]) {
    if (finder.evaluate().isEmpty) continue;
    final rect = tester.getRect(finder);
    expect(rect.overlaps(outline), isFalse, reason: '$finder on $outline');
    expect(finder.hitTestable(), findsOneWidget, reason: '$finder is covered');
  }
}

void main() {
  setUpAll(loadBundledFonts);

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    for (final (name, phone) in [
      ('upright', _upright),
      ('sideways', _sideways),
    ]) {
      for (final cutout in [SegmenterState.downloading, SegmenterState.ready]) {
        testWidgets('the outline stays free at the largest text, $language, '
            '$name, ${cutout.name}', (tester) async {
          await _open(tester, phone: phone, language: language, cutout: cutout);
          final waiting = cutout == SegmenterState.downloading;
          expect(_key(waiting ? 'scan-notice' : 'scan-hint'), findsOneWidget);
          expect(_key('scan-find'), waiting ? findsOneWidget : findsNothing);
          expect(_key('shutter'), waiting ? findsNothing : findsOneWidget);
          // The words that wait have room for a line or two, and scroll.
          expect(
            tester.getSize(_key(waiting ? 'scan-notice' : 'scan-hint')).height,
            greaterThan(60),
          );
          _expectOutlineFree(tester);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('one message while the camera opens, $language, $name', (
        tester,
      ) async {
        await _open(
          tester,
          phone: phone,
          language: language,
          camera: _SlowCamera(),
        );
        final opening = find.byType(CameraOpening);
        expect(opening, findsOneWidget);
        expect(_key('scan-notice'), findsNothing);
        expect(find.text(Strings.scanGettingReady), findsNothing);
        final words = tester.getRect(find.text(Strings.captureOpening));
        for (final button in [
          _key('scan-done'),
          find.byTooltip(Strings.captureClose),
        ]) {
          expect(tester.getRect(button).overlaps(words), isFalse);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('with normal text the outline keeps its place', (tester) async {
    await _open(
      tester,
      phone: _upright,
      language: 'en',
      font: 1,
      cutout: SegmenterState.ready,
    );
    final outline = tester.getRect(find.byType(MugOutline));
    expect(outline.width, closeTo(360 * 0.9, 0.01));
    _expectOutlineFree(tester);
  });
}
